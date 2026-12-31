package org.questleiste.handy;

import android.Manifest;
import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.provider.MediaStore;
import android.provider.Settings;
import android.util.Base64;
import android.util.Log;
import android.view.View;
import android.webkit.JavascriptInterface;
import android.webkit.RenderProcessGoneDetail;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import java.io.IOException;

/** Zeigt die Oberfläche aus assets/web. Sie ist ganz in der App enthalten, Links nach draußen gibt es nicht. */
public final class Fenster extends Activity {
    private WebView web;
    private long gefragt;
    private Kompass kompass;
    private Standort standort;
    private static final int KAMERA = 2, GALERIE = 3;
    /** Zu welchem Eintrag das Foto gehört, und das fertige als "eintrag name". Ohne Namen ließ es sich nicht öffnen. */
    private String fotoFuer = "";
    private static volatile String fotoDa = "";
    private static final java.util.concurrent.ExecutorService SUCHE = java.util.concurrent.Executors.newSingleThreadExecutor(),
        WEGE = java.util.concurrent.Executors.newFixedThreadPool(2), KACHELN = java.util.concurrent.Executors.newFixedThreadPool(4);

    @Override protected void onCreate(Bundle stand) {
        super.onCreate(stand);
        if (stand != null) fotoFuer = stand.getString("fotoFuer", "");
        new Thread(() -> { Fotos.aufraeumen(getApplicationContext()); Netz.aufraeumen(getApplicationContext()); }).start();
        web = new WebView(this);
        web.setBackgroundColor(getColor(R.color.grund));
        web.setOverScrollMode(View.OVER_SCROLL_NEVER);
        WebSettings e = web.getSettings();
        e.setJavaScriptEnabled(true);
        e.setAllowFileAccess(false);
        e.setAllowContentAccess(false);
        e.setBlockNetworkLoads(true);   // Die Oberfläche selbst lädt nie etwas nach, ins Internet gehen nur Ortssuche.java und Netz.java.
        web.addJavascriptInterface(new Bruecke(), "Handy");
        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return true; }
            // Braucht das Handy Speicher, beendet Android die Anzeige. Ohne das hier bliebe das Fenster leer.
            @Override public boolean onRenderProcessGone(WebView v, RenderProcessGoneDetail d) { recreate(); return true; }
        });
        web.setWebChromeClient(new WebChromeClient());
        kompass = new Kompass(this, g -> web.evaluateJavascript("window.richtung && richtung(" + g + ")", null), g -> web.evaluateJavascript("window.kompassGenau && kompassGenau(" + (g == 1) + ")", null));
        standort = new Standort(this, (lat, lon, genau) -> web.evaluateJavascript("window.standortDa && standortDa(" + lat + "," + lon + "," + genau + ")", null), () -> web.evaluateJavascript("window.standortAus && standortAus()", null));
        setContentView(web);
        web.loadUrl("file:///android_asset/web/index.html");
        Speicher.beiNeuem = () -> web.evaluateJavascript("window.neuerStand && neuerStand()", null);
    }
    // Nach Mitternacht oder einem Abgleich im Hintergrund soll der richtige Tag dastehen.
    @Override protected void onResume() { super.onResume(); kompass.vorn(true); standort.vorn(true); neu(); holen(); }
    @Override protected void onPause() { kompass.vorn(false); standort.vorn(false); super.onPause(); }
    private void neu() { web.evaluateJavascript("window.neuerStand && neuerStand()", null); }
    private void holen() { new Thread(() -> { if (Quellen.holen(getApplicationContext())) runOnUiThread(() -> { if (!isDestroyed()) neu(); }); }).start(); }
    @Override public void onRequestPermissionsResult(int nr, String[] rechte, int[] antwort) {
        // Nach zweimal Ablehnen fragt Android nicht mehr, dann geht es nur in den Einstellungen der App.
        if (rechte.length > 0 && !Quellen.darf(this, rechte[0]) && !shouldShowRequestPermissionRationale(rechte[0]) && System.currentTimeMillis() - gefragt < 400)
            startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", getPackageName(), null)));
        neu(); holen();
    }
    // Solange die Kamera offen ist, beendet Android die App manchmal. Der Eintrag muss das überstehen.
    @Override protected void onSaveInstanceState(Bundle b) { super.onSaveInstanceState(b); b.putString("fotoFuer", fotoFuer); }
    @Override protected void onActivityResult(int nr, int ergebnis, Intent antwort) {
        super.onActivityResult(nr, ergebnis, antwort);
        final Uri von = nr == KAMERA ? Kamera.ZIEL : nr == GALERIE && antwort != null ? antwort.getData() : null;
        if (ergebnis != RESULT_OK || von == null) return;
        final String fuer = fotoFuer;
        new Thread(() -> {
            String name = "";
            try { name = Fotos.aufnehmen(getApplicationContext(), von); } catch (IOException | RuntimeException | OutOfMemoryError e) { Log.w("Questleiste", "Foto nicht übernommen: " + e.getClass().getSimpleName()); }
            if (nr == KAMERA) Kamera.datei(getApplicationContext()).delete();
            fotoDa = fuer + " " + name;
            runOnUiThread(() -> { if (!isDestroyed()) web.evaluateJavascript("window.fotoAngekommen && fotoAngekommen()", null); });
        }).start();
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
            try {
                if (!Speicher.ersetzen(Fenster.this, text)) return false;
                // Steckt das Handy am PC, hört er hier mit und gleicht gleich ab. Nur Nummer des Standes und Kennung, nie Inhalte.
                org.json.JSONObject d = new org.json.JSONObject(text);
                android.util.Log.w("QuestleisteNeu", "neu " + (d.getInt("version") + 1) + " " + d.getString("kennung").substring(0, 6));
                return true;
            } catch (Exception e) { return false; }
        }
        /** Welche Quellen die App lesen darf, zum Beispiel "kalender,kontakte". */
        @JavascriptInterface public String darf() {
            return (Quellen.darf(Fenster.this, Manifest.permission.READ_CALENDAR) ? "kalender," : "") + (Quellen.darf(Fenster.this, Manifest.permission.READ_CONTACTS) ? "kontakte," : "")
                + (Quellen.darf(Fenster.this, Manifest.permission.ACCESS_COARSE_LOCATION) ? "standort" : "");
        }
        @JavascriptInterface public void erlauben(String art) {
            runOnUiThread(() -> { gefragt = System.currentTimeMillis(); requestPermissions("standort".equals(art) ? new String[] {Manifest.permission.ACCESS_COARSE_LOCATION, Manifest.permission.ACCESS_FINE_LOCATION} : new String[] {"kontakte".equals(art) ? Manifest.permission.READ_CONTACTS : Manifest.permission.READ_CALENDAR}, 1); });
        }
        @JavascriptInterface public String version() {
            try { return getPackageManager().getPackageInfo(getPackageName(), 0).versionName; } catch (Exception e) { return ""; }
        }
        /** Eine Kachel der Karte, Base64. Leer, wenn sie nicht dabei ist. */
        @JavascriptInterface public String kachel(String name) { byte[] b = Kartendatei.kachel(Fenster.this, name); return Base64.encodeToString(b.length > 0 ? b : Netz.kachel(Fenster.this, name), Base64.NO_WRAP); }
        /** Ein Foto aus dem Glossar, Base64. Leer, wenn es noch nicht da ist. */
        @JavascriptInterface public String foto(String name) { return Base64.encodeToString(Fotos.lesen(Fenster.this, name), Base64.NO_WRAP); }
        @JavascriptInterface public void fotoHolen(boolean kamera, String eintrag) {
            runOnUiThread(() -> {
                fotoFuer = eintrag;
                Intent i = new Intent(kamera ? MediaStore.ACTION_IMAGE_CAPTURE : Intent.ACTION_GET_CONTENT);
                if (kamera) {
                    i.putExtra(MediaStore.EXTRA_OUTPUT, Kamera.ZIEL); i.setClipData(ClipData.newRawUri("", Kamera.ZIEL));
                    i.addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION | Intent.FLAG_GRANT_READ_URI_PERMISSION);
                } else i.setType("image/*").addCategory(Intent.CATEGORY_OPENABLE);
                try { startActivityForResult(i, kamera ? KAMERA : GALERIE); }
                catch (ActivityNotFoundException | SecurityException e) { web.evaluateJavascript("window.fotoGehtNicht && fotoGehtNicht()", null); }
            });
        }
        /** Sucht einen Ort im Internet. Die Antwort kommt als ortErgebnis(text, geklappt, treffer). */
        @JavascriptInterface public void ortSuchen(String text, String sprache, boolean heim, double lat, double lon) {
            SUCHE.execute(() -> {
                String treffer = "[]"; boolean ok = false;
                try { treffer = Ortssuche.suche(text, sprache, heim, lat, lon).toString(); ok = true; }
                catch (IOException | org.json.JSONException | RuntimeException e) { Log.w("Questleiste", "Ortssuche: " + e.getClass().getSimpleName()); }
                String ruf = "window.ortErgebnis && ortErgebnis(" + org.json.JSONObject.quote(text) + "," + ok + "," + treffer.replace("\u2028", " ").replace("\u2029", " ") + ")";
                runOnUiThread(() -> { if (!isDestroyed()) web.evaluateJavascript(ruf, null); });
            });
        }
        /** Holt einen Weg, eine Kachel oder das Wetter, siehe Netz.java. Die Antwort kommt als netzDa(art, schluessel, stand, text, zeit). Kacheln liegen danach bei kachel(). */
        @JavascriptInterface public void netz(String art, String k, boolean merken) {
            boolean kachel = "kachel".equals(art);
            (kachel ? KACHELN : WEGE).execute(() -> {
                Netz.Antwort a = Netz.hole(getApplicationContext(), art, k, merken || kachel);
                String text = kachel ? (a.daten.length > 0 ? "da" : "") : new String(a.daten, java.nio.charset.StandardCharsets.UTF_8);
                String ruf = "window.netzDa && netzDa(" + org.json.JSONObject.quote(art) + "," + org.json.JSONObject.quote(k) + "," + a.stand + "," + org.json.JSONObject.quote(text).replace("\u2028", " ").replace("\u2029", " ") + "," + a.zeit + ")";
                runOnUiThread(() -> { if (!isDestroyed()) web.evaluateJavascript(ruf, null); });
            });
        }
        @JavascriptInterface public void standort(boolean an) { runOnUiThread(() -> standort.wunsch(an)); }
        @JavascriptInterface public String fotoAbholen() { String f = fotoDa; fotoDa = ""; return f; }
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
