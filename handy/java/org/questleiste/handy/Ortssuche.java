package org.questleiste.handy;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.util.Locale;
import org.json.JSONArray;
import org.json.JSONException;

/**
 * Sucht einen Ort bei OpenStreetMap, dieselbe Suche wie Get-Ort in Karte.ps1. Das ist die einzige Stelle der App, die ins Internet geht.
 * Hinaus gehen nur der eingetragene Ort und grob die Gegend des Startorts, nie Titel, Notizen oder Namen von Einträgen.
 */
final class Ortssuche {
    private static final Object SPERRE = new Object();
    private static long zuletzt;

    /** Erst rund 10 km um den Startort, dann die weitere Umgebung. Dahinter die besten aus dem eigenen Land oder weltweit, damit eine Stadt nicht hinter einem gleichnamigen Laden verschwindet. */
    static JSONArray suche(String text, String sprache, boolean heim, double lat, double lon) throws IOException, JSONException {
        String land = Locale.getDefault().getCountry().toLowerCase(Locale.ROOT);
        String fest = "https://nominatim.openstreetmap.org/search?format=jsonv2&addressdetails=1&polygon_geojson=1&polygon_threshold=0.0003&accept-language="
            + URLEncoder.encode(sprache, "UTF-8") + "&q=" + URLEncoder.encode(text, "UTF-8");
        JSONArray da = new JSONArray();
        lat = Math.round(lat * 10) / 10.0; lon = Math.round(lon * 10) / 10.0;   // der genaue Startort bleibt hier
        if (heim) da = hole(fest + kasten(lat, lon, .15, .1));
        if (heim && da.length() == 0) da = hole(fest + kasten(lat, lon, .7, .45));
        JSONArray fern = land.length() == 2 ? hole(fest + "&limit=4&countrycodes=" + land) : new JSONArray();
        if (fern.length() == 0 && da.length() == 0) fern = hole(fest + "&limit=6");
        for (int i = 0; i < fern.length(); i++) da.put(fern.get(i));
        return da;
    }
    private static String kasten(double lat, double lon, double breit, double hoch) { return String.format(Locale.ROOT, "&limit=15&bounded=1&viewbox=%.2f,%.2f,%.2f,%.2f", lon - breit, lat + hoch, lon + breit, lat - hoch); }
    private static JSONArray hole(String adresse) throws IOException, JSONException {
        synchronized (SPERRE) {   // höchstens eine Anfrage pro Sekunde, so will es der Dienst
            long warte = zuletzt + 1100 - System.currentTimeMillis();
            if (warte > 0) try { Thread.sleep(Math.min(warte, 1100)); } catch (InterruptedException e) { throw new IOException("unterbrochen"); }
            HttpURLConnection v = (HttpURLConnection) new URL(adresse).openConnection();
            try {
                v.setConnectTimeout(8000); v.setReadTimeout(12000); v.setInstanceFollowRedirects(false); v.setUseCaches(false);
                v.setRequestProperty("User-Agent", "Real-Life-Menu/1.0 (Android)");
                if (v.getResponseCode() != 200) throw new IOException("Antwort " + v.getResponseCode());
                ByteArrayOutputStream aus = new ByteArrayOutputStream(); byte[] b = new byte[16384];
                try (InputStream s = v.getInputStream()) { int n; while ((n = s.read(b)) > 0) { aus.write(b, 0, n); if (aus.size() > 4_000_000) throw new IOException("zu groß"); } }
                return new JSONArray(aus.toString("UTF-8"));
            } finally { v.disconnect(); zuletzt = System.currentTimeMillis(); }
        }
    }
    private Ortssuche() { }
}
