package org.questleiste.handy;

import android.content.ContentProvider;
import android.content.ContentValues;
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

/** Hierüber liest und schreibt der PC per Kabel: "content read" und "content write" in der Shell von adb. */
public final class Abgleich extends ContentProvider {
    private static volatile long zuletzt;

    @Override public ParcelFileDescriptor openFile(Uri uri, String modus) throws FileNotFoundException {
        try {
            final ParcelFileDescriptor[] rohr = ParcelFileDescriptor.createPipe();
            if (modus.contains("w")) {
                new Thread(() -> empfangen(rohr[0])).start();
                return rohr[1];
            }
            // Neues aus Kalender und Kontakten geht gleich mit, auch wenn die App zu ist. Beim Prüfen kurz danach nicht nochmal.
            if (System.currentTimeMillis() - zuletzt > 60000) { if (Quellen.holen(getContext())) melden(); zuletzt = System.currentTimeMillis(); }
            final byte[] daten = Speicher.lesen(getContext()).getBytes(StandardCharsets.UTF_8);
            new Thread(() -> {
                try (FileOutputStream s = new ParcelFileDescriptor.AutoCloseOutputStream(rohr[1])) { s.write(daten); } catch (IOException e) { Log.w("Questleiste", "Lesen abgebrochen"); }
            }).start();
            return rohr[0];
        } catch (IOException e) { throw new FileNotFoundException(e.getMessage()); }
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

    private static void melden() { Runnable r = Speicher.beiNeuem; if (r != null) new Handler(Looper.getMainLooper()).post(r); }

    @Override public boolean onCreate() { return true; }
    @Override public String getType(Uri uri) { return "application/json"; }
    @Override public Cursor query(Uri u, String[] p, String s, String[] a, String o) { return null; }
    @Override public Uri insert(Uri u, ContentValues v) { return null; }
    @Override public int delete(Uri u, String s, String[] a) { return 0; }
    @Override public int update(Uri u, ContentValues v, String s, String[] a) { return 0; }
}
