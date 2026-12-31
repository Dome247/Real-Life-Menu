package org.questleiste.handy;

import android.Manifest;
import android.content.ContentResolver;
import android.content.Context;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.os.Binder;
import android.provider.CalendarContract;
import android.provider.ContactsContract;
import android.util.Log;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/** Holt Neues aus Kalender und Kontakten. Die App hat nur Leserechte, Android lässt sie dort nichts ändern. */
final class Quellen {
    private static final Object SPERRE = new Object();
    private static final String[] SPALTEN = {"_id", "_sync_id", "allDay", "dtstart", "dtend", "eventStatus", "lastDate", "deleted", "rrule", "calendar_access_level", "eventLocation", "title", "description"};

    static boolean darf(Context c, String recht) { return c.checkSelfPermission(recht) == PackageManager.PERMISSION_GRANTED; }

    static boolean holen(Context c) {
        long wer = Binder.clearCallingIdentity();   // aufgerufen auch vom PC, gelesen wird mit den Rechten der App
        try {
            synchronized (SPERRE) {
                for (int i = 0; i < 3; i++) {
                    JSONObject d = new JSONObject(Speicher.lesen(c));
                    if (!eintragen(c, d)) return false;
                    if (Speicher.ersetzen(c, d.toString())) return true;
                }
            }
        } catch (Exception e) { Log.w("Questleiste", "Quellen nicht gelesen: " + e.getClass().getSimpleName()); }
        finally { Binder.restoreCallingIdentity(wer); }
        return false;
    }

    private static boolean eintragen(Context c, JSONObject d) throws Exception {
        JSONObject q = d.optJSONObject("quellen"); if (q == null) return false;
        boolean kalender = q.optBoolean("kalenderAn") && darf(c, Manifest.permission.READ_CALENDAR), kontakte = q.optBoolean("kontakteAn") && darf(c, Manifest.permission.READ_CONTACTS);
        if (!kalender && !kontakte) return false;
        JSONObject aussehen = d.optJSONObject("aussehen"), texte = texte(c);
        String sprache = aussehen == null ? "" : aussehen.optString("sprache");
        if (!texte.has(sprache)) sprache = texte.has(Locale.getDefault().getLanguage()) ? Locale.getDefault().getLanguage() : "en";
        JSONObject t = texte.getJSONObject(sprache);
        LocalDate heute = LocalDate.now(); boolean anders = false;
        List<Umwandler.Eintrag> neu = new ArrayList<>();
        if (kalender) {
            JSONArray alle = kalenderListe(c, q.optJSONArray("kalender"));
            if (!alle.toString().equals(String.valueOf(q.optJSONArray("kalender")))) { q.put("kalender", alle); anders = true; }
            neu.addAll(termine(c, alle, heute, vorsilben(texte), t.getString("bis")));
        }
        if (kontakte) neu.addAll(Umwandler.kontakte(leute(c), heute, t.getString("geburtstag")));
        List<Map<String, Object>> quests = alsListe(d.getJSONArray("quests")), glossar = alsListe(d.getJSONArray("glossar"));
        Map<String, String[]> gemerkt = new LinkedHashMap<>(); JSONObject g = q.optJSONObject("gemerkt");
        if (g != null) for (Iterator<String> i = g.keys(); i.hasNext(); ) { String k = i.next(); JSONArray a = g.getJSONArray(k); gemerkt.put(k, new String[] {a.getString(0), a.getString(1), a.getString(2)}); }
        SecureRandom zufall = new SecureRandom();
        if (Umwandler.uebernehmen(quests, glossar, gemerkt, neu, () -> String.format(Locale.ROOT, "%06x", zufall.nextInt(1 << 24)))) {
            JSONObject m = new JSONObject(); for (Map.Entry<String, String[]> e : gemerkt.entrySet()) m.put(e.getKey(), new JSONArray(e.getValue()));
            q.put("gemerkt", m); d.put("quests", alsJson(quests)); d.put("glossar", alsJson(glossar)); anders = true;
        }
        d.put("quellen", q);
        return anders;
    }

    // Eigene Kalender sind von selbst an, abonnierte wie Feiertage aus. Die Wahl des Nutzers bleibt.
    private static JSONArray kalenderListe(Context c, JSONArray bisher) throws JSONException {
        Map<String, Boolean> wahl = new HashMap<>();
        if (bisher != null) for (int i = 0; i < bisher.length(); i++) wahl.put(bisher.getJSONObject(i).getString("id"), bisher.getJSONObject(i).getBoolean("an"));
        // Kalender ohne einen einzigen Termin bewirken nichts und stehen deshalb nicht zur Wahl.
        java.util.Set<String> voll = new java.util.HashSet<>();
        try (Cursor z = c.getContentResolver().query(CalendarContract.Events.CONTENT_URI, new String[] {"calendar_id"}, "deleted=0", null, null)) { while (z != null && z.moveToNext()) voll.add(z.getString(0)); }
        JSONArray aus = new JSONArray();
        try (Cursor z = c.getContentResolver().query(CalendarContract.Calendars.CONTENT_URI, new String[] {"_id", "calendar_displayName", "calendar_access_level", "visible"}, null, null, "_id")) {
            while (z != null && z.moveToNext()) {
                String id = z.getString(0); boolean eigen = z.getInt(2) >= CalendarContract.Calendars.CAL_ACCESS_OWNER && z.getInt(3) == 1;
                JSONObject k = new JSONObject().put("id", id).put("name", String.valueOf(z.getString(1))).put("an", wahl.containsKey(id) ? wahl.get(id) : eigen);
                aus.put(voll.contains(id) ? k : k.put("leer", true));
            }
        }
        return aus;
    }
    private static List<Umwandler.Eintrag> termine(Context c, JSONArray alle, LocalDate heute, Map<String, String> vorsilben, String bis) throws JSONException {
        List<Map<String, String>> zeilen = new ArrayList<>(); ContentResolver r = c.getContentResolver(); boolean serien = false;
        for (int i = 0; i < alle.length(); i++) {
            if (!alle.getJSONObject(i).getBoolean("an")) continue;
            try (Cursor z = r.query(CalendarContract.Events.CONTENT_URI, SPALTEN, "calendar_id=? AND deleted=0", new String[] {alle.getJSONObject(i).getString("id")}, "dtstart")) {
                while (z != null && z.moveToNext()) {
                    Map<String, String> m = new HashMap<>(); for (int s = 0; s < SPALTEN.length; s++) m.put(SPALTEN[s], z.getString(s));
                    if (m.get("rrule") != null && !m.get("rrule").isEmpty()) serien = true;
                    zeilen.add(m);
                }
            }
        }
        Map<String, List<Long>> folgen = new HashMap<>();
        if (serien) {
            long jetzt = System.currentTimeMillis(), tag = 86400000L;
            try (Cursor z = CalendarContract.Instances.query(r, new String[] {"event_id", "begin"}, jetzt - tag, jetzt + 400 * tag)) {
                while (z != null && z.moveToNext()) folgen.computeIfAbsent(z.getString(0), k -> new ArrayList<>()).add(z.getLong(1));
            }
        }
        return Umwandler.kalender(zeilen, folgen, heute, ZoneId.systemDefault(), vorsilben, bis);
    }

    private static Iterable<Umwandler.Kontakt> leute(Context c) {
        Map<String, Umwandler.Kontakt> alle = new LinkedHashMap<>();
        String event = ContactsContract.CommonDataKinds.Event.CONTENT_ITEM_TYPE, adresse = ContactsContract.CommonDataKinds.StructuredPostal.CONTENT_ITEM_TYPE,
            telefon = ContactsContract.CommonDataKinds.Phone.CONTENT_ITEM_TYPE, post = ContactsContract.CommonDataKinds.Email.CONTENT_ITEM_TYPE, firma = ContactsContract.CommonDataKinds.Organization.CONTENT_ITEM_TYPE;
        try (Cursor z = c.getContentResolver().query(ContactsContract.Data.CONTENT_URI, new String[] {"lookup", "display_name", "starred", "mimetype", "data1", "data2"}, null, null, "display_name, contact_id, mimetype, data1")) {
            while (z != null && z.moveToNext()) {
                String s = z.getString(0), art = z.getString(3), wert = z.getString(4);
                if (s == null) continue;
                Umwandler.Kontakt k = alle.get(s);
                if (k == null) { k = new Umwandler.Kontakt(); k.schluessel = s; k.name = z.getString(1) == null ? "" : z.getString(1); k.favorit = z.getInt(2) == 1; alle.put(s, k); }
                if (wert == null || wert.trim().isEmpty()) continue;
                if (event.equals(art)) { if (z.getInt(5) == ContactsContract.CommonDataKinds.Event.TYPE_BIRTHDAY) k.geburtstag = wert; }
                else if (adresse.equals(art)) { if (k.ort.isEmpty()) k.ort = wert.trim().replaceAll("\\s*\\n\\s*", ", "); }
                else if (telefon.equals(art) || post.equals(art) || firma.equals(art)) {
                    // Dieselbe Nummer steht oft doppelt da, mit und ohne Leerzeichen.
                    boolean da = false; for (String a : k.angaben) if (a.replaceAll("[\\s/()-]", "").equals(wert.replaceAll("[\\s/()-]", ""))) da = true;
                    if (!da) k.angaben.add(wert.trim());
                }
            }
        }
        // Nummern ohne Namen und reine E-Mail-Adressen sind keine Personen.
        alle.values().removeIf(k -> !k.name.matches("(?s).*\\p{L}.*") || k.name.contains("@"));
        return alle.values();
    }

    // --- Texte und JSON ---
    private static JSONObject texte(Context c) throws Exception {
        try (InputStream s = c.getAssets().open("web/quellen.json")) {
            ByteArrayOutputStream b = new ByteArrayOutputStream(); byte[] teil = new byte[8192]; for (int n; (n = s.read(teil)) > 0; ) b.write(teil, 0, n);
            return new JSONObject(new String(b.toByteArray(), StandardCharsets.UTF_8));
        }
    }
    private static Map<String, String> vorsilben(JSONObject texte) throws JSONException {
        Map<String, String> aus = new HashMap<>();
        for (Iterator<String> i = texte.keys(); i.hasNext(); ) { JSONObject t = texte.getJSONObject(i.next()); for (String art : new String[] {"person", "ort"}) aus.put(t.getString(art).replaceAll("[\\s\\u00A0:\\uFF1A]+$", "").toLowerCase(Locale.ROOT), art); }
        return aus;
    }
    private static List<Map<String, Object>> alsListe(JSONArray a) throws JSONException {
        List<Map<String, Object>> aus = new ArrayList<>();
        for (int i = 0; i < a.length(); i++) { JSONObject o = a.getJSONObject(i); Map<String, Object> m = new LinkedHashMap<>(); for (Iterator<String> k = o.keys(); k.hasNext(); ) { String n = k.next(); m.put(n, o.get(n)); } aus.add(m); }
        return aus;
    }
    private static JSONArray alsJson(List<Map<String, Object>> l) throws JSONException {
        JSONArray a = new JSONArray(); for (Map<String, Object> m : l) { JSONObject o = new JSONObject(); for (Map.Entry<String, Object> e : m.entrySet()) o.put(e.getKey(), e.getValue()); a.put(o); } return a;
    }
    private Quellen() { }
}
