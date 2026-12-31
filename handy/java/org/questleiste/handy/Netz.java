package org.questleiste.handy;

import android.content.Context;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Holt Wege, Kartenkacheln und Wetter, dieselben Dienste wie Karte.ps1 und Wetter.ps1. Welche Adressen erlaubt sind, steht fest hier drin,
 * die Oberfläche nennt nur Art und Schlüssel: "weg" foot|lon,lat;lon,lat - "kachel" 14-1234-5678 - "wetter" und "warnung" lat,lon auf etwa einen Kilometer.
 */
final class Netz {
    static final class Antwort { int stand; byte[] daten = new byte[0]; long zeit; }
    private static final String GRAD = "-?\\d{1,3}\\.\\d{5}";
    private static final Pattern WEG = Pattern.compile("(foot|bike|car)\\|(" + GRAD + "," + GRAD + ";" + GRAD + "," + GRAD + ")"),
        ORT = Pattern.compile("(-?\\d{1,2}\\.\\d\\d),(-?\\d{1,3}\\.\\d\\d)"), KACHEL = Pattern.compile("(\\d{1,2})-(\\d{1,6})-(\\d{1,6})");
    private static final String KARTE = "https://tiles.openfreemap.org/";
    private static final long MINUTE = 60_000L, TAG = 1440 * MINUTE, PLATZ = 80L << 20;
    private static final Object WEGSPERRE = new Object();
    private static long letzterWeg;
    private static volatile String vorlage = "";
    private static volatile long vorlageVon;

    private static File ordner(Context c) { return new File(c.getFilesDir(), "netz"); }
    private static File datei(Context c, String art, String k) { return new File(ordner(c), art + "_" + k.replaceAll("[^\\w.-]", "_")); }

    /** Eine unterwegs geladene Kachel, leer, wenn sie nicht da ist. */
    static byte[] kachel(Context c, String name) {
        if (!KACHEL.matcher(name).matches()) return new byte[0];
        try { return lies(datei(c, "kachel", name)); } catch (IOException e) { return new byte[0]; }
    }
    /** stand: 200 geklappt, 0 kein Netz, sonst die Antwort des Dienstes. Ohne merken bleibt nichts auf dem Handy, zum Beispiel bei Wegen ab dem eigenen Standort. */
    static Antwort hole(Context c, String art, String k, boolean merken) {
        Antwort a = new Antwort(); File f = datei(c, art, k); long alter = "kachel".equals(art) ? 90 * TAG : "weg".equals(art) ? 120 * TAG : 15 * MINUTE;
        try {
            if (merken && f.exists() && Math.abs(System.currentTimeMillis() - f.lastModified()) < alter) { a.daten = lies(f); a.zeit = f.lastModified(); a.stand = 200; return a; }
            a.daten = lade(adresse(art, k), art); a.stand = 200; a.zeit = System.currentTimeMillis();
        } catch (Abgelehnt e) { a.stand = e.stand; if ("kachel".equals(art)) vorlage = ""; }
        catch (IOException | JSONException | RuntimeException e) { a.stand = 0; }
        try {
            if (a.stand == 200 && merken) schreib(c, f, a.daten);
            else if (a.stand != 200 && merken && f.exists()) { a.daten = lies(f); a.zeit = f.lastModified(); a.stand = 200; }   // lieber alt als gar nichts
        } catch (IOException e) { /* dann eben ungemerkt */ }
        return a;
    }
    private static String adresse(String art, String k) throws IOException, JSONException {
        Matcher m;
        if ("weg".equals(art) && (m = WEG.matcher(k)).matches()) return "https://routing.openstreetmap.de/routed-" + m.group(1) + "/route/v1/driving/" + m.group(2) + "?overview=full&geometries=geojson";
        if ("wetter".equals(art) && (m = ORT.matcher(k)).matches()) return "https://api.open-meteo.com/v1/forecast?latitude=" + m.group(1) + "&longitude=" + m.group(2)
            + "&current=temperature_2m,relative_humidity_2m,apparent_temperature,precipitation,weather_code,wind_speed_10m,wind_gusts_10m,is_day"
            + "&hourly=temperature_2m,apparent_temperature,precipitation,precipitation_probability,weather_code,wind_gusts_10m,uv_index"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_sum,snowfall_sum,wind_gusts_10m_max&timezone=auto&timeformat=unixtime&forecast_days=7";
        if ("warnung".equals(art) && (m = ORT.matcher(k)).matches()) return "https://api.brightsky.dev/alerts?lat=" + m.group(1) + "&lon=" + m.group(2);
        if ("kachel".equals(art) && (m = KACHEL.matcher(k)).matches()) return vorlage().replace("{z}", m.group(1)).replace("{x}", m.group(2)).replace("{y}", m.group(3));
        throw new IOException("unbekannt");
    }
    /** Der Kartendienst nennt selbst, wo der neueste Stand liegt. */
    private static synchronized String vorlage() throws IOException, JSONException {
        if (vorlage.isEmpty() || System.currentTimeMillis() - vorlageVon > TAG) {
            String v = new JSONObject(new String(lade(KARTE + "planet", ""), StandardCharsets.UTF_8)).getJSONArray("tiles").getString(0);
            if (!v.startsWith(KARTE)) throw new IOException("Adresse");
            vorlage = v; vorlageVon = System.currentTimeMillis();
        }
        return vorlage;
    }
    private static final class Abgelehnt extends IOException { final int stand; Abgelehnt(int stand) { super("Antwort " + stand); this.stand = stand; } }
    private static byte[] lade(String adresse, String art) throws IOException {
        if ("weg".equals(art)) synchronized (WEGSPERRE) {   // höchstens eine Anfrage pro Sekunde, so will es der Dienst
            long warte = letzterWeg + 1100 - System.currentTimeMillis(); letzterWeg = System.currentTimeMillis() + Math.max(0, warte);
            if (warte > 0) try { Thread.sleep(Math.min(warte, 1100)); } catch (InterruptedException e) { throw new IOException("unterbrochen"); }
        }
        HttpURLConnection v = (HttpURLConnection) new URL(adresse).openConnection();
        try {
            v.setConnectTimeout(8000); v.setReadTimeout(15000); v.setInstanceFollowRedirects(false); v.setUseCaches(false);
            v.setRequestProperty("User-Agent", "Real-Life-Menu/1.0 (Android)");
            int stand = v.getResponseCode();
            if (stand == 204) return new byte[0];
            if (stand != 200) throw new Abgelehnt(stand);
            ByteArrayOutputStream aus = new ByteArrayOutputStream(); byte[] b = new byte[16384];
            try (InputStream s = v.getInputStream()) { int n; while ((n = s.read(b)) > 0) { aus.write(b, 0, n); if (aus.size() > 12_000_000) throw new IOException("zu groß"); } }
            return aus.toByteArray();
        } finally { v.disconnect(); }
    }
    private static byte[] lies(File f) throws IOException {
        if (!f.exists()) return new byte[0];
        try (FileInputStream s = new FileInputStream(f)) { ByteArrayOutputStream b = new ByteArrayOutputStream(); byte[] t = new byte[16384]; int n; while ((n = s.read(t)) > 0) b.write(t, 0, n); return b.toByteArray(); }
    }
    private static void schreib(Context c, File f, byte[] daten) throws IOException {
        ordner(c).mkdirs(); File neu = File.createTempFile("neu", ".tmp", ordner(c));
        try (FileOutputStream z = new FileOutputStream(neu)) { z.write(daten); }
        if (!neu.renameTo(f)) neu.delete();
    }
    /** Beim Start: Abgelaufenes weg, und bei mehr als 80 MB das Älteste. */
    static void aufraeumen(Context c) {
        File[] alle = ordner(c).listFiles(); if (alle == null) return;
        long jetzt = System.currentTimeMillis(), summe = 0; long[] zeit = new long[alle.length]; Integer[] folge = new Integer[alle.length];
        for (int i = 0; i < alle.length; i++) { zeit[i] = alle[i].lastModified(); folge[i] = i; }
        Arrays.sort(folge, (a, b) -> Long.compare(zeit[b], zeit[a]));
        for (int i : folge) {
            String n = alle[i].getName(); long hoechstens = n.startsWith("kachel_") ? 90 * TAG : n.startsWith("weg_") ? 120 * TAG : TAG;
            summe += alle[i].length();
            if (summe > PLATZ || jetzt - zeit[i] > hoechstens) alle[i].delete();
        }
    }
    private Netz() { }
}
