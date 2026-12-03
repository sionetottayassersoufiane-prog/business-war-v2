package bf.businesswar.arena;

import android.app.Activity;
import android.app.DownloadManager;
import android.content.Intent;
import com.sun.jna.Function;
import com.sun.jna.NativeLibrary;
import com.sun.jna.StringArray;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.URL;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;
import android.graphics.Color;
import android.graphics.Typeface;
import android.net.Uri;
import android.os.Bundle;
import android.os.Environment;
import android.view.View;
import android.webkit.CookieManager;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Button;
import android.widget.EditText;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;

public final class MainActivity extends Activity {
    private static final int CHOOSE_IMAGE = 20;
    private final int navy = Color.rgb(19, 44, 72);
    private final int blue = Color.rgb(207, 238, 255);
    private static volatile int localPort;
    private static volatile String startupError;
    private static boolean starting;
    private WebView browser;
    private ValueCallback<Uri[]> imageResult;
    private Uri server;

    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        beginStartup();
    }

    private void beginStartup() {
        LinearLayout panel = new LinearLayout(this);
        panel.setOrientation(LinearLayout.VERTICAL);
        panel.setPadding(dp(25), dp(35), dp(25), dp(25));
        panel.setBackgroundColor(blue);
        ImageView logo = new ImageView(this);
        logo.setImageResource(R.drawable.brand);
        panel.addView(logo, new LinearLayout.LayoutParams(dp(68), dp(68)));
        TextView status = new TextView(this);
        status.setText("2iE Embarquement Â· Groupe 1\nOuverture de Business War");
        status.setPadding(0, dp(16), 0, 0);
        status.setTextColor(navy);
        status.setTextSize(23);
        panel.addView(status);
        setContentView(panel);

        synchronized (MainActivity.class) {
            if (!starting) {
                starting = true;
                new Thread(this::startEngine, "business-war").start();
            }
        }
        new Thread(() -> {
            for (int i = 0; i < 100; i++) {
                if (startupError != null) break;
                if (localPort > 0 && ready(localPort)) {
                    runOnUiThread(() -> {
                        if (isFinishing() || isDestroyed()) return;
                        server = Uri.parse("http://127.0.0.1:" + localPort + "/");
                        showClient();
                        showInitialPassword();
                    });
                    return;
                }
                try { Thread.sleep(150); } catch (InterruptedException error) { return; }
            }
            runOnUiThread(() -> status.setText("Impossible dâ€™ouvrir Business War. " +
                (startupError == null ? "Fermez lâ€™application et rÃ©essayez." : startupError)));
        }, "attente-business-war").start();
    }

    private void showInitialPassword() {
        File directory = new File(getFilesDir(), "parties");
        File file = new File(directory, "PREMIER-MOT-DE-PASSE.txt");
        if (!file.isFile()) return;
        try (java.io.BufferedReader reader = new java.io.BufferedReader(new java.io.InputStreamReader(
                new java.io.FileInputStream(file), java.nio.charset.StandardCharsets.UTF_8))) {
            String line;
            while ((line = reader.readLine()) != null) {
                if (!line.startsWith("Mot de passe provisoire : ")) continue;
                final String password = line.substring("Mot de passe provisoire : ".length());
                android.app.AlertDialog access = new android.app.AlertDialog.Builder(this)
                    .setTitle("Premier accès")
                    .setMessage("Identifiant initial : professeur\n\nMot de passe provisoire : " + password)
                    .setNeutralButton("Copier le mot de passe", null)
                    .setPositiveButton("Continuer", null).show();
                TextView details = access.findViewById(android.R.id.message);
                if (details != null) details.setTextIsSelectable(true);
                android.widget.Button copy = access.getButton(android.content.DialogInterface.BUTTON_NEUTRAL);
                copy.setOnClickListener(view -> {
                    android.content.ClipboardManager clipboard = (android.content.ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
                    if (clipboard != null) {
                        clipboard.setPrimaryClip(android.content.ClipData.newPlainText("Business War", password));
                        copy.setText("Copié");
                    }
                });
                break;
            }
        } catch (java.io.IOException error) {
            Toast.makeText(this,"Le mot de passe initial est indisponible.",Toast.LENGTH_LONG).show();
        }
    }

    private int dp(int size) {
        return Math.round(getResources().getDisplayMetrics().density * size);
    }

    private void startEngine() {
        try {
            File dir = new File(getFilesDir(), "moteur-4");
            if (!dir.exists() && !dir.mkdirs()) throw new IllegalStateException("Dossier local indisponible.");
            File marker = new File(dir, ".ready");
            if (!marker.isFile()) {
                try (ZipInputStream source = new ZipInputStream(getAssets().open("business-war.zip"))) {
                    ZipEntry entry;
                    byte[] buffer = new byte[16384];
                    while ((entry = source.getNextEntry()) != null) {
                        if (entry.isDirectory()) continue;
                        File file = new File(dir, entry.getName());
                        if (!file.getCanonicalPath().startsWith(dir.getCanonicalPath() + File.separator))
                            throw new IllegalStateException("Fichier embarquÃ© invalide.");
                        File parent = file.getParentFile();
                        if (parent != null && !parent.exists() && !parent.mkdirs()) throw new IllegalStateException();
                        try (FileOutputStream output = new FileOutputStream(file)) {
                            int count;
                            while ((count = source.read(buffer)) != -1) output.write(buffer, 0, count);
                        }
                    }
                }
                if (!marker.createNewFile()) throw new IllegalStateException();
            }
            try (ServerSocket socket = new ServerSocket(0, 1, InetAddress.getByName("127.0.0.1"))) {
                localPort = socket.getLocalPort();
            }
            System.setProperty("jna.nosys", "true");
            NativeLibrary runtime = NativeLibrary.getInstance(new File(getApplicationInfo().nativeLibraryDir, "libnode.so").getAbsolutePath());
            Function start = runtime.getFunction("_ZN4node5StartEiPPc");
            String[] args = {"node", new File(dir,"bootstrap.cjs").getAbsolutePath(),
                new File(getFilesDir(),"parties").getAbsolutePath(), String.valueOf(localPort)};
            int exit = start.invokeInt(new Object[]{args.length,new StringArray(args)});
            startupError = "Le moteur local sâ€™est arrÃªtÃ© (" + exit + ").";
        } catch (Throwable error) {
            startupError = error.getClass().getSimpleName() + " : " + error.getMessage();
        }
    }

    private static boolean ready(int port) {
        HttpURLConnection request = null;
        try {
            request = (HttpURLConnection)new URL("http://127.0.0.1:" + port + "/health").openConnection();
            request.setConnectTimeout(200);
            request.setReadTimeout(350);
            return request.getResponseCode() == 200;
        } catch (Exception error) {
            return false;
        } finally {
            if (request != null) request.disconnect();
        }
    }

    private boolean sameServer(Uri uri) {
        return "http".equals(uri.getScheme()) && server.getHost().equals(uri.getHost()) &&
                uri.getPort() == server.getPort() && uri.getUserInfo() == null;
    }

    private void showClient() {
        LinearLayout page = new LinearLayout(this);
        page.setOrientation(LinearLayout.VERTICAL);
        browser = new WebView(this);
        browser.getSettings().setJavaScriptEnabled(true);
        browser.getSettings().setDomStorageEnabled(true);
        browser.getSettings().setAllowFileAccess(false);
        browser.getSettings().setMixedContentMode(android.webkit.WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        browser.getSettings().setSupportMultipleWindows(false);
        browser.setWebViewClient(new WebViewClient() {
            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                return !sameServer(request.getUrl());
            }
        });
        browser.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> callback, FileChooserParams params) {
                if (imageResult != null) imageResult.onReceiveValue(null);
                imageResult = callback;
                Intent picker = new Intent(Intent.ACTION_OPEN_DOCUMENT);
                picker.addCategory(Intent.CATEGORY_OPENABLE);
                picker.setType("image/*");
                startActivityForResult(picker, CHOOSE_IMAGE);
                return true;
            }
        });
        browser.setDownloadListener((url, agent, disposition, type, length) -> {
            Uri document = Uri.parse(url);
            if (!sameServer(document) || document.getPath()==null) return;
            String cookie = CookieManager.getInstance().getCookie(url);

            DownloadManager.Request download = new DownloadManager.Request(document);
            if (cookie != null) download.addRequestHeader("Cookie", cookie);
            if (type != null) download.setMimeType(type);
            download.setTitle("ReÃ§u 2iE Embarquement");
            download.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED);
            download.setDestinationInExternalFilesDir(this, Environment.DIRECTORY_DOWNLOADS, document.getLastPathSegment());
            DownloadManager manager = (DownloadManager) getSystemService(DOWNLOAD_SERVICE);
            manager.enqueue(download);
            Toast.makeText(this, "TÃ©lÃ©chargement du reÃ§u en cours", Toast.LENGTH_SHORT).show();
        });
        page.addView(browser, new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 0, 1));
        setContentView(page);
        browser.loadUrl(server.toString());
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode == CHOOSE_IMAGE && imageResult != null) {
            Uri selected = resultCode == RESULT_OK && data != null ? data.getData() : null;
            imageResult.onReceiveValue(selected == null ? null : new Uri[]{selected});
            imageResult = null;
        }
    }

    @Override
    public void onBackPressed() {
        if (browser != null && browser.canGoBack()) browser.goBack();
        else super.onBackPressed();
    }
}
