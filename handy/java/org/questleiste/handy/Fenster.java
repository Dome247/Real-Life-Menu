package org.questleiste.handy;

import android.app.Activity;
import android.graphics.Color;
import android.os.Bundle;
import android.view.View;
import android.webkit.JavascriptInterface;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

/** Zeigt die Oberfläche aus assets/web. Sie ist ganz in der App enthalten, Links nach draußen gibt es nicht. */
public final class Fenster extends Activity {
    private WebView web;

    @Override protected void onCreate(Bundle stand) {
        super.onCreate(stand);
        web = new WebView(this);
        web.setBackgroundColor(getColor(R.color.grund));
        web.setOverScrollMode(View.OVER_SCROLL_NEVER);
        WebSettings e = web.getSettings();
        e.setJavaScriptEnabled(true);
        e.setAllowFileAccess(false);
        e.setAllowContentAccess(false);
        web.addJavascriptInterface(new Bruecke(), "Handy");
        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return true; }
        });
        web.setWebChromeClient(new WebChromeClient());
        setContentView(web);
        web.loadUrl("file:///android_asset/web/index.html");
        Speicher.beiNeuem = () -> web.evaluateJavascript("window.neuerStand && neuerStand()", null);
    }
    // Nach Mitternacht oder einem Abgleich im Hintergrund soll der richtige Tag dastehen.
    @Override protected void onResume() { super.onResume(); web.evaluateJavascript("window.neuerStand && neuerStand()", null); }
    @Override protected void onDestroy() { Speicher.beiNeuem = null; web.destroy(); super.onDestroy(); }
    @Override public void onBackPressed() {
        web.evaluateJavascript("window.zurueck ? zurueck() : false", w -> { if (!"true".equals(w)) moveTaskToBack(true); });
    }

    private final class Bruecke {
        @JavascriptInterface public String laden() {
            try { return Speicher.lesen(Fenster.this); } catch (Exception e) { return ""; }
        }
        @JavascriptInterface public boolean speichern(String text) {
            try { return Speicher.ersetzen(Fenster.this, text); } catch (Exception e) { return false; }
        }
        @JavascriptInterface public void leiste(String farbe, boolean hell) {
            runOnUiThread(() -> {
                try {
                    int f = Color.parseColor(farbe);
                    getWindow().setStatusBarColor(f); getWindow().setNavigationBarColor(f); web.setBackgroundColor(f);
                    web.setSystemUiVisibility(hell ? View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR : 0);
                } catch (IllegalArgumentException e) { /* Farbe unbekannt, dann bleibt sie */ }
            });
        }
    }
}
