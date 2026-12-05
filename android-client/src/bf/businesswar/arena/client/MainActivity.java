package bf.businesswar.arena.client;

import android.app.Activity;
import android.os.Bundle;
import android.net.Uri;
import android.view.View;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Button;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.net.URI;

public final class MainActivity extends Activity {
    private static final int BACKGROUND = 0xff080f1b;
    private WebView web;

    @Override
    public void onCreate(Bundle state) {
        super.onCreate(state);
        connectScreen("");
    }

    private LinearLayout frame() {
        LinearLayout panel = new LinearLayout(this);
        panel.setFitsSystemWindows(true);
        panel.setOrientation(LinearLayout.VERTICAL);
        panel.setBackgroundColor(BACKGROUND);
        return panel;
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }

    private void connectScreen(String error) {
        if (web != null) {
            if (web.getParent() instanceof android.view.ViewGroup)
                ((android.view.ViewGroup) web.getParent()).removeView(web);
            web.destroy();
            web = null;
        }
        LinearLayout panel = frame();
        panel.setPadding(dp(24), dp(24), dp(24), dp(24));
        TextView title = new TextView(this);
        title.setText("Business War Arena");
        title.setTextSize(28);
        panel.addView(title);
        TextView prompt = new TextView(this);
        prompt.setText("Colle le lien de classe envoyé par ton professeur.");
        prompt.setPadding(0, dp(16), 0, dp(10));
        panel.addView(prompt);
        EditText address = new EditText(this);
        address.setSingleLine();
        address.setInputType(android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_VARIATION_URI);
        address.setHint("Adresse du serveur");
        address.setText(getPreferences(MODE_PRIVATE).getString("server", ""));
        panel.addView(address);
        Button open = new Button(this);
        open.setText("Ouvrir Arena");
        panel.addView(open);
        TextView feedback = new TextView(this);
        feedback.setText(error);
        feedback.setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE);
        panel.addView(feedback);
        open.setOnClickListener(view -> {
            URI server = classAddress(address.getText().toString());
            if (server == null) {
                feedback.setText("Vérifie l’adresse indiquée par ton professeur.");
                return;
            }
            getPreferences(MODE_PRIVATE).edit().putString("server", server.toString()).apply();
            openServer(server);
        });
        setContentView(panel);
    }

    static URI serverOrigin(String value) {
        return parseAddress(value, false);
    }

    static URI classAddress(String value) {
        return parseAddress(value, true);
    }

    private static URI parseAddress(String value, boolean keepStudentLink) {
        String address = value.trim();
        if (address.isEmpty()) return null;
        if (!address.contains("://")) address = "http://" + address;
        try {
            URI uri = new URI(address);
            if ((!"https".equalsIgnoreCase(uri.getScheme()) && !"http".equalsIgnoreCase(uri.getScheme())) ||
                    uri.getHost() == null || uri.getUserInfo() != null ||
                    uri.getPort() == 0 || uri.getPort() > 65535) return null;
            String query = keepStudentLink && "espace=etudiant".equals(uri.getRawQuery()) ? "espace=etudiant" : null;
            return new URI(uri.getScheme().toLowerCase(java.util.Locale.ROOT), null,
                    uri.getHost(), uri.getPort(), "/", query, null);
        } catch (java.net.URISyntaxException error) {
            return null;
        }
    }

    private void openServer(URI server) {
        URI origin = serverOrigin(server.toString());
        LinearLayout panel = frame();
        Button reconfigure = new Button(this);
        reconfigure.setText("Changer de serveur");
        reconfigure.setOnClickListener(view -> connectScreen(""));
        panel.addView(reconfigure);
        web = new WebView(this);
        web.getSettings().setJavaScriptEnabled(true);
        web.getSettings().setDomStorageEnabled(true);
        web.getSettings().setAllowFileAccess(false);
        web.getSettings().setAllowContentAccess(false);
        web.getSettings().setMixedContentMode(android.webkit.WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        web.setWebViewClient(new WebViewClient() {
            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                Uri destination = request.getUrl();
                return request.isForMainFrame() && !origin.equals(serverOrigin(destination.toString()));
            }

            @Override
            public void onReceivedError(WebView view, WebResourceRequest request, WebResourceError failure) {
                if (request.isForMainFrame()) view.post(() -> {
                    if (view == web) connectScreen("Serveur injoignable. Vérifie le lien et ta connexion Internet.");
                });
            }
        });
        panel.addView(web, new LinearLayout.LayoutParams(-1, 0, 1));
        setContentView(panel);
        web.loadUrl(server.toString());
    }

    @Override
    public void onBackPressed() {
        if (web == null) super.onBackPressed();
        else if (web.canGoBack()) web.goBack();
        else connectScreen("");
    }

    @Override
    protected void onDestroy() {
        if (web != null) web.destroy();
        super.onDestroy();
    }
}
