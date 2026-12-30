package org.questleiste.handy;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.content.Context;
import android.content.pm.PackageInfo;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.os.ParcelFileDescriptor;
import android.util.Log;
import java.io.ByteArrayOutputStream;
import java.io.FileInputStream;
import java.io.FileNotFoundException;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import org.json.JSONException;
import org.json.JSONObject;

/** Hierüber liest und schreibt der PC per Kabel: "content read" und "content write" in der Shell von adb. */
public final class Abgleich extends ContentProvider {
    private static volatile long zuletzt;

    @Override public ParcelFileDescriptor openFile(Uri uri, String modus) throws FileNotFoundException {
        try {
            final ParcelFileDescriptor[] rohr = ParcelFileDescriptor.createPipe();
            if (modus.contains("w")) {
                final String wohin = uri.getPath();
                new Thread(() -> { if ("/karte".equals(wohin)) karteEmpfangen(rohr[0]); else if ("/fotos".equals(wohin)) fotosEmpfangen(rohr[0]); else empfangen(rohr[0]); }).start();
                return rohr[1];
            }
            if (uri.getPath() != null && uri.getPath().startsWith("/foto/")) { final byte[] b = Fotos.lesen(getContext(), uri.getLastPathSegment()); senden(rohr[1], b); return rohr[0]; }
            // Neues aus Kalender und Kontakten geht gleich mit, auch wenn die App zu ist. Beim Prüfen kurz danach nicht nochmal.
            if (System.currentTimeMillis() - zuletzt > 60000) { if (Quellen.holen(getContext())) melden(); zuletzt = System.currentTimeMillis(); }
            final byte[] daten = mitVersion(getContext(), Speicher.lesen(getContext())).getBytes(StandardCharsets.UTF_8);
            senden(rohr[1], daten);
            return rohr[0];
        } catch (IOException e) { throw new FileNotFoundException(e.getMessage()); }
    }

    private static void senden(ParcelFileDescriptor rohr, byte[] b) {
        new Thread(() -> {
            try (FileOutputStream s = new ParcelFileDescriptor.AutoCloseOutputStream(rohr)) { s.write(b); } catch (IOException e) { Log.w("Questleiste", "Lesen abgebrochen"); }
        }).start();
    }
    private void fotosEmpfangen(ParcelFileDescriptor rohr) {
        try { Fotos.empfangen(getContext(), new ParcelFileDescriptor.AutoCloseInputStream(rohr)); melden(); }
        catch (IOException e) { Log.w("Questleiste", "Fotos nicht übernommen: " + e.getClass().getSimpleName()); }
    }

    private void empfangen(ParcelFileDescriptor rohr) {
        try (FileInputStream s = new ParcelFileDescriptor.AutoCloseInputStream(rohr)) {
            ByteArrayOutputStream b = new ByteArrayOutputStream();
            byte[] teil = new byte[65536];
            for (int n; (n = s.read(teil)) > 0; ) b.write(teil, 0, n);
            // Ein abgerissenes Kabel hinterlässt unvollständiges JSON, das lehnt der Speicher ab.
            if (Speicher.ersetzen(getContext(), new String(b.toByteArray(), StandardCharsets.UTF_8))) melden();
        } catch (Exception e) { Log.w("Questleiste", "Abgleich nicht übernommen: " + e.getClass().getSimpleName()); }
    }

    /** Die Karte ist eine ZIP-Datei mit Kacheln. Sie ersetzt die alte erst, wenn sie ganz da ist und sich öffnen lässt. */
    private void karteEmpfangen(ParcelFileDescriptor rohr) {
        try {
            if (Kartendatei.ersetzen(getContext(), new ParcelFileDescriptor.AutoCloseInputStream(rohr))) melden();
        } catch (IOException e) { Log.w("Questleiste", "Karte nicht übernommen: " + e.getClass().getSimpleName()); }
    }

    /** Der PC vergleicht die Version mit seiner eigenen, die ältere Seite wird aktualisiert. */
    private static String mitVersion(Context c, String text) throws IOException {
        try {
            PackageInfo p = c.getPackageManager().getPackageInfo(c.getPackageName(), 0);
            return new JSONObject(text).put("app", new JSONObject().put("nr", p.versionCode).put("name", p.versionName).put("karte", Kartendatei.stand(c)).put("fotos", Fotos.liste(c))).toString();
        } catch (JSONException | PackageManager.NameNotFoundException e) { throw new IOException(e); }
    }

    private static void melden() { Runnable r = Speicher.beiNeuem; if (r != null) new Handler(Looper.getMainLooper()).post(r); }

    @Override public boolean onCreate() { return true; }
    @Override public String getType(Uri uri) { return "application/json"; }
    @Override public Cursor query(Uri u, String[] p, String s, String[] a, String o) { return null; }
    @Override public Uri insert(Uri u, ContentValues v) { return null; }
    @Override public int delete(Uri u, String s, String[] a) { return 0; }
    @Override public int update(Uri u, ContentValues v, String s, String[] a) { return 0; }
}
