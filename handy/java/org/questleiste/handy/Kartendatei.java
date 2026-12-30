package org.questleiste.handy;

import android.content.Context;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.zip.ZipEntry;
import java.util.zip.ZipFile;

/** Karte zum Mitnehmen. Der PC packt sie, siehe Save-Kartenpaket in Weltkarte.ps1: je Kachel ein Eintrag "14-1234-5678", dazu stand.txt. */
final class Kartendatei {
    private static final Object SPERRE = new Object();
    private static final long GRENZE = 200L << 20;
    private static ZipFile offen;
    private static String stand = "";

    private static File datei(Context c) { return new File(c.getFilesDir(), "karte.zip"); }

    private static ZipFile oeffne(Context c) throws IOException {
        if (offen == null && datei(c).exists()) { offen = new ZipFile(datei(c)); stand = new String(lesen(offen, "stand.txt"), StandardCharsets.US_ASCII).trim(); }
        return offen;
    }
    private static byte[] lesen(ZipFile z, String name) throws IOException {
        ZipEntry e = z.getEntry(name);
        if (e == null) return new byte[0];
        try (InputStream s = z.getInputStream(e)) { ByteArrayOutputStream b = new ByteArrayOutputStream(); kopiere(s, b); return b.toByteArray(); }
    }
    private static void kopiere(InputStream von, java.io.OutputStream nach) throws IOException {
        byte[] teil = new byte[65536]; long summe = 0;
        for (int n; (n = von.read(teil)) > 0; ) { if ((summe += n) > GRENZE) throw new IOException("zu groß"); nach.write(teil, 0, n); }
    }

    static String stand(Context c) { synchronized (SPERRE) { try { return oeffne(c) == null ? "" : stand; } catch (IOException e) { return ""; } } }
    static byte[] kachel(Context c, String name) { synchronized (SPERRE) { try { ZipFile z = oeffne(c); return z == null ? new byte[0] : lesen(z, name); } catch (IOException e) { return new byte[0]; } } }

    static boolean ersetzen(Context c, InputStream von) throws IOException {
        File neu = new File(c.getFilesDir(), "karte.neu");
        try (InputStream s = von; FileOutputStream z = new FileOutputStream(neu)) { kopiere(s, z); z.getFD().sync(); }
        // Ein abgerissenes Kabel hinterlässt eine ZIP ohne Verzeichnis, die lässt sich nicht öffnen.
        try (ZipFile z = new ZipFile(neu)) { if (lesen(z, "stand.txt").length == 0) throw new IOException("stand.txt"); } catch (IOException e) { neu.delete(); throw e; }
        synchronized (SPERRE) { if (offen != null) { offen.close(); offen = null; } stand = ""; return neu.renameTo(datei(c)); }
    }
    private Kartendatei() { }
}
