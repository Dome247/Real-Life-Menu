package org.questleiste.handy;

import android.Manifest;
import android.app.Activity;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.provider.Settings;
import android.util.Base64;
import android.view.View;
import android.webkit.JavascriptInterface;
import android.webkit.RenderProcessGoneDetail;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

/** Zeigt die Oberfläche aus assets/web. Sie ist ganz in der App enthalten, Links nach draußen gibt es nicht. */
public final class Fenster extends Activity {
    private WebView web;
    private long gefragt;
    private Kompass kompass;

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
            // Braucht das Handy Speicher, beendet Android die Anzeige. Ohne das hier bliebe das Fenster leer.
            @Override public boolean onRenderProcessGone(WebView v, RenderProcessGoneDetail d) { recreate(); return true; }
        });
        web.setWebChromeClient(new WebChromeClient());
        kompass = new Kompass(this, g -> web.evaluateJavascript("window.richtung && richtung(" + g + ")", null));
        setContentView(web);
        web.loadUrl("file:///android_asset/web/index.html");
        Speicher.beiNeuem = () -> web.evaluateJavascript("window.neuerStand && neuerStand()", null);
    }
    // Nach Mitternacht oder einem Abgleich im Hintergrund soll der richtige Tag dastehen.
    @Override protected void onResume() { super.onResume(); kompass.vorn(true); neu(); holen(); }
    @Override protected void onPause() { kompass.vorn(false); super.onPause(); }
    private void neu() { web.evaluateJavascript("window.neuerStand && neuerStand()", null); }
    private void holen() { new Thread(() -> { if (Quellen.holen(getApplicationContext())) runOnUiThread(() -> { if (!isDestroyed()) neu(); }); }).start(); }
    @Override public void onRequestPermissionsResult(int nr, String[] rechte, int[] antwort) {
        // Nach zweimal Ablehnen fragt Android nicht mehr, dann geht es nur in den Einstellungen der App.
        if (rechte.length > 0 && !Quellen.darf(this, rechte[0]) && !shouldShowRequestPermissionRationale(rechte[0]) && System.currentTimeMillis() - gefragt < 400)
            startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", getPackageName(), null)));
        neu(); holen();
    }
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
        /** Welche Quellen die App lesen darf, zum Beispiel "kalender,kontakte". */
        @JavascriptInterface public String darf() {
            return (Quellen.darf(Fenster.this, Manifest.permission.READ_CALENDAR) ? "kalender," : "") + (Quellen.darf(Fenster.this, Manifest.permission.READ_CONTACTS) ? "kontakte" : "");
        }
        @JavascriptInterface public void erlauben(String art) {
            runOnUiThread(() -> { gefragt = System.currentTimeMillis(); requestPermissions(new String[] {"kontakte".equals(art) ? Manifest.permission.READ_CONTACTS : Manifest.permission.READ_CALENDAR}, 1); });
        }
        @JavascriptInterface public String version() {
            try { return getPackageManager().getPackageInfo(getPackageName(), 0).versionName; } catch (Exception e) { return ""; }
        }
        /** Eine Kachel der Karte, Base64. Leer, wenn sie nicht dabei ist. */
        @JavascriptInterface public String kachel(String name) { return Base64.encodeToString(Kartendatei.kachel(Fenster.this, name), Base64.NO_WRAP); }
        @JavascriptInterface public String kartenStand() { return Kartendatei.stand(Fenster.this); }
        @JavascriptInterface public void kompass(boolean an, double lat, double lon) { runOnUiThread(() -> kompass.wunsch(an, lat, lon)); }
        @JavascriptInterface public void holen() { Fenster.this.holen(); }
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
