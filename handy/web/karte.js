// Karte in der Handy-App. Zeichnet dieselben Rohkacheln nach denselben Regeln wie Kartenmaler.cs am PC, Änderungen immer in beiden.
// Die Kacheln kommen beim Abgleich per Kabel. Was fehlt, meldet beiFehl, dann holt app.js es über Netz.java.
'use strict';
const Karte = (() => {
  const GROESSE = 256, FEIN = 2;
  const REGELN = KARTENSTIL.split('\n').map(z => z.trim()).filter(z => z && z[0] !== '#').map(z => { const t = z.split('|'); return { ebene: t[0], klassen: t[1] ? new Set(t[1].split(',')) : null, linie: t[2] === 'linie', farbe: t[3], breite: Number(t[4]) || 0, von: +t[5], bis: +t[6], strich: t[7] ? t[7].split(',').map(Number) : null }; });
  const AB = { country: 2, state: 6, city: 5, town: 9, village: 11, island: 11, suburb: 12, quarter: 13, hamlet: 13, neighbourhood: 15, isolated_dwelling: 15, strasse: 15, wasser: 9 };
  const RANG = { country: 0, state: 1, city: 2, town: 3, village: 4, island: 4, suburb: 5, wasser: 6, quarter: 7, hamlet: 8, neighbourhood: 9, isolated_dwelling: 9, strasse: 10 };
  const SCHRIFT = { country: 17, state: 14, city: 18, town: 15.5, village: 13.5, island: 13.5, suburb: 13, strasse: 12 };
  const text = new TextDecoder();

  // --- Rohkachel lesen (Protocol Buffers, Mapbox Vector Tile 2) ---
  function lies(b, tun, i, ende) {
    const nr = () => { let w = 0, m = 1, c; do { c = b[i++]; w += (c & 127) * m; m *= 128; } while (c > 127 && i <= ende); return w; };
    while (i < ende) {
      const k = nr(), typ = k & 7;
      if (typ === 0) tun(k, nr(), 0);
      else if (typ === 2) { const l = nr(); if (i + l > ende) throw new Error('Kachel'); tun(k, i, i + l); i += l; }
      else if (typ === 5) { tun(k, i, i + 4); i += 4; } else if (typ === 1) { tun(k, i, i + 8); i += 8; } else throw new Error('Kachel');
    }
  }
  function zahlen(b, i, ende) { const aus = []; while (i < ende) { let w = 0, m = 1, c; do { c = b[i++]; w += (c & 127) * m; m *= 128; } while (c > 127); aus.push(w); } return aus; }
  function zerlege(b) {
    const aus = {}, sicht = new DataView(b.buffer, b.byteOffset);
    lies(b, (k, von, bis) => {
      if (k !== 26) return;
      let name = '', weite = 4096; const roh = [], schluessel = [], werte = [];
      lies(b, (k, von, bis) => {
        if (k === 10) name = text.decode(b.subarray(von, bis)); else if (k === 18) roh.push([von, bis]); else if (k === 26) schluessel.push(text.decode(b.subarray(von, bis))); else if (k === 40) weite = von;
        else if (k === 34) { let w = ''; lies(b, (k, von, bis) => { w = k === 10 ? text.decode(b.subarray(von, bis)) : k === 21 ? String(sicht.getFloat32(von, true)) : k === 25 ? String(sicht.getFloat64(von, true)) : k === 48 ? String(von % 2 ? -(von + 1) / 2 : von / 2) : String(von); }, von, bis); werte.push(w); }
      }, von, bis);
      if (name === 'poi' || name === 'housenumber') return;
      const beschriftet = ['place', 'water_name', 'transportation_name'].includes(name), klasse = name === 'boundary' ? 'admin_level' : 'class', mass = 4096 / weite, teile = [];
      for (const [v, e] of roh) {
        const t = { art: 0, klasse: null, werte: {}, zuege: [] }; let form = null, weg = false;
        lies(b, (k, von, bis) => {
          if (k === 24) t.art = von; else if (k === 34) form = [von, bis];
          else if (k === 18) { const z = zahlen(b, von, bis); for (let j = 0; j + 1 < z.length; j += 2) { const s = schluessel[z[j]], w = werte[z[j + 1]]; if (s === klasse) t.klasse = w; if (name === 'boundary' && s === 'maritime' && w === '1') weg = true; if (beschriftet) t.werte[s] = w; } }
        }, v, e);
        if (weg || !form) continue;
        const z = zahlen(b, form[0], form[1]); let i = 0, x = 0, y = 0, zug = [];
        while (i < z.length) {
          const befehl = z[i++], was = befehl & 7, oft = befehl >> 3; if (was === 7) continue;
          if (was === 1 && zug.length && t.art !== 1) { t.zuege.push(zug); zug = []; }
          for (let n = 0; n < oft && i < z.length; n++) { const a = z[i++], c = z[i++]; x += (a >>> 1) ^ -(a & 1); y += (c >>> 1) ^ -(c & 1); zug.push(x * mass, y * mass); }
        }
        if (zug.length) t.zuege.push(zug); teile.push(t);
      }
      aus[name] = teile;
    }, 0, b.length);
    return aus;
  }

  // --- Kacheln ---
  const merken = (m, k, w, grenze) => { m.delete(k); m.set(k, w); while (m.size > grenze) m.delete(m.keys().next().value); return w; };
  const roh = new Map(), bilder = new Map(), leer = new Map();   // leer: nicht da (null) oder nichts drauf ({})
  let beiFehl = null;
  function rohKachel(name) {
    if (roh.has(name)) return merken(roh, name, roh.get(name), 40);
    if (leer.has(name)) return leer.get(name);
    let w = null;
    try { const t = speicher.kachel(name); if (t) { const s = atob(t), b = new Uint8Array(s.length); for (let i = 0; i < s.length; i++) b[i] = s.charCodeAt(i); w = zerlege(b); } } catch (e) { w = null; }
    return w ? merken(roh, name, w, 40) : merken(leer, name, null, 3000);
  }
  // Fehlt eine Stufe, wird die nächstgröbere vergrößert.
  function quelle(z, x, y) {
    const best = Math.min(z, 14); let fehlt = false;
    for (let q = best; q >= 0; q--) { const s = z - q, n = `${q}-${Math.floor(x / 2 ** s)}-${Math.floor(y / 2 ** s)}`, e = rohKachel(n); if (e) return { ebenen: e, q, fehlt }; if (q === best && beiFehl) { fehlt = true; beiFehl(n); } }
    return null;
  }
  // Nachgeladen: Alles neu zeichnen, was auf dieser Kachel liegt.
  function geliefert(name, etwas) {
    leer.delete(name); if (!etwas) leer.set(name, {}); const [q, x, y] = name.split('-').map(Number);
    for (const k of [...bilder.keys()]) { const [z, a, b] = k.split('-').map(Number), t = 2 ** (z - q); if (z >= q && Math.floor(a / t) === x && Math.floor(b / t) === y) bilder.delete(k); }
  }
  function kachel(z, x, y) {
    const k = `${z}-${x}-${y}`; if (bilder.has(k)) { const b = bilder.get(k); if (!b.fehlt || !beiFehl || Date.now() - b.fehlt < 30000) return merken(bilder, k, b, 60); }
    const da = quelle(z, x, y); if (!da) return null;
    const teile = 2 ** (z - da.q), rand = GROESSE * FEIN, mass = rand * teile / 4096, dx = -(x % teile) * rand, dy = -(y % teile) * rand, c = document.createElement('canvas'), g = c.getContext('2d'); c.width = c.height = rand;
    g.lineJoin = 'round';
    for (const r of REGELN) {
      if (z < r.von || z > r.bis) continue;
      if (r.ebene === 'grund') { g.fillStyle = r.farbe; g.fillRect(0, 0, rand, rand); continue; }
      let etwas = false; g.beginPath();
      for (const t of da.ebenen[r.ebene] || []) {
        if (t.art !== (r.linie ? 2 : 3) && !(r.linie && t.art === 3 && r.ebene === 'building')) continue;
        if (r.klassen && !r.klassen.has(t.klasse)) continue;
        for (const zug of t.zuege) {
          if (zug.length < (t.art === 3 ? 6 : 4)) continue;
          let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
          for (let i = 0; i < zug.length; i += 2) { const a = zug[i] * mass + dx, b = zug[i + 1] * mass + dy; if (a < x0) x0 = a; if (a > x1) x1 = a; if (b < y0) y0 = b; if (b > y1) y1 = b; }
          if (x1 < -40 || y1 < -40 || x0 > rand + 40 || y0 > rand + 40) continue;
          g.moveTo(zug[0] * mass + dx, zug[1] * mass + dy); for (let i = 2; i < zug.length; i += 2) g.lineTo(zug[i] * mass + dx, zug[i + 1] * mass + dy);
          if (t.art === 3) g.closePath(); etwas = true;
        }
      }
      if (!etwas) continue;
      if (!r.linie) { g.fillStyle = r.farbe; g.fill('nonzero'); }
      else { const b = Math.max(.6, r.breite * 1.5 ** (z - 14)) * FEIN; g.strokeStyle = r.farbe; g.lineWidth = b; g.lineCap = r.strich ? 'butt' : 'round'; g.setLineDash(r.strich ? r.strich.map(s => s * b) : []); g.stroke(); }
    }
    return merken(bilder, k, { bild: c, namen: namen(da.ebenen, da.q, Math.floor(x / teile), Math.floor(y / teile), z), fehlt: da.fehlt ? Date.now() : 0 }, 60);
  }
  function namen(ebenen, qz, qx, qy, z) {
    const aus = [], welt = 2 ** qz * 4096;
    for (const ebene of ['place', 'water_name', 'transportation_name']) for (const t of ebenen[ebene] || []) {
      const art = ebene === 'place' ? t.klasse : ebene === 'water_name' ? 'wasser' : 'strasse', name = t.werte['name:' + sprache] || t.werte.name;
      if (!name || !(z >= AB[art]) || (art === 'country' && z > 7) || (art === 'state' && z > 8)) continue;
      const n = { text: name, art, rang: t.werte.rank ? Number(t.werte.rank) : 50, winkel: 0, laenge: 0 };
      if (art === 'strasse') {
        let best = 0, w = null;
        for (const g of t.zuege) for (let i = 2; i < g.length; i += 2) { const l = (g[i] - g[i - 2]) ** 2 + (g[i + 1] - g[i - 1]) ** 2; if (l > best) { best = l; w = [g[i - 2], g[i - 1], g[i], g[i + 1]]; } }
        if (!w) continue;
        n.x = (w[0] + w[2]) / 2; n.y = (w[1] + w[3]) / 2; n.laenge = Math.sqrt(best) / welt; n.winkel = Math.atan2(w[3] - w[1], w[2] - w[0]); if (n.winkel > Math.PI / 2) n.winkel -= Math.PI; if (n.winkel <= -Math.PI / 2) n.winkel += Math.PI;
      } else { const g = t.zuege[0]; if (!g) continue; const m = Math.floor(g.length / 4) * 2; n.x = g[m]; n.y = g[m + 1]; }
      if (n.x < 0 || n.y < 0 || n.x >= 4096 || n.y >= 4096) continue;
      n.x = (qx * 4096 + n.x) / welt; n.y = (qy * 4096 + n.y) / welt; aus.push(n);
    }
    return aus;
  }

  // Gepackter Weg vom PC (Encoded Polyline, 5 Stellen), siehe Weg in Kartenmaler.cs. Liefert "lat,lon lat,lon".
  function weg(text) {
    const aus = [], w = [0, 0]; let i = 0;
    while (i < text.length) { for (const k of [0, 1]) { let v = 0, s = 0, c; do { c = text.charCodeAt(i++) - 63; v |= (c & 31) << s; s += 5; } while (c >= 32 && i < text.length); w[k] += v & 1 ? ~(v >> 1) : v >> 1; } aus.push(`${w[0] / 1e5},${w[1] / 1e5}`); }
    return aus.join(' ');
  }
  // --- Ansicht ---
  const punkt = (lat, lon) => { const s = Math.sin(lat * Math.PI / 180); return [(lon + 180) / 360, .5 - Math.log((1 + s) / (1 - s)) / (4 * Math.PI)]; };
  function meter(a, b) { const r = Math.PI / 180, s = Math.sin((b.lat - a.lat) * r / 2) ** 2 + Math.cos(a.lat * r) * Math.cos(b.lat * r) * Math.sin((b.lon - a.lon) * r / 2) ** 2; return 12742000 * Math.asin(Math.sqrt(s)); }
  // Zeichnet einen Ausschnitt: v = {x, y, z} mit der Mitte als 0 bis 1. Liefert falsch, wenn es hier gar keine Karte gibt.
  function male(leinwand, breite, hoehe, v, mehr) {
    const p = Math.min(3, window.devicePixelRatio || 1), g = leinwand.getContext('2d'); leinwand.width = Math.round(breite * p); leinwand.height = Math.round(hoehe * p); leinwand.style.width = breite + 'px'; leinwand.style.height = hoehe + 'px';
    g.scale(p, p); g.imageSmoothingQuality = 'high'; g.fillStyle = REGELN[0].farbe; g.fillRect(0, 0, breite, hoehe);
    const z = Math.max(0, Math.min(18, Math.round(v.z))), n = 2 ** z, seite = GROESSE * 2 ** (v.z - z), welt = n * seite, ax = v.x * welt - breite / 2, ay = v.y * welt - hoehe / 2, orte = []; let da = false;
    for (let ty = Math.floor(ay / seite); ty * seite < ay + hoehe; ty++) { if (ty < 0 || ty >= n) continue; for (let tx = Math.floor(ax / seite); tx * seite < ax + breite; tx++) {
      const k = kachel(z, ((tx % n) + n) % n, ty); if (!k) continue; da = true;
      g.drawImage(k.bild, tx * seite - ax, ty * seite - ay, seite + .6, seite + .6); orte.push(...k.namen);
    } }
    const lage = (x, y) => [x * welt - ax, y * welt - ay];
    for (const f of mehr.flaechen || []) {
      g.beginPath();
      if (f.flaeche) f.flaeche.split(' ').forEach((t, i) => { const [lo, la] = t.split(',').map(Number), q = lage(...punkt(la, lo)); i ? g.lineTo(...q) : g.moveTo(...q); });
      else { const m = lage(...punkt(f.lat, f.lon)), r = m[1] - lage(...punkt(f.lat + f.radius / 111320, f.lon))[1]; g.arc(m[0], m[1], r, 0, 7); }
      g.closePath(); g.globalAlpha = .28; g.fillStyle = f.farbe; g.fill(); g.globalAlpha = 1; g.strokeStyle = f.farbe; g.lineWidth = 1.5; g.stroke();
    }
    if (mehr.route) {
      g.beginPath(); mehr.route.split(' ').forEach((t, i) => { const [la, lo] = t.split(',').map(Number), q = lage(...punkt(la, lo)); i ? g.lineTo(...q) : g.moveTo(...q); });
      g.lineJoin = 'round'; for (const [f, b] of [[mehr.rand, 6], [mehr.akzent, 3.5]]) { g.strokeStyle = f; g.lineWidth = b; g.stroke(); }
    }
    if (mehr.namen) beschrifte(g, orte, mehr.belegt || [], lage, welt, breite, hoehe);
    return da;
  }
  function beschrifte(g, orte, belegt, lage, welt, breite, hoehe) {
    const gesetzt = {}; let anzahl = 0; g.textAlign = 'center'; g.textBaseline = 'middle'; g.lineJoin = 'round';
    orte.sort((a, b) => RANG[a.art] - RANG[b.art] || a.rang - b.rang);
    for (const n of orte) {
      const [x, y] = lage(n.x, n.y); if (x < -40 || y < -20 || x > breite + 40 || y > hoehe + 20 || anzahl >= 60) continue;
      const gr = SCHRIFT[n.art] || 12; g.font = `600 ${gr}px Roboto, sans-serif`; const b = g.measureText(n.text).width, h = gr * 1.3;
      if (n.art === 'strasse' && n.laenge * welt < b * .8) continue;
      const w = Math.abs(n.winkel), bw = b * Math.cos(w) + h * Math.sin(w), bh = b * Math.sin(w) + h * Math.cos(w), r = [x - bw / 2 - 4, y - bh / 2 - 2, x + bw / 2 + 4, y + bh / 2 + 2];
      if (belegt.some(o => r[0] < o[2] && r[2] > o[0] && r[1] < o[3] && r[3] > o[1]) || (gesetzt[n.text] || []).some(o => Math.abs(o[0] - x) + Math.abs(o[1] - y) < 320)) continue;
      belegt.push(r); (gesetzt[n.text] = gesetzt[n.text] || []).push([x, y]); anzahl++;
      g.save(); g.translate(x, y); g.rotate(n.winkel); g.lineWidth = 3; g.strokeStyle = n.art === 'wasser' ? '#B9D0D0' : '#F3EAD0'; g.strokeText(n.text, 0, 0); g.fillStyle = n.art === 'wasser' ? '#24474D' : '#3B2A18'; g.fillText(n.text, 0, 0); g.restore();
    }
  }
  return { punkt, meter, male, weg, geliefert, set beiFehl(f) { beiFehl = f; }, vergiss: () => { roh.clear(); bilder.clear(); leer.clear(); }, GROESSE };
})();
