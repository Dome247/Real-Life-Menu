package org.questleiste.handy;

import java.time.DayOfWeek;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.TreeSet;
import java.util.function.Supplier;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Macht aus Kalendereinträgen und Kontakten Quests und Glossareinträge. Die Kalenderregeln sind dieselben wie in Handy.ps1 am PC. Ohne Android, damit es sich am PC prüfen lässt. */
final class Umwandler {
    static final String[] FELDER = {"titel", "datum", "zeit", "ort", "notiz", "wiederholung", "abstand", "bis", "wer", "kategorie", "text"};

    static final class Eintrag {
        String id, sync = "", naechster = "";
        boolean glossar, kontakt, abo;   // abo: aus einem abonnierten Kalender wie Feiertage
        final Map<String, String> w = new HashMap<>();
        Eintrag(String id) { this.id = id; for (String f : FELDER) w.put(f, ""); }
        String stand() { StringBuilder b = new StringBuilder(); for (String f : FELDER) b.append(f.equals(FELDER[0]) ? "" : "\u0001").append(w.get(f)); return b.toString(); }
    }
    static final class Serie {
        final String art; final LocalDate start; final int abstand;
        Serie(String art, LocalDate start, int abstand) { this.art = art; this.start = start; this.abstand = abstand > 1 ? abstand : 0; }
    }

    // --- Kalender ---
    static LocalDateTime zeit(long ms, boolean ganztags, ZoneId zone) { return LocalDateTime.ofInstant(Instant.ofEpochMilli(ms), ganztags ? ZoneOffset.UTC : zone); }
    private static String eng(String t) { return t == null ? "" : t.replaceAll("\\s+", " ").trim(); }
    static String notiz(String t) {
        if (t == null) return "";
        if (Pattern.compile("</?[a-zA-Z][^>]*>").matcher(t).find()) {
            t = t.replaceAll("(?i)<br\\s*/?>|</p>|</li>", "\n").replaceAll("<[^>]+>", "").replace("&nbsp;", " ").replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&#39;", "'").replace("&amp;", "&");
        }
        return t.replace("\r", "").replaceAll("\n{3,}", "\n\n").trim().replace("\n", "\r\n");
    }

    /** Leere Liste heißt: Diese Wiederholung kennt die Questleiste nicht. */
    static List<Serie> regel(String regel, LocalDate start) {
        Map<String, String> r = new HashMap<>();
        for (String t : regel.split(";")) { int i = t.indexOf('='); if (i > 0) r.put(t.substring(0, i), t.substring(i + 1)); }
        List<Serie> aus = new ArrayList<>();
        int abstand = 1;
        try { if (r.containsKey("INTERVAL")) abstand = Integer.parseInt(r.get("INTERVAL").trim()); } catch (NumberFormatException e) { return aus; }
        List<String> kuerzel = Arrays.asList("SU", "MO", "TU", "WE", "TH", "FR", "SA"), tage = new ArrayList<>();
        for (String t : r.getOrDefault("BYDAY", "").split(",")) if (!t.isEmpty()) tage.add(t);
        if (r.containsKey("BYSETPOS") || r.containsKey("BYWEEKNO") || r.containsKey("BYYEARDAY") || abstand > 999) return aus;
        String monat = r.get("BYMONTH"), tag = r.get("BYMONTHDAY");
        boolean gleicherTag = tag == null || tag.equals(String.valueOf(start.getDayOfMonth()));
        switch (r.getOrDefault("FREQ", "")) {
            case "DAILY": if (tage.isEmpty() && monat == null) aus.add(new Serie("taeglich", start, abstand)); break;
            case "WEEKLY":
                if (abstand == 1 && String.join(",", new TreeSet<>(tage)).equals("FR,MO,TH,TU,WE") && tage.size() == 5) { aus.add(new Serie("werktags", start, 1)); break; }
                if (!kuerzel.containsAll(tage)) break;
                int heute = start.getDayOfWeek().getValue() % 7;
                if (tage.isEmpty()) tage.add(kuerzel.get(heute));
                boolean sonntag = "SU".equals(r.get("WKST"));
                int versatz = sonntag ? heute : (heute + 6) % 7;
                for (String t : tage) {
                    int i = kuerzel.indexOf(t); if (!sonntag) i = (i + 6) % 7;
                    LocalDate d = start.plusDays(i - versatz); if (d.isBefore(start)) d = d.plusDays(7L * abstand);
                    aus.add(new Serie("woechentlich", d, abstand));
                }
                break;
            case "MONTHLY": if (tage.isEmpty() && gleicherTag) aus.add(new Serie("monatlich", start, abstand)); break;
            case "YEARLY": if (tage.isEmpty() && gleicherTag && (monat == null || monat.equals(String.valueOf(start.getMonthValue())))) aus.add(new Serie("jaehrlich", start, abstand)); break;
            default:
        }
        return aus;
    }

    static LocalDate naechster(LocalDate start, String art, int abstand, String bis, LocalDate ab) {
        int n = Math.max(1, abstand); LocalDate tag = start;
        if (start.isBefore(ab)) {
            if (art.equals("taeglich") || art.equals("woechentlich")) {
                long s = n * (art.equals("taeglich") ? 1L : 7L), d = ChronoUnit.DAYS.between(start, ab);
                tag = start.plusDays((d + s - 1) / s * s);
            } else if (art.equals("monatlich") || art.equals("jaehrlich")) {
                int s = n * (art.equals("monatlich") ? 1 : 12), i = (int) (ChronoUnit.MONTHS.between(YearMonth.from(start), YearMonth.from(ab)) / s);
                do { tag = start.plusMonths((long) i * s); i++; } while (tag.isBefore(ab));
            }
        }
        if (art.equals("werktags")) { if (tag.isBefore(ab)) tag = ab; while (tag.getDayOfWeek() == DayOfWeek.SATURDAY || tag.getDayOfWeek() == DayOfWeek.SUNDAY) tag = tag.plusDays(1); }
        return bis.isEmpty() || tag.toString().compareTo(bis) <= 0 ? tag : null;
    }

    private static long ms(String t) { return Long.parseLong(t.trim()); }
    private static boolean da(String t) { return t != null && !t.isEmpty(); }

    /** folgen: Beginn der nächsten Termine je Eintrag. vorsilben: klein geschrieben, zum Beispiel "ort" -> "ort". */
    static List<Eintrag> kalender(List<Map<String, String>> zeilen, Map<String, List<Long>> folgen, LocalDate heute, ZoneId zone, Map<String, String> vorsilben, String bisText) {
        List<Eintrag> aus = new ArrayList<>(); java.util.Set<String> abos = new java.util.HashSet<>();
        Pattern muster = Pattern.compile("^([^:\\uFF1A]{2,20})\\s*[:\\uFF1A]\\s*(\\S.*)$");
        for (Map<String, String> z : zeilen) {
            String titel = eng(z.get("title"));
            if (titel.isEmpty() || !da(z.get("dtstart")) || "1".equals(z.get("deleted")) || "2".equals(z.get("eventStatus"))) continue;
            String ort = eng(z.get("eventLocation")), notiz = notiz(z.get("description")), id = "t:" + z.get("_id"), sync = da(z.get("_sync_id")) ? "s:" + z.get("_sync_id") : "";
            Matcher m = muster.matcher(titel);
            if (da(z.get("calendar_access_level")) && Integer.parseInt(z.get("calendar_access_level")) < 500) abos.add(id);
            String vorsilbe = m.matches() ? vorsilben.get(m.group(1).trim().toLowerCase(Locale.ROOT)) : null;
            if (vorsilbe != null) {
                Eintrag e = new Eintrag(id); e.sync = sync; e.glossar = true;
                e.w.put("titel", m.group(2).trim()); e.w.put("text", notiz); e.w.put("ort", ort);
                e.w.put("kategorie", vorsilbe.equals("person") ? "Besondere Personen" : ort.isEmpty() ? "Orte" : "Besondere Orte");
                aus.add(e); continue;
            }
            boolean ganz = "1".equals(z.get("allDay"));
            LocalDateTime start = zeit(ms(z.get("dtstart")), ganz, zone); LocalDate tag = start.toLocalDate();
            String uhr = ganz ? "" : String.format(Locale.ROOT, "%02d:%02d", start.getHour(), start.getMinute()), rrule = z.get("rrule");
            if (da(rrule)) {
                String bis = (rrule.contains("UNTIL") || rrule.contains("COUNT")) && da(z.get("lastDate")) ? zeit(ms(z.get("lastDate")) - 1, ganz, zone).toLocalDate().toString() : "";
                List<Serie> serien = regel(rrule, tag);
                for (Serie s : serien) {
                    LocalDate n = naechster(s.start, s.art, s.abstand, bis, heute); if (n == null) continue;
                    String zusatz = serien.size() > 1 ? "/" + s.start.getDayOfWeek().getValue() % 7 : "";
                    aus.add(quest(id + zusatz, sync.isEmpty() ? "" : sync + zusatz, titel, s.start, n, uhr, ort, notiz, s.art, s.abstand, bis));
                }
                if (serien.isEmpty()) {
                    // Nur der nächste Tag. Ist er vorbei, kommt beim nächsten Mal der darauf.
                    LocalDate f = null;
                    for (Long b : folgen.getOrDefault(z.get("_id"), new ArrayList<>())) { LocalDate d = zeit(b, ganz, zone).toLocalDate(); if (!d.isBefore(heute) && (f == null || d.isBefore(f))) f = d; }
                    if (f != null) aus.add(quest(id + "/" + f, sync.isEmpty() ? "" : sync + "/" + f, titel, f, f, uhr, ort, notiz, "", 0, ""));
                }
                continue;
            }
            if (tag.isBefore(heute)) continue;
            if (ganz && da(z.get("dtend"))) {
                LocalDate ende = zeit(ms(z.get("dtend")) - 1, true, zone).toLocalDate();
                if (ende.isAfter(tag)) notiz = (bisText.replace("{0}", ende.toString()) + "\r\n" + notiz).trim();
            }
            aus.add(quest(id, sync, titel, tag, tag, uhr, ort, notiz, "", 0, ""));
        }
        for (Eintrag e : aus) e.abo = abos.contains(e.id.split("/")[0]);
        return aus;
    }
    private static Eintrag quest(String id, String sync, String titel, LocalDate datum, LocalDate naechster, String zeit, String ort, String notiz, String art, int abstand, String bis) {
        Eintrag e = new Eintrag(id); e.sync = sync; e.naechster = naechster.toString();
        e.w.put("titel", titel); e.w.put("datum", datum.toString()); e.w.put("zeit", zeit); e.w.put("ort", ort); e.w.put("notiz", notiz);
        e.w.put("wiederholung", art); e.w.put("abstand", abstand > 0 ? String.valueOf(abstand) : ""); e.w.put("bis", bis);
        return e;
    }

    // --- Kontakte ---
    static final class Kontakt { String schluessel, name = "", geburtstag = "", ort = ""; boolean favorit; final List<String> angaben = new ArrayList<>(); }

    static List<Eintrag> kontakte(Iterable<Kontakt> alle, LocalDate heute, String geburtstagText) {
        List<Eintrag> aus = new ArrayList<>();
        for (Kontakt k : alle) {
            String name = eng(k.name); if (name.isEmpty()) continue;
            Eintrag e = new Eintrag("k:" + k.schluessel); e.glossar = true; e.kontakt = true;
            e.w.put("titel", name); e.w.put("kategorie", k.favorit ? "Besondere Personen" : "Personen"); e.w.put("ort", eng(k.ort)); e.w.put("text", String.join("\r\n", k.angaben));
            aus.add(e);
            LocalDate g = geburtstag(k.geburtstag, heute);
            if (g == null) continue;
            Eintrag q = quest("k:" + k.schluessel + "/g", "", geburtstagText.replace("{0}", name), g, naechster(g, "jaehrlich", 0, "", heute), "", "", "", "jaehrlich", 0, "");
            if (!name.matches(".*[,;&].*")) q.w.put("wer", name); aus.add(q);
        }
        return aus;
    }
    /** "1990-05-04", "19900504" oder ohne Jahr "--05-04". Ohne Jahr zählt das letzte Schaltjahr, damit auch der 29. Februar geht. */
    static LocalDate geburtstag(String t, LocalDate heute) {
        if (t == null) return null;
        Matcher m = Pattern.compile("^(\\d{4}|--?)-?(\\d{2})-?(\\d{2})(\\D.*)?$").matcher(t.trim());
        if (!m.matches()) return null;
        try {
            int jahr = m.group(1).startsWith("-") ? 0 : Integer.parseInt(m.group(1));
            if (jahr < 1800) jahr = heute.getYear() / 4 * 4 - 4;
            LocalDate d = LocalDate.of(jahr, Integer.parseInt(m.group(2)), Integer.parseInt(m.group(3)));
            return d.isAfter(heute) ? null : d;
        } catch (java.time.DateTimeException e) { return null; }
    }

    // --- Übernehmen ---
    private static String feld(Map<String, Object> e, String name) { Object o = e.get(name); String t = o == null ? "" : String.valueOf(o); return t.equals("null") || t.equals("0") ? "" : t; }
    private static Map<String, Object> suche(List<Map<String, Object>> liste, String id) { for (Map<String, Object> e : liste) if (id.equals(feld(e, "id"))) return e; return null; }

    /** gemerkt: Kennung -> {ziel, stand, sync}. Was hier gelöscht wurde, kommt nicht wieder. Liefert, ob sich etwas geändert hat. */
    static boolean uebernehmen(List<Map<String, Object>> quests, List<Map<String, Object>> glossar, Map<String, String[]> gemerkt, List<Eintrag> eintraege, Supplier<String> neueId) {
        boolean anders = false;
        Map<String, String> nachSync = new HashMap<>();
        for (Map.Entry<String, String[]> g : gemerkt.entrySet()) if (!g.getValue()[2].isEmpty()) nachSync.put(g.getValue()[2], g.getKey());
        Map<String, Map<String, Object>> namen = new HashMap<>();
        for (Map<String, Object> g : glossar) namen.putIfAbsent(feld(g, "titel").toLowerCase(Locale.ROOT), g);
        for (Eintrag e : eintraege) {
            String schluessel = e.id; String[] alt = gemerkt.get(e.id);
            if (!e.sync.isEmpty() && nachSync.containsKey(e.sync)) { schluessel = nachSync.get(e.sync); alt = gemerkt.get(schluessel); }
            else if (alt != null && !alt[2].isEmpty() && !e.sync.isEmpty() && !alt[2].equals(e.sync)) alt = null;   // dieselbe Nummer, anderer Termin
            String stand = e.stand();
            if (alt != null && alt[1].equals(stand)) continue;
            String ziel = "";
            if (alt != null && !alt[0].isEmpty()) {
                Map<String, Object> x = suche(e.glossar ? glossar : quests, alt[0]); ziel = alt[0];
                if (x != null) aendern(x, e, alt[1].split("\u0001", -1));
            } else if (e.glossar) ziel = insGlossar(glossar, namen, e, neueId);
            else if (!gibtEs(quests, e)) {
                String frueher = e.abo ? vorgaenger(gemerkt, quests, e) : ""; Map<String, Object> v = frueher.isEmpty() ? null : suche(quests, frueher);
                if (!frueher.isEmpty() && v == null) ziel = frueher;   // letztes Jahr gelöscht, kommt nicht wieder
                else if (v == null || feld(v, "wiederholung").isEmpty()) { Map<String, Object> q = neueQuest(e, neueId.get()); if (e.abo) wieFrueher(q, v); quests.add(q); ziel = feld(q, "id"); }   // sonst kommt es schon von selbst jedes Jahr
            }
            gemerkt.remove(schluessel); gemerkt.put(e.id, new String[] {ziel, stand, e.sync}); anders = true;
        }
        return anders;
    }
    /** Quest zum selben Titel aus einem abonnierten Kalender, zum Beispiel der Feiertag vom letzten Jahr. Sind alle gelöscht, die Kennung einer gelöschten. */
    private static String vorgaenger(Map<String, String[]> gemerkt, List<Map<String, Object>> quests, Eintrag e) {
        String weg = "", da = "", tag = "";
        for (String[] g : gemerkt.values()) {
            String[] s = g[1].split("\u0001", -1);
            if (g[0].isEmpty() || !s[0].equals(e.w.get("titel")) || s.length > 9 && !s[9].isEmpty()) continue;
            if (suche(quests, g[0]) == null) weg = g[0]; else if (s[1].compareTo(tag) >= 0) { da = g[0]; tag = s[1]; }
        }
        return da.isEmpty() ? weg : da;
    }
    /** Einträge aus abonnierten Kalendern gelten nur an ihrem Tag. Eigener Titel, Stern und Bild vom letzten Mal bleiben. */
    private static void wieFrueher(Map<String, Object> q, Map<String, Object> v) {
        if (feld(q, "zeit").isEmpty() && !feld(q, "wiederholung").equals("jaehrlich")) q.put("termin", true);
        if (v == null) return;
        for (String f : new String[] {"titel", "symbol", "feiertag", "termin"}) if (v.get(f) != null && !feld(v, f).isEmpty()) q.put(f, v.get(f));
        q.put("wie", feld(v, "wie").isEmpty() ? feld(v, "id") : feld(v, "wie"));
    }
    private static boolean gibtEs(List<Map<String, Object>> quests, Eintrag e) {
        String art = e.w.get("wiederholung"), wer = e.w.get("wer");
        for (Map<String, Object> q : quests) {
            boolean serie = !art.isEmpty() && art.equals(feld(q, "wiederholung"));
            // Der Geburtstag steht oft schon mit anderem Wortlaut da.
            if (!wer.isEmpty() && serie && feld(q, "datum").length() == 10 && feld(q, "datum").substring(5).equals(e.w.get("datum").substring(5)) && feld(q, "titel").toLowerCase(Locale.ROOT).contains(wer.split(" ")[0].toLowerCase(Locale.ROOT))) return true;
            if (feld(q, "titel").equalsIgnoreCase(e.w.get("titel")) && feld(q, "zeit").equals(e.w.get("zeit")) && (serie || feld(q, "datum").equals(e.naechster))) return true;
        }
        return false;
    }
    private static Map<String, Object> neueQuest(Eintrag e, String id) {
        Map<String, Object> q = new HashMap<>(); q.put("id", id);
        for (String f : new String[] {"titel", "zeit", "ort", "wer", "notiz", "wiederholung", "bis"}) q.put(f, e.w.get(f));
        // Geburtstage behalten ihr Jahr, sonst zählt der nächste Tag.
        q.put("datum", e.id.endsWith("/g") ? e.w.get("datum") : e.naechster); q.put("abstand", zahl(e.w.get("abstand")));
        q.put("bonus", false); q.put("erledigtAm", ""); q.put("quelle", e.id.startsWith("k:") ? "kontakt" : "kalender");
        return q;
    }
    private static int zahl(String t) { return t.isEmpty() ? 0 : Integer.parseInt(t); }
    private static String insGlossar(List<Map<String, Object>> glossar, Map<String, Map<String, Object>> namen, Eintrag e, Supplier<String> neueId) {
        String name = e.w.get("titel"); Map<String, Object> da = namen.get(name.toLowerCase(Locale.ROOT));
        if (da != null) {
            // Selbst geschriebene Einträge bekommen aus den Kontakten nur die fehlende Adresse.
            if (feld(da, "ort").isEmpty() && !e.w.get("ort").isEmpty()) da.put("ort", e.w.get("ort"));
            if (!e.kontakt && !e.w.get("text").isEmpty() && !feld(da, "text").contains(e.w.get("text"))) da.put("text", (feld(da, "text") + "\r\n" + e.w.get("text")).trim());
            return e.kontakt ? "" : feld(da, "id");
        }
        Map<String, Object> g = new HashMap<>(); g.put("id", neueId.get());
        for (String f : new String[] {"titel", "kategorie", "text", "ort"}) g.put(f, e.w.get(f));
        g.put("quelle", e.kontakt ? "kontakt" : "kalender");
        glossar.add(g); namen.put(name.toLowerCase(Locale.ROOT), g);
        return feld(g, "id");
    }
    // Nur was sich in der Quelle geändert hat, wird nachgezogen. Eigene Änderungen an anderen Feldern bleiben.
    private static void aendern(Map<String, Object> x, Eintrag e, String[] alt) {
        for (int i = 0; i < FELDER.length; i++) {
            String f = FELDER[i], neu = e.w.get(f), war = i < alt.length ? alt[i] : "";
            if (Objects.equals(neu, war)) continue;
            if (f.equals("text")) {
                String t = feld(x, "text");
                if (!war.isEmpty() && t.contains(war)) x.put("text", t.replace(war, neu).trim()); else if (!neu.isEmpty() && !t.contains(neu)) x.put("text", (t + "\r\n" + neu).trim());
            } else if (f.equals("datum")) { x.put("datum", e.id.endsWith("/g") ? neu : e.naechster); x.put("erledigtAm", ""); }
            else if (f.equals("abstand")) x.put("abstand", zahl(neu));
            else x.put(f, neu);
        }
    }
    private Umwandler() { }
}
