// Zeichnet Karten aus den Rohdaten von OpenStreetMap (Vektorkacheln, Schema OpenMapTiles) im eigenen Stil aus kartenstil.txt.
// Dieselben Regeln stehen für das Handy in handy\web\karte.js, Änderungen immer in beiden. Windows bringt nur C# 5 mit.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Net.Http;
using System.Text;
using System.Threading.Tasks;

namespace Questleiste {
    public sealed class Name { public string Text; public string Art; public double X, Y, Winkel, Laenge; public int Rang; }   // X, Y: 0 bis 1 auf der Weltkarte
    public sealed class Bild { public byte[] Png; public List<Name> Namen; }

    // Wege klein speichern: überflüssige Punkte weglassen (Douglas-Peucker) und als Text packen (Encoded Polyline, 5 Stellen).
    // Gelesen wird er auch in handy/web/karte.js.
    public static class Weg {
        public static string Packe(double[] lat, double[] lon, int hoechstens) {
            int n = lat.Length; if (n == 0) return ""; double breite = Math.Cos(lat[0] * Math.PI / 180) * 111320; bool[] bleibt = null; int anzahl = n;
            for (double grenze = 4; ; grenze *= 1.7) {
                bleibt = new bool[n]; bleibt[0] = bleibt[n - 1] = true; anzahl = n > 1 ? 2 : 1; var offen = new Stack<int[]>(); offen.Push(new[] { 0, n - 1 });
                while (offen.Count > 0) {
                    var s = offen.Pop(); int a = s[0], b = s[1], wo = -1; double weit = grenze, bx = (lon[b] - lon[a]) * breite, by = (lat[b] - lat[a]) * 111320, l = bx * bx + by * by;
                    for (int i = a + 1; i < b; i++) {
                        double x = (lon[i] - lon[a]) * breite, y = (lat[i] - lat[a]) * 111320, t = l > 0 ? Math.Max(0, Math.Min(1, (x * bx + y * by) / l)) : 0; x -= t * bx; y -= t * by;
                        double d = Math.Sqrt(x * x + y * y); if (d > weit) { weit = d; wo = i; }
                    }
                    if (wo > 0) { bleibt[wo] = true; anzahl++; offen.Push(new[] { a, wo }); offen.Push(new[] { wo, b }); }
                }
                if (anzahl <= hoechstens) break;
            }
            var aus = new StringBuilder(); int pa = 0, po = 0;
            for (int i = 0; i < n; i++) if (bleibt[i]) { int a = (int)Math.Round(lat[i] * 1e5), o = (int)Math.Round(lon[i] * 1e5); Zahl(aus, a - pa); Zahl(aus, o - po); pa = a; po = o; }
            return aus.ToString();
        }
        static void Zahl(StringBuilder s, int w) { uint v = w < 0 ? ~((uint)w << 1) : (uint)w << 1; while (v >= 32) { s.Append((char)((32 | (v & 31)) + 63)); v >>= 5; } s.Append((char)(v + 63)); }
        // Liefert abwechselnd Breite und Länge.
        public static double[] Lies(string text) {
            var aus = new List<double>(); int i = 0; var w = new int[2];
            while (i < text.Length) {
                for (int k = 0; k < 2 && i < text.Length; k++) { uint v = 0; int s = 0, c; do { c = text[i++] - 63; v |= (uint)(c & 31) << s; s += 5; } while (c >= 32 && i < text.Length); w[k] += (v & 1) != 0 ? ~(int)(v >> 1) : (int)(v >> 1); }
                aus.Add(w[0] / 1e5); aus.Add(w[1] / 1e5);
            }
            return aus.ToArray();
        }
    }
    public static class Maler {
        sealed class Teil { public int Art; public string Klasse; public Dictionary<string, string> Werte; public List<PointF[]> Zuege = new List<PointF[]>(); }
        sealed class Regel { public string Ebene; public HashSet<string> Klassen; public bool Linie; public Color Farbe; public float Breite; public int Von, Bis; public float[] Strich; }
        static readonly Dictionary<string, Dictionary<string, List<Teil>>> speicher = new Dictionary<string, Dictionary<string, List<Teil>>>();
        static List<Regel> regeln = new List<Regel>();
        const int Fein = 2;   // doppelt so viele Punkte, damit es auf scharfen Bildschirmen nicht verschwimmt

        public static void Stil(string text) {
            var neu = new List<Regel>();
            foreach (var zeile in text.Split('\n')) {
                var z = zeile.Trim(); if (z == "" || z[0] == '#') continue;
                var t = z.Split('|');
                neu.Add(new Regel { Ebene = t[0], Klassen = t[1] == "" ? null : new HashSet<string>(t[1].Split(',')), Linie = t[2] == "linie", Farbe = ColorTranslator.FromHtml(t[3]),
                    Breite = t[4] == "" ? 0 : Zahl(t[4]), Von = int.Parse(t[5]), Bis = int.Parse(t[6]), Strich = t[7] == "" ? null : Array.ConvertAll(t[7].Split(','), Zahl) });
            }
            regeln = neu;
        }
        static float Zahl(string t) { return float.Parse(t, CultureInfo.InvariantCulture); }

        // quelle: Datei der Rohkachel mit Stufe qz, sie darf gröber sein als das gewünschte Bild.
        public static Task<Bild> Male(string quelle, int qz, int z, int x, int y, string sprache) {
            return Task.Run(() => {
                var ebenen = Lies(quelle); int stufen = z - qz; double teile = Math.Pow(2, stufen);
                float mass = (float)(256.0 * Fein * teile / 4096), dx = (float)(-(x - (x >> stufen) * teile) * 256 * Fein), dy = (float)(-(y - (y >> stufen) * teile) * 256 * Fein);
                using (var b = new Bitmap(256 * Fein, 256 * Fein)) {
                    using (var g = Graphics.FromImage(b)) {
                        g.SmoothingMode = SmoothingMode.AntiAlias; g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                        foreach (var r in regeln) {
                            if (z < r.Von || z > r.Bis) continue;
                            if (r.Ebene == "grund") { g.Clear(r.Farbe); continue; }
                            List<Teil> da; if (!ebenen.TryGetValue(r.Ebene, out da)) continue;
                            using (var weg = new GraphicsPath(FillMode.Winding)) {
                                foreach (var t in da) {
                                    if (t.Art != (r.Linie ? 2 : 3) && !(r.Linie && t.Art == 3 && r.Ebene == "building")) continue;
                                    if (r.Klassen != null && !r.Klassen.Contains(t.Klasse)) continue;
                                    foreach (var zug in t.Zuege) {
                                        if (zug.Length < (t.Art == 3 ? 3 : 2)) continue;
                                        var p = new PointF[zug.Length];
                                        float x0 = float.MaxValue, y0 = float.MaxValue, x1 = float.MinValue, y1 = float.MinValue;
                                        for (int i = 0; i < p.Length; i++) { float px = zug[i].X * mass + dx, py = zug[i].Y * mass + dy; p[i] = new PointF(px, py); if (px < x0) x0 = px; if (px > x1) x1 = px; if (py < y0) y0 = py; if (py > y1) y1 = py; }
                                        if (x1 < -40 || y1 < -40 || x0 > 256 * Fein + 40 || y0 > 256 * Fein + 40) continue;
                                        if (t.Art == 3) weg.AddPolygon(p); else { weg.StartFigure(); weg.AddLines(p); }
                                    }
                                }
                                if (weg.PointCount == 0) continue;
                                if (!r.Linie) { using (var f = new SolidBrush(r.Farbe)) g.FillPath(f, weg); }
                                else using (var s = new Pen(r.Farbe, Math.Max(0.6f, (float)(r.Breite * Math.Pow(1.5, z - 14))) * Fein)) {
                                    s.LineJoin = LineJoin.Round; if (r.Strich == null) { s.StartCap = LineCap.Round; s.EndCap = LineCap.Round; } else s.DashPattern = r.Strich;
                                    g.DrawPath(s, weg);
                                }
                            }
                        }
                    }
                    using (var aus = new MemoryStream()) { b.Save(aus, System.Drawing.Imaging.ImageFormat.Png); return new Bild { Png = aus.ToArray(), Namen = Namen(ebenen, qz, x >> stufen, y >> stufen, z, sprache) }; }
                }
            });
        }

        // Ab welcher Stufe welche Namen stehen
        static int AbStufe(string art) {
            switch (art) {
                case "country": return 2; case "state": return 6; case "city": return 5; case "town": return 9; case "village": case "island": return 11;
                case "suburb": return 12; case "quarter": case "hamlet": return 13; case "neighbourhood": case "isolated_dwelling": return 15; case "strasse": return 15; case "wasser": return 9; default: return 99;
            }
        }
        static List<Name> Namen(Dictionary<string, List<Teil>> ebenen, int qz, int qx, int qy, int z, string sprache) {
            var aus = new List<Name>(); double welt = Math.Pow(2, qz) * 4096;
            foreach (var ebene in new[] { "place", "water_name", "transportation_name" }) {
                List<Teil> da; if (!ebenen.TryGetValue(ebene, out da)) continue;
                foreach (var t in da) {
                    string art = ebene == "place" ? t.Klasse : ebene == "water_name" ? "wasser" : "strasse", text;
                    if (z < AbStufe(art) || (art == "country" && z > 7) || (art == "state" && z > 8)) continue;
                    if (!t.Werte.TryGetValue("name:" + sprache, out text) && !t.Werte.TryGetValue("name", out text)) continue;
                    var n = new Name { Text = text, Art = art }; string rang; int zahl; n.Rang = t.Werte.TryGetValue("rank", out rang) && int.TryParse(rang, out zahl) ? zahl : 50;
                    if (art == "strasse") {
                        // Der Name steht am längsten geraden Stück.
                        double best = 0; PointF a = new PointF(), b = new PointF();
                        foreach (var zug in t.Zuege) for (int i = 1; i < zug.Length; i++) { double l = Math.Pow(zug[i].X - zug[i - 1].X, 2) + Math.Pow(zug[i].Y - zug[i - 1].Y, 2); if (l > best) { best = l; a = zug[i - 1]; b = zug[i]; } }
                        if (best == 0) continue;
                        n.X = (a.X + b.X) / 2; n.Y = (a.Y + b.Y) / 2; n.Laenge = Math.Sqrt(best) / welt; n.Winkel = Math.Atan2(b.Y - a.Y, b.X - a.X) * 180 / Math.PI;
                        if (n.Winkel > 90) n.Winkel -= 180; if (n.Winkel <= -90) n.Winkel += 180;
                    } else { if (t.Zuege.Count == 0 || t.Zuege[0].Length == 0) continue; var m = t.Zuege[0][t.Zuege[0].Length / 2]; n.X = m.X; n.Y = m.Y; }
                    if (n.X < 0 || n.Y < 0 || n.X >= 4096 || n.Y >= 4096) continue;   // gehört zur Nachbarkachel
                    n.X = (qx * 4096.0 + n.X) / welt; n.Y = (qy * 4096.0 + n.Y) / welt; aus.Add(n);
                }
            }
            return aus;
        }

        // --- Rohkachel lesen (Protocol Buffers, Mapbox Vector Tile 2) ---
        static Dictionary<string, List<Teil>> Lies(string datei) {
            string k = datei + File.GetLastWriteTimeUtc(datei).Ticks;
            lock (speicher) { Dictionary<string, List<Teil>> da; if (speicher.TryGetValue(k, out da)) return da; }
            var neu = Zerlege(Entpackt(File.ReadAllBytes(datei)));
            lock (speicher) { if (speicher.Count > 48) speicher.Clear(); speicher[k] = neu; }
            return neu;
        }
        public static byte[] Entpackt(byte[] b) {
            if (b.Length < 2 || b[0] != 0x1f || b[1] != 0x8b) return b;
            using (var ein = new GZipStream(new MemoryStream(b), CompressionMode.Decompress)) using (var aus = new MemoryStream()) { ein.CopyTo(aus); return aus.ToArray(); }
        }
        // Prüft eine geladene Kachel, bevor sie gespeichert wird.
        public static void Pruefe(byte[] b) { Zerlege(Entpackt(b)); }

        // Lädt eine Rohkachel und nimmt sie nur an, wenn sie sich lesen lässt.
        public static async Task<byte[]> Lade(HttpClient netz, string adresse) {
            using (var a = new HttpRequestMessage(HttpMethod.Get, adresse)) {
                a.Headers.AcceptEncoding.ParseAdd("gzip");
                using (var r = await netz.SendAsync(a).ConfigureAwait(false)) {
                    r.EnsureSuccessStatusCode(); var b = await r.Content.ReadAsByteArrayAsync().ConfigureAwait(false); Pruefe(b); return b;
                }
            }
        }
        // Karte fürs Handy: eine ZIP-Datei mit den ausgepackten Kacheln und ihrem Stand
        public static void Packe(string ordner, string[] namen, string stand, string ziel) {
            string neu = ziel + ".neu"; File.Delete(neu);
            using (var z = new ZipArchive(File.Create(neu), ZipArchiveMode.Create)) {
                using (var s = z.CreateEntry("stand.txt").Open()) { var b = Encoding.ASCII.GetBytes(stand); s.Write(b, 0, b.Length); }
                foreach (var n in namen) { var b = Entpackt(File.ReadAllBytes(Path.Combine(ordner, n + ".pbf"))); using (var s = z.CreateEntry(n, CompressionLevel.Optimal).Open()) s.Write(b, 0, b.Length); }
            }
            File.Copy(neu, ziel, true); File.Delete(neu);
        }

        static ulong Nr(byte[] b, ref int i) { ulong w = 0; for (int s = 0; s < 70; s += 7) { byte c = b[i++]; w |= (ulong)(c & 127) << s; if (c < 128) return w; } throw new InvalidDataException(); }
        static int Laenge(byte[] b, ref int i, int ende) { ulong l = Nr(b, ref i); if (l > (ulong)(ende - i)) throw new InvalidDataException(); return (int)l; }
        static void Weiter(byte[] b, ref int i, int typ, int ende) { if (typ == 0) Nr(b, ref i); else if (typ == 1) i += 8; else if (typ == 5) i += 4; else if (typ == 2) i += Laenge(b, ref i, ende); else throw new InvalidDataException(); }

        static Dictionary<string, List<Teil>> Zerlege(byte[] b) {
            var aus = new Dictionary<string, List<Teil>>(); int i = 0;
            while (i < b.Length) { int k = (int)Nr(b, ref i); if (k == 26) { int l = Laenge(b, ref i, b.Length); Ebene(b, i, i + l, aus); i += l; } else Weiter(b, ref i, k & 7, b.Length); }
            return aus;
        }
        static void Ebene(byte[] b, int i, int ende, Dictionary<string, List<Teil>> aus) {
            string name = ""; var teile = new List<int[]>(); var schluessel = new List<string>(); var werte = new List<string>(); int weite = 4096;
            while (i < ende) {
                int k = (int)Nr(b, ref i);
                if (k == 10) { int l = Laenge(b, ref i, ende); name = Encoding.UTF8.GetString(b, i, l); i += l; }
                else if (k == 18) { int l = Laenge(b, ref i, ende); teile.Add(new[] { i, i + l }); i += l; }
                else if (k == 26) { int l = Laenge(b, ref i, ende); schluessel.Add(Encoding.UTF8.GetString(b, i, l)); i += l; }
                else if (k == 34) { int l = Laenge(b, ref i, ende); werte.Add(Wert(b, i, i + l)); i += l; }
                else if (k == 40) weite = (int)Nr(b, ref i);
                else Weiter(b, ref i, k & 7, ende);
            }
            // Hausnummern und Läden werden nicht gezeichnet.
            if (name == "poi" || name == "housenumber") return;
            bool beschriftet = name == "place" || name == "water_name" || name == "transportation_name"; string klasse = name == "boundary" ? "admin_level" : "class"; float mass = 4096f / weite;
            var liste = new List<Teil>(teile.Count);
            foreach (var t in teile) {
                var teil = new Teil(); int j = t[0]; int gVon = 0, gBis = 0; bool weg = false;
                while (j < t[1]) {
                    int k = (int)Nr(b, ref j);
                    if (k == 18) {
                        int l = Laenge(b, ref j, t[1]), e = j + l;
                        while (j < e) {
                            int s = (int)Nr(b, ref j), w = (int)Nr(b, ref j); if (s >= schluessel.Count || w >= werte.Count) continue;
                            if (schluessel[s] == klasse) teil.Klasse = werte[w];
                            if (name == "boundary" && schluessel[s] == "maritime" && werte[w] == "1") weg = true;
                            if (beschriftet) { if (teil.Werte == null) teil.Werte = new Dictionary<string, string>(); teil.Werte[schluessel[s]] = werte[w]; }
                        }
                    } else if (k == 24) teil.Art = (int)Nr(b, ref j);
                    else if (k == 34) { int l = Laenge(b, ref j, t[1]); gVon = j; gBis = j + l; j = gBis; }
                    else Weiter(b, ref j, k & 7, t[1]);
                }
                if (weg) continue;
                if (teil.Werte == null) teil.Werte = new Dictionary<string, string>();
                int px = 0, py = 0; var zug = new List<PointF>();
                while (gVon < gBis) {
                    int befehl = (int)Nr(b, ref gVon), was = befehl & 7, wieoft = befehl >> 3;
                    if (was == 7) continue;
                    if (was == 1 && zug.Count > 0 && teil.Art != 1) { teil.Zuege.Add(zug.ToArray()); zug.Clear(); }
                    for (int n = 0; n < wieoft && gVon < gBis; n++) {
                        uint x = (uint)Nr(b, ref gVon), y = (uint)Nr(b, ref gVon); px += (int)(x >> 1) ^ -(int)(x & 1); py += (int)(y >> 1) ^ -(int)(y & 1); zug.Add(new PointF(px * mass, py * mass));
                    }
                }
                if (zug.Count > 0) teil.Zuege.Add(zug.ToArray());
                liste.Add(teil);
            }
            aus[name] = liste;
        }
        static string Wert(byte[] b, int i, int ende) {
            while (i < ende) {
                int k = (int)Nr(b, ref i);
                switch (k) {
                    case 10: { int l = Laenge(b, ref i, ende); return Encoding.UTF8.GetString(b, i, l); }
                    case 21: return BitConverter.ToSingle(b, i).ToString(CultureInfo.InvariantCulture);
                    case 25: return BitConverter.ToDouble(b, i).ToString(CultureInfo.InvariantCulture);
                    case 32: case 40: case 56: return Nr(b, ref i).ToString();
                    case 48: { ulong w = Nr(b, ref i); return ((long)(w >> 1) ^ -(long)(w & 1)).ToString(); }
                    default: Weiter(b, ref i, k & 7, ende); break;
                }
            }
            return "";
        }
    }
}
