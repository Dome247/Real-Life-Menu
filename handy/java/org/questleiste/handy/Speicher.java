package org.questleiste.handy;

import android.content.Context;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.UUID;
import org.json.JSONException;
import org.json.JSONObject;

/** Eine Datei mit Quests, Glossar und Kategorien. Jede Änderung erhöht "version", so merkt der PC, ob sich zwischendurch etwas getan hat. */
final class Speicher {
    private static final Object SPERRE = new Object();
    static volatile Runnable beiNeuem;

    private static File datei(Context c) { return new File(c.getFilesDir(), "daten.json"); }

    static String lesen(Context c) throws IOException {
        synchronized (SPERRE) {
            File f = datei(c), alt = new File(c.getFilesDir(), "daten.alt");
            if (!f.exists() && alt.exists() && !alt.renameTo(f)) throw new IOException("daten.alt");
            if (!f.exists()) {
                // Die Kennung sagt dem PC, ob er dieses Handy schon kennt. Nach einer Neuinstallation ist sie neu.
                schreiben(c, "{\"kennung\":\"" + UUID.randomUUID().toString().replace("-", "") + "\",\"version\":1,\"quests\":[],\"glossar\":[],\"kategorien\":[],\"aussehen\":null}");
            }
            byte[] b = new byte[(int) f.length()];
            try (FileInputStream s = new FileInputStream(f)) {
                int n = 0;
                while (n < b.length) { int k = s.read(b, n, b.length - n); if (k < 0) break; n += k; }
            }
            return new String(b, StandardCharsets.UTF_8);
        }
    }

    /** Übernimmt einen neuen Stand, wenn er auf dem aktuellen aufbaut. */
    static boolean ersetzen(Context c, String text) throws IOException, JSONException {
        synchronized (SPERRE) {
            JSONObject neu = new JSONObject(text), alt = new JSONObject(lesen(c));
            if (neu.getInt("version") != alt.getInt("version") || !neu.getString("kennung").equals(alt.getString("kennung"))) return false;
            neu.getJSONArray("quests"); neu.getJSONArray("glossar"); neu.getJSONArray("kategorien");
            // Was der PC nicht kennt, zum Beispiel "quellen", bleibt stehen.
            for (java.util.Iterator<String> i = alt.keys(); i.hasNext(); ) { String k = i.next(); if (!neu.has(k)) neu.put(k, alt.get(k)); }
            neu.put("version", alt.getInt("version") + 1);
            schreiben(c, neu.toString());
            return true;
        }
    }

    private static void schreiben(Context c, String text) throws IOException {
        File f = datei(c), tmp = new File(c.getFilesDir(), "daten.neu"), alt = new File(c.getFilesDir(), "daten.alt");
        try (FileOutputStream s = new FileOutputStream(tmp)) { s.write(text.getBytes(StandardCharsets.UTF_8)); s.getFD().sync(); }
        if (f.exists()) { alt.delete(); if (!f.renameTo(alt)) throw new IOException("daten.alt"); }
        if (!tmp.renameTo(f)) throw new IOException("daten.json");
    }
    private Speicher() { }
}
