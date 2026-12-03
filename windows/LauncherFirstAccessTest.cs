using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Web.Script.Serialization;
using System.Windows.Forms;

internal static class LauncherFirstAccessTest
{
    [STAThread]
    private static int Main(string[] args)
    {
        if (args.Length != 2 || Directory.Exists(args[1]))
        {
            Console.Error.WriteLine("Usage : test.exe lanceur.exe nouveau-dossier-de-test");
            return 2;
        }

        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        var binary = Assembly.LoadFrom(Path.GetFullPath(args[0]));
        var clipboardText = String.Empty;
        var clipboardBlocked = false;
        Action<string> clipboard = delegate(string value)
        {
            if (clipboardBlocked) throw new ExternalException();
            clipboardText = value;
        };
        var form = (Form)Activator.CreateInstance(binary.GetType("LauncherWindow", true),
            BindingFlags.Instance | BindingFlags.NonPublic, null,
            new object[] { Path.GetFullPath(args[1]), clipboard }, null);
        form.ShowInTaskbar = false;
        form.Opacity = 0;
        var all = ControlsOf(form).ToArray();
        var address = all.OfType<TextBox>().Single(box => box.AccessibleName == "Adresse sur cet ordinateur");
        var password = all.OfType<TextBox>().Single(box => box.AccessibleName == "Mot de passe provisoire");
        var id = all.OfType<Label>().Single(label => label.Text == "Identifiant initial : professeur");
        var status = all.OfType<Label>().Single(label => label.AccessibleName == "État du premier accès");
        var serverStatus = all.OfType<Label>().Single(label => label.AccessibleName == "État de Business War");
        var copy = all.OfType<Button>().Single(button => button.Text == "Copier le mot de passe provisoire");
        var launch = all.OfType<Button>().Single(button => button.Text == "Ouvrir l’application");
        var success = false;
        var hasSignedIn = false;
        var deadline = DateTime.UtcNow.AddSeconds(45);
        var timer = new Timer { Interval = 200 };
        timer.Tick += delegate
        {
            try
            {
                if (DateTime.UtcNow > deadline)
                    throw new TimeoutException("Premier accès : " + status.Text + " Serveur : " + serverStatus.Text);
                if (!launch.Enabled) return;
                if (hasSignedIn)
                {
                    if (password.TextLength != 0 || copy.Enabled) return;
                    if (!status.Text.Contains("identifiants choisis"))
                        throw new InvalidOperationException("Le lanceur ne passe pas à l’état du compte existant.");
                    success = true;
                    form.Close();
                    return;
                }
                if (!id.Visible || !password.Visible || password.TextLength == 0 || !copy.Enabled)
                    throw new InvalidOperationException("Identifiant, mot de passe ou bouton absent.");
                if (!form.ClientRectangle.Contains(form.PointToClient(copy.PointToScreen(copy.ClientRectangle.Location))))
                    throw new InvalidOperationException("Le bouton de copie est hors de la fenêtre.");

                copy.PerformClick();
                if (status.Text != "Mot de passe copié." || clipboardText != password.Text)
                    throw new InvalidOperationException("La copie du mot de passe a échoué.");
                clipboardBlocked = true;
                copy.PerformClick();
                if (!status.Text.Contains("Presse-papiers occupé") || password.SelectedText != password.Text)
                    throw new InvalidOperationException("Le mot de passe doit rester sélectionnable lorsque la copie échoue.");

                var json = new JavaScriptSerializer();
                using (var api = new WebClient { BaseAddress = address.Text, Proxy = null })
                {
                    api.Headers[HttpRequestHeader.ContentType] = "application/json";
                    var login = json.Deserialize<Dictionary<string, object>>(api.UploadString("api/auth/login",
                        json.Serialize(new { username = "professeur", password = password.Text })));
                    api.Headers[HttpRequestHeader.Authorization] = "Bearer " + login["token"];
                    api.Headers[HttpRequestHeader.ContentType] = "application/json";
                    api.UploadString("api/auth/change-password", json.Serialize(
                        new { oldPassword = password.Text, newPassword = "Arena-Verification-2026!" }));
                }
                hasSignedIn = true;
            }
            catch (Exception error)
            {
                Console.Error.WriteLine(error);
                form.Close();
            }
        };
        timer.Start();
        Application.Run(form);
        timer.Dispose();
        if (success) Console.WriteLine("Identifiant visible, clic de copie et presse-papiers bloqué testés. Connexion réussie et accès provisoire retiré.");
        return success ? 0 : 1;
    }

    private static IEnumerable<Control> ControlsOf(Control parent)
    {
        foreach (Control child in parent.Controls)
        {
            yield return child;
            foreach (var descendant in ControlsOf(child)) yield return descendant;
        }
    }
}
