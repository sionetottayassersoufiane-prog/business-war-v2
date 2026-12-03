using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Reflection;
using System.Security.Principal;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;

[assembly: AssemblyTitle("Business War")]
[assembly: AssemblyDescription("Simulation de gestion pour la classe")]
[assembly: AssemblyProduct("Business War Arena")]
[assembly: AssemblyCompany("SIONE TOTTA YASSER SOUFIANE")]
[assembly: AssemblyVersion("1.2.1.0")]
[assembly: AssemblyFileVersion("1.1.1.0")]
[assembly: AssemblyInformationalVersion("1.1.1")]

internal static class Program
{
    [STAThread]
    private static int Main(string[] args)
    {
        AppContext.SetSwitch("Switch.System.IO.UseLegacyPathHandling", false);
        AppContext.SetSwitch("Switch.System.IO.BlockLongPaths", false);

        if (args.Length == 2 && args[0] == "--verify")
        {
            try
            {
                Verify(Path.GetFullPath(args[1])).GetAwaiter().GetResult();
                return 0;
            }
            catch (Exception error)
            {
                Console.Error.WriteLine(error);
                return 1;
            }
        }

        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        var root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "BusinessWarClasse");
        bool firstInstance;
        using (var mutex = new Mutex(true, @"Local\BusinessWarClasse." + WindowsIdentity.GetCurrent().User.Value, out firstInstance))
        {
            if (!firstInstance)
            {
                try
                {
                    var port = File.ReadAllText(Path.Combine(root, "session-port.txt")).Trim();
                    int number;
                    if (int.TryParse(port, out number) && number >= 3000 && number <= 3009)
                    {
                        Open(LocalUrl(number));
                        return 0;
                    }
                }
                catch (IOException) { }
                catch (Win32Exception) { }

                MessageBox.Show("Business War est déjà ouvert. Retrouve sa fenêtre dans la barre des tâches.", "Business War");
                return 0;
            }
            Application.Run(new LauncherWindow(root));
        }
        return 0;
    }

    internal static string LocalUrl(int port)
    {
        return "http://localhost:" + port + "/";
    }

    internal static void Open(string url)
    {
        Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
    }

    internal static string Install(string root)
    {
        var versions = Path.Combine(root, "versions");
        var version = Assembly.GetExecutingAssembly().GetName().Version.ToString();
        var installed = Path.Combine(versions, version);
        if (IsComplete(installed)) return installed;

        Directory.CreateDirectory(versions);
        var staging = Path.Combine(versions, "install-" + Path.GetRandomFileName());
        Directory.CreateDirectory(staging);
        try
        {
            using (var payload = Assembly.GetExecutingAssembly().GetManifestResourceStream("BusinessWar.Payload"))
            using (var archive = new ZipArchive(payload, ZipArchiveMode.Read))
            {
                var prefix = Path.GetFullPath(staging) + Path.DirectorySeparatorChar;
                foreach (var entry in archive.Entries)
                {
                    var target = Path.GetFullPath(Path.Combine(staging, entry.FullName));
                    if (!target.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
                        throw new InvalidDataException("Chemin de fichier incorrect dans le programme d’installation.");
                    if (entry.Name.Length == 0)
                        Directory.CreateDirectory(target);
                    else
                    {
                        Directory.CreateDirectory(Path.GetDirectoryName(target));
                        using (var source = entry.Open())
                        using (var destination = File.Create(target))
                            source.CopyTo(destination);
                    }
                }
            }

            if (!IsComplete(staging))
                throw new InvalidDataException("Des fichiers de Business War sont manquants.");
            if (Directory.Exists(installed))
                Directory.Move(installed, installed + ".incomplet-" + Guid.NewGuid().ToString("N"));
            Directory.Move(staging, installed);
            return installed;
        }
        finally
        {
            if (Directory.Exists(staging)) Directory.Delete(staging, true);
        }
    }

    private static bool IsComplete(string folder)
    {
        return File.Exists(Path.Combine(folder, @"runtime\node.exe"))
            && File.Exists(Path.Combine(folder, @"server\src\index.js"))
            && File.Exists(Path.Combine(folder, @"server\public\arena-final.dart.js"))
            && File.Exists(Path.Combine(folder, @"server\public\guide.html"))
            && File.Exists(Path.Combine(folder, @"server\node_modules\docx\package.json"));
    }

    private static async Task Verify(string root)
    {
        var installed = Install(root);
        var data = Path.Combine(root, "data");
        if (!File.ReadAllText(Path.Combine(installed, @"server\public\index.html")).Contains("<title>Business War Arena</title>") ||
            !File.ReadAllText(Path.Combine(installed, @"server\public\guide.html")).Contains("Première connexion"))
            throw new InvalidOperationException("L’interface ou le guide est incomplet.");

        int port;
        using (var server = new LocalServer())
        {
            port = await server.Start(installed, data);
            if (String.IsNullOrEmpty(FirstAccess.ReadPassword(Path.Combine(data, FirstAccess.FileName))) ||
                !File.Exists(Path.Combine(data, "business-war.db")))
                throw new InvalidOperationException("Le premier compte n’a pas été créé.");
        }

        var passwordFile = Path.Combine(data, "PREMIER-MOT-DE-PASSE.txt");
        var original = File.ReadAllText(passwordFile);
        if (Install(root) != installed) throw new InvalidOperationException("Réinstallation inattendue.");
        using (var server = new LocalServer())
        {
            if (await server.Start(installed, data) != port || File.ReadAllText(passwordFile) != original)
                throw new InvalidOperationException("Le redémarrage n’a pas conservé les données.");
        }
        Console.WriteLine("Installation, interface, démarrage et conservation du compte vérifiés sur le port " + port + ".");
    }
}

internal sealed class LocalServer : IDisposable
{
    private Process process;
    internal event Action Stopped;

    internal async Task<int> Start(string installed, string data)
    {
        Directory.CreateDirectory(data);
        var start = new ProcessStartInfo(Path.Combine(installed, @"runtime\node.exe"), "src/index.js")
        {
            WorkingDirectory = Path.Combine(installed, "server"),
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardInput = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true
        };
        foreach (var name in new[] { "JWT_SECRET", "PROFESSOR_PASSWORD", "BUSINESS_WAR_HOSTED", "NODE_OPTIONS", "NODE_PATH" })
            start.EnvironmentVariables.Remove(name);
        start.EnvironmentVariables["PORT"] = "3000";
        start.EnvironmentVariables["DATA_DIR"] = data;
        start.EnvironmentVariables["BUSINESS_WAR_DESKTOP"] = "1";

        const string marker = "BUSINESS_WAR_READY ";
        var ready = new TaskCompletionSource<int>(TaskCreationOptions.RunContinuationsAsynchronously);
        var child = new Process { StartInfo = start, EnableRaisingEvents = true };
        child.OutputDataReceived += (sender, args) =>
        {
            int port;
            if (args.Data != null && args.Data.StartsWith(marker, StringComparison.Ordinal) &&
                int.TryParse(args.Data.Substring(marker.Length), out port))
                ready.TrySetResult(port);
        };
        child.ErrorDataReceived += (sender, args) => { };
        child.Exited += (sender, args) =>
        {
            ready.TrySetException(new InvalidOperationException("Le serveur Business War s’est arrêté pendant le démarrage."));
            var stopped = Stopped;
            if (stopped != null) stopped();
        };
        try
        {
            child.Start();
            process = child;
            child.BeginOutputReadLine();
            child.BeginErrorReadLine();
            if (await Task.WhenAny(ready.Task, Task.Delay(TimeSpan.FromSeconds(20))) != ready.Task)
                throw new TimeoutException("Business War n’a pas démarré dans le délai prévu.");
            return await ready.Task;
        }
        catch
        {
            if (process == null) child.Dispose();
            else Dispose();
            throw;
        }
    }

    public void Dispose()
    {
        var child = process;
        process = null;
        if (child == null) return;
        try
        {
            if (child.HasExited) return;
            try { child.StandardInput.Close(); }
            catch (IOException) { }
            if (!child.WaitForExit(2000)) child.Kill();
        }
        catch (InvalidOperationException) { }
        finally { child.Dispose(); }
    }
}

internal static class FirstAccess
{
    internal const string FileName = "PREMIER-MOT-DE-PASSE.txt";
    internal const string Username = "professeur";

    internal static string ReadPassword(string file)
    {
        const string prefix = "Mot de passe provisoire : ";
        var line = File.ReadLines(file).FirstOrDefault(value => value.StartsWith(prefix, StringComparison.Ordinal));
        return line == null ? String.Empty : line.Substring(prefix.Length);
    }
}

internal sealed class LauncherWindow : Form
{
    private readonly string root;
    private readonly string sessionFile;
    private readonly string passwordFile;
    private readonly Label status;
    private readonly TextBox address;
    private readonly TextBox classroom;
    private readonly Button openButton;
    private readonly Button copyPassword;
    private readonly TextBox password;
    private readonly Label firstAccessStatus;
    private readonly System.Windows.Forms.Timer firstAccessTimer;
    private readonly Button copyAddress;
    private readonly Button help;
    private readonly Action<string> copyFirstPassword;
    private LocalServer server;
    private string installed;
    private string firstAccessMessage;

    internal LauncherWindow(string root)
        : this(root, text => Clipboard.SetDataObject(text, true, 2, 60))
    {
    }

    internal LauncherWindow(string root, Action<string> copyFirstPassword)
    {
        this.root = root;
        this.copyFirstPassword = copyFirstPassword;
        sessionFile = Path.Combine(root, "session-port.txt");
        passwordFile = Path.Combine(root, "data", FirstAccess.FileName);
        Text = "Business War Arena";
        Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        Font = new Font("Segoe UI", 10);
        BackColor = Color.FromArgb(248, 250, 252);
        ForeColor = Color.FromArgb(25, 42, 62);
        StartPosition = FormStartPosition.CenterScreen;
        AutoScaleMode = AutoScaleMode.Dpi;
        ClientSize = new Size(560, 510);
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;

        var content = new FlowLayoutPanel
        {
            Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown, WrapContents = false,
            Padding = new Padding(24, 18, 24, 12), AutoScroll = true
        };
        var title = Label("Business War");
        title.Font = new Font("Segoe UI", 25, FontStyle.Bold);
        content.Controls.Add(title);
        status = Label("Préparation de Business War…", 500);
        status.AccessibleName = "État de Business War";
        status.Margin = new Padding(3, 1, 3, 16);
        content.Controls.Add(status);

        content.Controls.Add(Label("Sur cet ordinateur"));
        openButton = Button("Ouvrir l’application", delegate { OpenBrowser(address.Text); });
        address = AddAddress(content, openButton, "Adresse sur cet ordinateur");
        content.Controls.Add(Label("Pour les élèves sur le même réseau"));
        copyAddress = Button("Copier l’adresse", delegate { Copy(classroom.Text); });
        classroom = AddAddress(content, copyAddress, "Adresse à remettre aux élèves");
        var firstAccess = Label("Premier accès");
        firstAccess.Font = new Font(Font, FontStyle.Bold);
        content.Controls.Add(firstAccess);
        content.Controls.Add(Label("Identifiant initial : " + FirstAccess.Username));
        content.Controls.Add(Label("Mot de passe provisoire"));
        copyPassword = Button("Copier le mot de passe provisoire", CopyPassword);
        password = AddAddress(content, copyPassword, "Mot de passe provisoire");
        password.Width = 178;
        firstAccessStatus = Label("Les accès s’afficheront quand le serveur sera prêt.", 485);
        firstAccessStatus.AccessibleName = "État du premier accès";
        content.Controls.Add(firstAccessStatus);
        firstAccessTimer = new System.Windows.Forms.Timer { Interval = 1000 };
        firstAccessTimer.Tick += delegate { RefreshFirstAccess(); };
        var actions = Row();
        actions.Margin = new Padding(0, 13, 0, 0);
        help = Button("Guide de présentation", delegate
        {
            OpenBrowser(Path.Combine(installed, @"server\public\guide.html"));
        });
        var quit = Button("Quitter Business War", delegate { Close(); });
        quit.Enabled = true;
        actions.Controls.Add(help);
        actions.Controls.Add(quit);
        content.Controls.Add(actions);
        Controls.Add(content);

        Shown += async delegate { await Launch(); };
        FormClosed += delegate
        {
            firstAccessTimer.Dispose();
            if (server != null) server.Dispose();
            DeleteSession();
        };
    }

    private static Label Label(string text, int width = 0)
    {
        return new Label { AutoSize = true, MaximumSize = new Size(width, 0), Text = text };
    }

    private static FlowLayoutPanel Row()
    {
        return new FlowLayoutPanel { AutoSize = true, WrapContents = false, Margin = new Padding(0, 0, 0, 10) };
    }

    private static Button Button(string text, Action action)
    {
        var button = new Button { Text = text, AutoSize = true, Enabled = false, Padding = new Padding(7, 3, 7, 3) };
        button.Click += delegate { action(); };
        return button;
    }

    private static TextBox AddAddress(Control parent, Button button, string accessibleName)
    {
        var row = Row();
        var box = new TextBox { Width = 260, ReadOnly = true, AccessibleName = accessibleName, Margin = new Padding(3, 6, 9, 3) };
        row.Controls.Add(box);
        row.Controls.Add(button);
        parent.Controls.Add(row);
        return box;
    }

    private async Task Launch()
    {
        try
        {
            DeleteSession();
            installed = await Task.Run(() => Program.Install(root));
            if (IsDisposed) return;
            help.Enabled = true;
            server = new LocalServer();
            server.Stopped += () =>
            {
                try { BeginInvoke(new Action(ShowStopped)); }
                catch (InvalidOperationException) { }
            };
            var port = await server.Start(installed, Path.Combine(root, "data"));
            if (IsDisposed) return;
            File.WriteAllText(sessionFile, port.ToString());
            address.Text = Program.LocalUrl(port);
            var lan = ClassroomAddress();
            classroom.Text = lan == null ? "Réseau local indisponible" : "http://" + lan + ":" + port + "/";
            status.Text = "Business War est prêt. Garde cette fenêtre ouverte pendant la partie.";
            openButton.Enabled = true;
            copyAddress.Enabled = lan != null;
            var firstLogin = RefreshFirstAccess();
            firstAccessTimer.Start();
            if (!firstLogin) OpenBrowser(address.Text);
        }
        catch (Exception error)
        {
            if (IsDisposed) return;
            status.Text = error.Message + " Ferme cette fenêtre, puis relance Business War.";
        }
    }

    private void ShowStopped()
    {
        if (IsDisposed || !openButton.Enabled) return;
        DeleteSession();
        openButton.Enabled = false;
        copyAddress.Enabled = false;
        status.Text = "Le serveur s’est arrêté. Ferme cette fenêtre, puis relance Business War.";
    }

    private void DeleteSession()
    {
        try { File.Delete(sessionFile); }
        catch (IOException) { }
        catch (UnauthorizedAccessException) { }
    }

    private static IPAddress ClassroomAddress()
    {
        try
        {
            return NetworkInterface.GetAllNetworkInterfaces()
                .Where(adapter => adapter.OperationalStatus == OperationalStatus.Up &&
                    (adapter.NetworkInterfaceType == NetworkInterfaceType.Wireless80211 ||
                    adapter.NetworkInterfaceType == NetworkInterfaceType.Ethernet))
                .OrderByDescending(adapter => adapter.NetworkInterfaceType == NetworkInterfaceType.Wireless80211)
                .SelectMany(adapter => adapter.GetIPProperties().UnicastAddresses)
                .Select(entry => entry.Address)
                .FirstOrDefault(ip => ip.AddressFamily == AddressFamily.InterNetwork &&
                    !IPAddress.IsLoopback(ip) && !ip.ToString().StartsWith("169.254.", StringComparison.Ordinal));
        }
        catch (NetworkInformationException) { return null; }
    }

    private void CopyPassword()
    {
        RefreshFirstAccess();
        if (password.TextLength == 0) return;
        try
        {
            copyFirstPassword(password.Text);
            firstAccessStatus.Text = "Mot de passe copié.";
        }
        catch (System.Runtime.InteropServices.ExternalException)
        {
            password.Focus();
            password.SelectAll();
            firstAccessStatus.Text = "Presse-papiers occupé. Tu peux saisir le mot de passe affiché.";
        }
    }

    private bool RefreshFirstAccess()
    {
        try
        {
            var value = FirstAccess.ReadPassword(passwordFile);
            SetFirstAccess(value, value.Length == 0
                ? "Le fichier du premier accès est incomplet. Relance Business War."
                : "Ouvre l’application, puis utilise ces accès pour choisir ton mot de passe.");
            return true;
        }
        catch (FileNotFoundException) { }
        catch (DirectoryNotFoundException) { }
        catch (IOException)
        {
            SetFirstAccess(String.Empty, "Lecture du fichier en cours. Réessaie dans un instant.");
            return true;
        }
        catch (UnauthorizedAccessException)
        {
            SetFirstAccess(String.Empty, "Impossible de lire les accès du premier démarrage.");
            return true;
        }
        SetFirstAccess(String.Empty, "Utilise les identifiants choisis à la première connexion.");
        return false;
    }

    private void SetFirstAccess(string value, string message)
    {
        if (password.Text == value && firstAccessMessage == message) return;
        password.Text = value;
        copyPassword.Enabled = value.Length > 0;
        firstAccessMessage = message;
        firstAccessStatus.Text = message;
    }

    private void Copy(string text)
    {
        try
        {
            Clipboard.SetText(text);
            status.Text = "Copié. Garde cette fenêtre ouverte pendant la partie.";
        }
        catch (System.Runtime.InteropServices.ExternalException)
        {
            status.Text = "Le presse-papiers est occupé. Réessaie dans un instant.";
        }
    }

    private void OpenBrowser(string url)
    {
        try { Program.Open(url); }
        catch (Win32Exception)
        {
            status.Text = "Ouvre l’adresse affichée ci-dessous dans ton navigateur.";
        }
    }
}

