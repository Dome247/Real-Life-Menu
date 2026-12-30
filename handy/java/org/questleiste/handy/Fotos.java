package org.questleiste.handy;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Matrix;
import android.media.ExifInterface;
import android.net.Uri;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.HashSet;
import java.util.Iterator;
import java.util.Set;
import java.util.UUID;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;
import org.json.JSONArray;
import org.json.JSONObject;

/** Fotos zu Glossareinträgen, wie Foto.ps1 am PC: kleine Kopien ohne Aufnahmeort. Eine Datei ändert sich nie, ein anderes Foto hat einen neuen Namen. */
final class Fotos {
    private static final int KANTE = 1600;

    private static File ordner(Context c) { File o = new File(c.getFilesDir(), "fotos"); o.mkdirs(); return o; }
    private static File datei(Context c, String name) throws IOException {
        if (name == null || !name.matches("[a-z0-9]{8,40}")) throw new IOException("Name");
        return new File(ordner(c), name + ".jpg");
    }
    private static byte[] alles(InputStream s, int grenze) throws IOException {
        ByteArrayOutputStream b = new ByteArrayOutputStream(); byte[] teil = new byte[65536];
        for (int n; (n = s.read(teil)) > 0; ) { if (b.size() + n > grenze) throw new IOException("zu groß"); b.write(teil, 0, n); }
        return b.toByteArray();
    }
    private static void ablegen(Context c, String name, byte[] b) throws IOException {
        File ziel = datei(c, name), neu = File.createTempFile("foto", ".neu", ordner(c));
        try (FileOutputStream s = new FileOutputStream(neu)) { s.write(b); s.getFD().sync(); }
        if (!neu.renameTo(ziel)) { neu.delete(); throw new IOException("ablegen"); }
    }

    static byte[] lesen(Context c, String name) {
        try (FileInputStream s = new FileInputStream(datei(c, name))) { return alles(s, 40 << 20); } catch (IOException e) { return new byte[0]; }
    }
    static JSONArray liste(Context c) {
        JSONArray a = new JSONArray(); String[] n = ordner(c).list();
        if (n != null) for (String x : n) if (x.endsWith(".jpg")) a.put(x.substring(0, x.length() - 4));
        return a;
    }
    /** Vom PC kommt eine ZIP-Datei, jeder Eintrag heißt wie das Foto. Was vor einem Abriss ganz da war, bleibt. */
    static void empfangen(Context c, InputStream von) throws IOException {
        try (ZipInputStream z = new ZipInputStream(von)) { for (ZipEntry e; (e = z.getNextEntry()) != null; ) { byte[] b = alles(z, 40 << 20); z.closeEntry(); ablegen(c, e.getName(), b); } }
    }

    /** Verkleinert ein Bild, dreht es richtig herum und gibt den Namen der Kopie zurück. */
    static String aufnehmen(Context c, Uri von) throws IOException {
        byte[] roh;
        try (InputStream s = c.getContentResolver().openInputStream(von)) { if (s == null) throw new IOException("leer"); roh = alles(s, 80 << 20); }
        BitmapFactory.Options o = new BitmapFactory.Options(); o.inJustDecodeBounds = true;
        BitmapFactory.decodeByteArray(roh, 0, roh.length, o);
        o.inJustDecodeBounds = false; o.inSampleSize = 1;
        while (Math.max(o.outWidth, o.outHeight) / (o.inSampleSize * 2) >= KANTE) o.inSampleSize *= 2;
        Bitmap b = BitmapFactory.decodeByteArray(roh, 0, roh.length, o);
        if (b == null) throw new IOException("kein Bild");
        int lage = ExifInterface.ORIENTATION_NORMAL;
        try { lage = new ExifInterface(new ByteArrayInputStream(roh)).getAttributeInt(ExifInterface.TAG_ORIENTATION, lage); } catch (IOException e) { /* ohne Angabe bleibt es, wie es ist */ }
        Matrix m = new Matrix(); float f = Math.min(1f, (float) KANTE / Math.max(b.getWidth(), b.getHeight())); m.setScale(f, f);
        m.postRotate(lage == ExifInterface.ORIENTATION_ROTATE_90 ? 90 : lage == ExifInterface.ORIENTATION_ROTATE_180 ? 180 : lage == ExifInterface.ORIENTATION_ROTATE_270 ? 270 : 0);
        b = Bitmap.createBitmap(b, 0, 0, b.getWidth(), b.getHeight(), m, true);
        ByteArrayOutputStream aus = new ByteArrayOutputStream(); b.compress(Bitmap.CompressFormat.JPEG, 85, aus);
        String name = UUID.randomUUID().toString().replace("-", ""); ablegen(c, name, aus.toByteArray());
        return name;
    }

    /** Fotos, die seit 30 Tagen kein Eintrag mehr nennt, kommen weg, wie Clear-Fotos am PC. */
    static void aufraeumen(Context c) {
        try {
            JSONObject d = new JSONObject(Speicher.lesen(c)); JSONArray g = d.getJSONArray("glossar"); Set<String> da = new HashSet<>();
            if (g.length() == 0) return;
            for (int i = 0; i < g.length(); i++) da.add(g.getJSONObject(i).optString("foto") + ".jpg");
            JSONObject w = d.optJSONObject("bildwahl");   // als Bild gewählt, aber noch nicht abgeglichen
            if (w != null) for (Iterator<String> i = w.keys(); i.hasNext(); ) da.add(w.optString(i.next()) + ".jpg");
            JSONArray a = d.optJSONArray("bildaktionen"); for (int i = 0; a != null && i < a.length(); i++) da.add(a.getJSONObject(i).optString("n") + ".jpg");
            File[] alle = ordner(c).listFiles(); long jetzt = System.currentTimeMillis();
            if (alle != null) for (File f : alle) if (da.contains(f.getName())) f.setLastModified(jetzt); else if (jetzt - f.lastModified() > 30L * 86400000) f.delete();
        } catch (Exception e) { /* dann beim nächsten Start */ }
    }
    private Fotos() { }
}
