// Oberfläche der Handy-App. Texte laufen wie am PC über L, der deutsche Text ist der Schlüssel.
'use strict';
const $ = id => document.getElementById(id);
const speicher = window.Handy || { laden: () => window.TESTDATEN, speichern: t => { const d = JSON.parse(t); d.version++; window.TESTDATEN = JSON.stringify(d); return true; }, leiste: () => {}, darf: () => '', erlauben: () => {}, holen: () => {}, version: () => '', kachel: n => (window.TESTKACHELN || {})[n] || '', kartenStand: () => window.TESTKACHELN ? 'test' : '', kompass: () => {}, foto: n => (window.TESTFOTOS || {})[n] || '', fotoHolen: () => {}, fotoAbholen: () => '', ortSuchen: () => {}, netz: () => {}, standort: () => {} };
let daten, sprache = 'de', seite = 'Leiste', tag = Logik.heute(), monat, auswahl, suche = '', questSuche = '', chronikSuche = '', zugeklappt = {}, heute = Logik.heute(), hinweisUhr;

function L(text, ...werte) {
  const u = TEXTE[sprache] || {}; let t = u[text] || (sprache !== 'de' && TEXTE.en[text]) || text;
  return t.replace(/\{(\d)\}/g, (_, i) => werte[i]);
}
const FESTE = ['Besondere Orte', 'Besondere Personen', 'Orte', 'Personen', 'Allgemein', 'Dinge', 'Wo', 'Wer'];
const anzeige = n => FESTE.includes(n) ? L(n) : n;
const kennung = t => FESTE.find(n => L(n).toLowerCase() === t.toLowerCase()) || t;
const kultur = () => ({ de: 'de-DE', en: 'en-GB', zh: 'zh-CN' })[sprache] || sprache;
const datum = (t, wahl) => new Date(t + 'T12:00:00').toLocaleDateString(kultur(), wahl);
const KURZ = { weekday: 'short', day: 'numeric', month: 'short' }, LANG = { weekday: 'long', day: 'numeric', month: 'long' };

function el(art, eigen = {}, ...kinder) {
  const e = document.createElement(art);
  for (const [k, w] of Object.entries(eigen)) {
    if (w === null || w === undefined || w === false) continue;
    if (k.startsWith('on')) e.addEventListener(k.slice(2), w); else if (k === 'klasse') e.className = w; else if (k === 'text') e.textContent = w; else if (k === 'value') e.value = w; else e.setAttribute(k, w === true ? '' : w);
  }
  e.append(...kinder.flat().filter(x => x !== null && x !== undefined && x !== false));
  return e;
}
const neueId = () => [...crypto.getRandomValues(new Uint8Array(3))].map(b => b.toString(16).padStart(2, '0')).join('');

// --- Daten ---
function laden() {
  const d = JSON.parse(speicher.laden());
  for (const k of ['quests', 'glossar', 'kategorien', 'gegessen', 'zeiten']) d[k] = [].concat(d[k] || []).filter(Boolean);
  return d;
}
// Immer auf dem neuesten Stand ändern: Währenddessen kann der PC etwas geschickt haben.
function aendern(tun) {
  for (let i = 0; i < 3; i++) {
    const d = laden(), wache = Logik.zeitWache(d.quests, d.zeiten); tun(d); Logik.schliesseZeiten(d.quests, d.zeiten, wache);
    if (speicher.speichern(JSON.stringify(d))) { daten = laden(); return true; }
  }
  zeigeHinweis(L('Nicht gespeichert. Bitte nochmal versuchen.')); return false;
}
// Wer auf »Heute« stand, rückt nach Mitternacht mit.
// Fertiges Foto aus der Kamera oder Galerie. Hat Android die App dazwischen beendet, ist die offene Seite weg, dann kommt es direkt zum Eintrag.
let fotoZiel = null;
window.fotoAngekommen = () => {
  const t = speicher.fotoAbholen(); if (!t) return;
  const [id, name] = t.split(' ');
  if (!name) zeigeHinweis(L('Diese Datei lässt sich nicht als Bild öffnen.'));
  else if (id.startsWith('samm:')) { aendern(d => { d.bildaktionen = [].concat(d.bildaktionen || [], { a: 'dazu', n: name, id: '' }); }); if (fotoZiel) fotoZiel.zeige(); }
  else if (fotoZiel && fotoZiel.id === id) fotoZiel.setze(name);
  else if (id.startsWith('bild:')) { setzeBild(id.slice(5), name); zeichnen(); }
  else if (daten.glossar.some(g => g.id === id)) { aendern(d => { d.glossar.find(g => g.id === id).foto = name; }); zeichnen(); zeigeHinweis(L('Gespeichert')); }
};
window.fotoGehtNicht = () => zeigeHinweis(L('Dafür fehlt auf diesem Handy eine App.'));
const fertigGezeichnet = () => { const z = (daten.aussehen || {}).zeichnet || {}; return Object.keys(z).filter(id => z[id].stand === 'fertig'); };
window.neuerStand = () => { const vorher = daten && fertigGezeichnet(); const h = Logik.heute(); if (tag === heute) tag = h; heute = h; daten = laden(); gestalten(); if (kartenAlt !== speicher.kartenStand()) { kartenAlt = speicher.kartenStand(); Karte.vergiss(); } if (!tippt()) zeichnen(); for (const s in ortSuchen) if (ortSuchen[s].stand === 'offline') delete ortSuchen[s]; sucheOffene(); fotoAngekommen(); if (fotoZiel) fotoZiel.zeige(); for (const id of fertigGezeichnet()) { const e = daten.quests.concat(daten.glossar).find(x => x.id === id); if (e && vorher && !vorher.includes(id)) zeigeHinweis(L('Neue Bildvorschläge für »{0}« sind fertig. Du findest sie unter »Bild ändern«.', e.titel)); } };
let kartenAlt = '';
const tippt = () => { const e = document.activeElement; return e && $('seite').contains(e) && e.matches('input') && e.value; };

// --- Aussehen, kommt vom PC ---
const rgb = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
const hex = f => '#' + f.map(x => Math.round(x).toString(16).padStart(2, '0')).join('');
const mische = (a, b, n) => hex(rgb(a).map((x, i) => x * (1 - n) + rgb(b)[i] * n));
const helligkeit = h => rgb(h).map(x => x / 255).map(c => c <= .04045 ? c / 12.92 : ((c + .055) / 1.055) ** 2.4).reduce((s, x, i) => s + x * [.2126, .7152, .0722][i], 0);
function gestalten() {
  const a = daten.aussehen || {}, eigene = (navigator.language || 'en').slice(0, 2);
  sprache = a.sprache && SPRACHEN.includes(a.sprache) ? a.sprache : SPRACHEN.includes(eigene) ? eigene : 'en';
  document.documentElement.lang = sprache; Logik.setzeUnd(UND[sprache]);
  const h = [].concat(a.hinten || '#1B2026'), oben = h[0], unten = h[1] || h[0], s = a.schrift || '#F1EBDD', mitte = mische(oben, unten, .5), dunkel = helligkeit(mitte) < .18;
  const w = { hinten: oben, verlauf: unten, schrift: s, akzent: a.akzent || '#E3B341', leise: mische(s, mitte, .25), feld: mische(mitte, s, .08), rand: mische(mitte, s, .28),
    fertig: dunkel ? '#8FBF7A' : '#3A6E27', bonus: dunkel ? '#8EC5E8' : '#1B557D', fehler: dunkel ? '#F0907F' : '#A32A18', zier: a.zier ? '"Noto Serif", Georgia, serif' : 'Roboto, sans-serif' };
  for (const k in w) document.documentElement.style.setProperty('--' + k, w[k]);
  document.body.classList.toggle('hell', !dunkel);
  speicher.leiste(unten, !dunkel);
}
const symbole = {};
// Am Handy gewählt: Symbol, Name eines Fotos oder '' für zurückgesetzt. Beim Abgleich übernimmt es der PC.
const gewaehlt = id => (daten.bildwahl || {})[id];
const eigenesBild = id => { const w = gewaehlt(id); return w !== undefined ? w : ((daten.aussehen || {}).bilder || {})[id] || ''; };
// Wie Get-GlossarBild am PC
function glossarBild(g) {
  const k = (daten.aussehen || {}).karte || {}, eigen = eigenesBild(g.id); if (eigen) return eigen;
  if (Logik.ortskennung(g.titel) === 'zuhause') return 'zuhause';
  const kat = (k.gruppen || {})[g.kategorie]; if (kat && kat !== 'reise') return kat;
  if (Logik.schluessel(Logik.frage(g.kategorie, daten.kategorien), daten.kategorien) === 'wer') return 'freunde';
  return Logik.findeSymbol(g.titel, [SYMBOLE_SPRACHE[sprache] || {}, SYMBOLE]) || 'reise';
}
function bildName(q) {
  if (gewaehlt(q.id)) return gewaehlt(q.id);
  const a = daten.aussehen || {}, eigen = eigenesBild(q.id) || (q.wie ? eigenesBild(q.wie) : '');   // wie: Feiertag vom letzten Jahr
  if (eigen && (SYMBOLE[eigen] || (a.logos || {})[eigen])) return eigen;
  if (q.symbol && SYMBOLE[q.symbol]) return q.symbol;
  const k = sprache + q.titel;
  if (!(k in symbole)) symbole[k] = Logik.findeSymbol(q.titel, [SYMBOLE_SPRACHE[sprache] || {}, SYMBOLE]);
  return symbole[k] || (q.bonus ? 'bonus' : Logik.istTermin(q) ? 'termin' : 'aufgabe');
}
// Geladene Bilder bleiben erhalten und wandern beim Neuzeichnen mit, sonst lädt jedes jedes Mal neu und fehlt kurz oder ganz.
const vorrat = new Map(); let runde = 0;
// platz: eigenes Bild für eine feste Stelle, das kein anderes Neuzeichnen wegnimmt
function ladeBild(src, ersatz, klasse, platz) {
  const fach = platz ? platz + '|' + src : src; if (!vorrat.has(fach)) vorrat.set(fach, []);
  let e = vorrat.get(fach).find(x => platz || x.runde !== runde);
  if (!e) {
    e = new Image(); e.alt = ''; e.decoding = 'sync'; let versuch = 0;
    e.addEventListener('error', () => { if (versuch < 3) setTimeout(() => { e.src = src; }, 300 * 3 ** versuch++); else if (versuch++ === 3) e.src = ersatz; });
    e.src = src; vorrat.get(fach).push(e);
  }
  e.runde = runde; e.className = klasse || ''; return e;
}
const fotoSpeicher = new Map();
function bildQuelle(n) {
  if (!/^[a-f0-9]{32}$/.test(n)) return ((daten.aussehen || {}).logos || {})[n] || `symbole/${n}.jpg`;
  if (!fotoSpeicher.get(n)) fotoSpeicher.set(n, speicher.foto(n));
  return fotoSpeicher.get(n) ? 'data:image/jpeg;base64,' + fotoSpeicher.get(n) : 'symbole/aufgabe.jpg';
}
// Gesetzliche Feiertage tragen einen goldenen Stern in der Ecke.
const bild = (q, klasse) => { const b = ladeBild(bildQuelle(bildName(q)), 'symbole/aufgabe.jpg', klasse); return q.feiertag ? el('span', { klasse: 'mitstern' }, b) : b; };

// --- Bausteine ---
function wiederholText(q) {
  if (Logik.istZeitraum(q)) return L('bis {0}', datum(q.bis, KURZ));
  const n = Number(q.abstand) || 0, w = q.wiederholung;
  if (w === 'nachErledigung') return n === 1 ? L('am Tag nach dem Abhaken wieder') : n === 7 ? L('1 Woche nach dem Abhaken wieder') : n % 7 === 0 ? L('{0} Wochen nach dem Abhaken wieder', n / 7) : L('{0} Tage nach dem Abhaken wieder', n);
  if (n > 1) { const t = { taeglich: L('alle {0} Tage', n), woechentlich: L('alle {0} Wochen', n), monatlich: L('alle {0} Monate', n), jaehrlich: L('alle {0} Jahre', n) }[w]; if (t) return t; }
  return { taeglich: L('täglich'), werktags: L('werktags'), woechentlich: L('wöchentlich'), monatlich: L('monatlich'), jaehrlich: L('jährlich') }[w] || L('einmalig');
}
const ersteZeile = n => { const z = (n || '').trim().split(/\r?\n/)[0]; return z.length > 80 ? z.slice(0, 78).trimEnd() + ' …' : z !== (n || '').trim() ? z + ' …' : z; };
const angaben = q => [q.ort, q.wer, ...Object.values(q.angaben || {})].filter(Boolean);
function dauer(zeit) {
  const j = new Date(), [s, m] = zeit.split(':').map(Number), min = Math.ceil((new Date(j.getFullYear(), j.getMonth(), j.getDate(), s, m) - j) / 60000);
  return min < 60 ? L('in {0} Min.', min) : L('in {0} Std. {1} Min.', Math.floor(min / 60), min % 60);
}
function questZeile(q, am, fertig, naechster, startbar) {
  const pausiert = daten.zeiten.find(z => z.quest === q.id && z.stand === 'pause'), kurz = t => datum(t, KURZ), offen = !fertig && !q.wiederholung && q.datum && q.datum < heute && !Logik.istTermin(q);
  const unter = [naechster && dauer(q.zeit), fertig && q.wiederholung === 'nachErledigung' && q.datum > heute && L('wieder am ') + kurz(q.datum), offen && L('seit ') + kurz(q.datum), pausiert && L('pausiert bei {0}', zeitText(Logik.zeitSumme(pausiert, 0))), ...angaben(q), ersteZeile(q.notiz)].filter(Boolean).join(' · ');
  const verfolgt = !fertig && zielId() === q.id, start = !fertig && startbar && am === heute && (laufZeit() || {}).quest !== q.id;
  const raute = el('button', { klasse: 'raute', role: 'checkbox', 'aria-checked': String(fertig), 'aria-label': q.titel, onclick: () => { if (aendern(d => { const x = d.quests.find(y => y.id === q.id); if (x) Logik.setzeFertig(x, !fertig, am || heute, heute); })) zeichnen(); } }, el('i'));
  return el('div', { klasse: 'quest' + (fertig ? ' fertig' : '') }, raute,
    el('button', { klasse: 'eintrag', onclick: () => questBlatt(q) }, el('span', {}, q.zeit && el('em', { text: q.zeit }), verfolgt && zeichen('ziel'), el('b', { text: q.titel }), unter && el('small', { text: unter }))),
    start && symbolKnopf('start', L('Zeit messen: {0}', q.titel), () => { if (zeitTun(q.id, 'start')) zeichnen(); }));
}
function gruppen(eintraege, tag, naechste) {
  return Logik.BEREICHE.flatMap(b => {
    const teil = eintraege.filter(e => e.bereich === b);
    return teil.length ? [el('h2', { klasse: b === 'Bonusquests' ? 'bonus' : null, text: { Termine: L('Termine'), Aufgaben: L('Aufgaben'), Bonusquests: L('Bonusquests') }[b] }), ...teil.map(e => questZeile(e.quest, tag, e.fertig, e.quest.id === naechste, b !== 'Termine'))] : [];
  });
}
function zeigeHinweis(text, knopf, tun) {
  clearTimeout(hinweisUhr); const h = $('hinweis');
  h.replaceChildren(el('span', { text }), ...(knopf ? [el('button', { text: knopf, onclick: () => { h.hidden = true; tun(); } })] : [])); h.hidden = false;
  hinweisUhr = setTimeout(() => { h.hidden = true; }, knopf ? 7000 : 3500);
}

// --- Zeitmessung, wie Zeiten.ps1 am PC ---
function zeitText(sek) {
  if (sek < 60) return L('{0} Sek.', sek);
  const m = Math.floor(sek / 60 + .5), h = Math.floor(m / 60); return m < 60 ? L('{0} Min.', m) : m % 60 ? L('{0} Std. {1} Min.', h, m % 60) : L('{0} Std.', h);
}
const uhrText = sek => { const h = Math.floor(sek / 3600), z = n => String(n).padStart(2, '0'); return (h ? h + ':' : '') + z(Math.floor(sek % 3600 / 60)) + ':' + z(sek % 60); };
const zeitTun = (id, was) => aendern(d => { const q = d.quests.find(x => x.id === id); if (!q) return; if (was === 'ende') Logik.beendeZeit(d.zeiten, q, heute, neueId); else Logik.setzeZeit(d.zeiten, q, was, neueId); });
function zeitEnde(id) {
  const vor = Logik.offeneZeit(daten.zeiten, id); if (!zeitTun(id, 'ende')) return false;
  const z = vor && daten.zeiten.find(x => x.id === vor.id); if (z) zeigeHinweis(L('»{0}« erledigt in {1}', z.titel, zeitText(Logik.zeitSumme(z, 0)))); return true;
}
function zeitWeg(id) {
  const vor = Logik.offeneZeit(daten.zeiten, id); if (!vor || !zeitTun(id, 'abbruch')) return false;
  zeigeHinweis(L('Zeitmessung abgebrochen.'), L('Rückgängig'), () => { aendern(d => { if (vor.stand === 'laeuft') for (const x of d.zeiten) if (x.stand === 'laeuft') { vor.stand = 'pause'; vor.teile = Logik.zeitTeile({ ...vor, stand: 'laeuft' }, Logik.jetztSek()); vor.seit = 0; } if (!Logik.offeneZeit(d.zeiten, id)) d.zeiten.push({ ...vor, geaendert: Logik.jetztSek() }); }); zeichnen(); }); return true;
}
// Die laufende Messung, sonst die zuletzt angehaltene
const laufZeit = () => daten.zeiten.filter(z => z.stand !== 'fertig').sort((a, b) => (b.stand === 'laeuft') - (a.stand === 'laeuft') || b.geaendert - a.geaendert)[0];
function laufFeld() {
  const z = laufZeit(); if (!z) return null;
  const q = daten.quests.find(x => x.id === z.quest), an = z.stand === 'laeuft', knopf = (t, k, tun) => el('button', { klasse: k, text: t, onclick: () => { if (tun()) zeichnen(); } });
  return el('div', { klasse: 'lauf' }, el('button', { klasse: 'laufkopf', onclick: () => oeffne(z.quest) }, el('span', {}, el('b', { text: q ? q.titel : z.titel }), el('small', { text: an ? L('Läuft seit {0}', new Date(z.seit * 1000).toTimeString().slice(0, 5)) : L('Pausiert') })), el('em', { id: 'laufzeit', klasse: an ? null : 'leise', text: uhrText(Logik.zeitSumme(z, Logik.jetztSek())) })),
    el('div', { klasse: 'laufknoepfe' }, knopf(an ? L('Pausieren') : L('Weitermachen'), 'an', () => zeitTun(z.quest, an ? 'pause' : 'start')), knopf(L('Beenden'), 'gut', () => zeitEnde(z.quest)), knopf(L('Abbrechen'), null, () => zeitWeg(z.quest))));
}
setInterval(() => { const f = $('laufzeit'), z = f && laufZeit(); if (z) f.textContent = uhrText(Logik.zeitSumme(z, Logik.jetztSek())); }, 1000);
// Übersicht in der Chronik: Anteil je Aufgabe und eine Säule je Tag
let zeitRaum = '30';
function zeitUebersicht() {
  const tage = { heute: 1, 7: 7, 30: 30 }[zeitRaum], st = Logik.zeitStatistik(daten.zeiten, daten.quests, tage ? Logik.plus(heute, 1 - tage) : '0000-01-01', heute);
  const raum = el('div', { klasse: 'wahl' }, [['heute', L('Heute')], ['7', L('7 Tage')], ['30', L('30 Tage')], ['alles', L('Alles')]].map(([w, t]) => el('button', { klasse: 'knopf', 'aria-pressed': String(w === zeitRaum), text: t, onclick: () => { zeitRaum = w; zeichnen(); } })));
  if (!st.liste.length) return [raum, el('p', { klasse: 'leise', text: daten.zeiten.length ? L('In diesem Zeitraum hast du nichts gemessen.') : L('Starte in der Leiste eine Aufgabe mit dem Dreieck. Hier siehst du dann, wie lange du für was brauchst.') })];
  const hoch = Math.max(...Object.values(st.tage)), max = st.liste[0].sek || 1;
  const saeulen = tage > 1 && el('div', { klasse: 'saeulen' + (tage > 7 ? ' viele' : ''), 'aria-hidden': 'true' }, Array.from({ length: tage }, (_, i) => { const n = tage - 1 - i, t = Logik.plus(heute, -n), s = st.tage[t] || 0, m = Math.floor(s / 60 + .5);
    return el('div', {}, s > 0 && tage <= 7 && el('small', { text: Math.floor(m / 60) + ':' + String(m % 60).padStart(2, '0') }), el('i', { klasse: s ? null : 'null', style: `height:${s ? Math.max(3, 74 * s / hoch) : 1}px` }), el('span', { text: tage <= 7 ? datum(t, { weekday: 'short' }) : n % 7 === 0 ? Number(t.slice(8)) + '.' : '' })); }));
  return [raum, el('p', { klasse: 'zeitsumme', text: L('Gemessen: {0}', zeitText(st.summe)) }), saeulen, ...st.liste.map(e => el('div', { klasse: 'zeitzeile' }, el('div', {}, el('b', { text: e.titel }), el('em', { text: `${zeitText(e.sek)} · ${Math.round(100 * e.anteil)} %` })), el('div', { klasse: 'zeitbalken' }, el('i', { style: `width:${100 * e.sek / max}%` })), el('small', { text: e.male ? L('{0}-mal beendet, im Schnitt {1}', e.male, zeitText(e.schnitt)) : L('Noch nicht beendet') })))].filter(Boolean);
}

// --- Zeichen ---
const PFADE = { hier: 'M12 5a7 7 0 1 0 .01 0M12 2v5M12 17v5M2 12h5M17 12h5', zurueck: 'M15 5l-7 7 7 7', vor: 'M9 5l7 7-7 7', heute: 'M4 11l8-7 8 7M6 10v10h12V10', kalender: 'M4 6h16v14H4zM4 10h16M8 3v4M16 3v4M8 14h.01M12 14h.01M16 14h.01M8 17h.01M12 17h.01', buch: 'M6 4h12v16H7a2 2 0 0 1 0-4h11M5 18V6a2 2 0 0 1 2-2M9 8h6', zu: 'M6 6l12 12M18 6L6 18', plus: 'M12 5v14M5 12h14', minus: 'M5 12h14', auge: 'M2 12c4-7 16-7 20 0-4 7-16 7-20 0zM12 9.500a2.500 2.500 0 1 0 0 5 2.500 2.500 0 0 0 0-5', augezu: 'M2 12c4-7 16-7 20 0-4 7-16 7-20 0zM4 20L20 4', alles: 'M14 4h6v6M20 4l-7 7M10 20H4v-6M4 20l7-7',
  start: 'M8 5l11 7-11 7z', mehr: 'M12 5h.01M12 12h.01M12 19h.01', auf: 'M6 9l6 6 6-6', haken: 'M5 12.500l5 5 9-11', ziel: 'M12 13V4l5 2.5L12 9M7 12l-3 8h16l-3-8', info: 'M12 3a9 9 0 1 0 .01 0M12 11v5M12 8h.01', warnung: 'M12 4l9 16H3zM12 10v4M12 17h.01',
  '☀': 'M12 8a4 4 0 1 0 .01 0M12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M19 5l-2 2M7 17l-2 2', '☽': 'M19 15A8 8 0 1 1 9 5a7 7 0 0 0 10 10z', '⛅': 'M8 4v2M3 8l2 1M14 5l-1 2M6 11a3 3 0 0 1 5-3M7 19h10a4 4 0 0 0 0-8 5 5 0 0 0-9-.500A4 4 0 0 0 7 19z', '☁': 'M7 18h10a4 4 0 0 0 0-8 5 5 0 0 0-10 0 4 4 0 0 0 0 8z',
  '⚡': 'M13 2L5 14h6l-1 8 9-13h-6z', '❄': 'M12 2v20M3.500 7l17 10M20.500 7l-17 10M9 3l3 3 3-3M9 21l3-3 3 3', '☔': 'M12 7v13a2 2 0 0 1-4 0M3 14a9 8 0 0 1 18 0zM7 2v2M12 1v2M17 2v2' };
function zeichen(name) {
  const NS = 'http://www.w3.org/2000/svg', s = document.createElementNS(NS, 'svg'), p = document.createElementNS(NS, 'path');
  s.setAttribute('viewBox', '0 0 24 24'); s.setAttribute('class', 'zeichen'); s.setAttribute('aria-hidden', 'true'); p.setAttribute('d', PFADE[name] || PFADE.info); s.append(p); return s;
}
const symbolKnopf = (name, text, tun) => el('button', { klasse: 'symbol', 'aria-label': text, onclick: tun }, zeichen(name));

// --- Seiten ---
// Das Wetter holt und rechnet das Handy selbst (wetter.js). Vom PC kommt es nur, wenn das ausgeschaltet ist oder kein Netz da ist.
const wetterRoh = {};   // Ort -> { wetter, warnung, zeit, gefragt }
function wetterDaten() {
  const vomPc = (daten.aussehen || {}).wetter, h = heimPunkt(), an = (daten.aussehen || {}).wetterAn !== false; if (!an) return null; if (!h || !netzAn()) return vomPc;
  const k = `${h.lat.toFixed(2)},${h.lon.toFixed(2)}`, w = wetterRoh[k] = wetterRoh[k] || { gefragt: 0, zeit: 0 }, jetzt = Date.now();
  if (jetzt - w.zeit > 900000 && jetzt - w.gefragt > 60000) { w.gefragt = jetzt; speicher.netz('wetter', k, true); if (h.land === 'de') speicher.netz('warnung', k, true); }
  if (!w.wetter || (vomPc && new Date(vomPc.zeit) > w.zeit)) return vomPc;
  const d = new Date(w.zeit), zeit = new Date(d - d.getTimezoneOffset() * 60000).toISOString().slice(0, 19);
  try { return Wetter.rechne(w.wetter, w.warnung, new Date(), zeit); } catch (e) { return vomPc; }
}
function wetterFeld() {
  const w = wetterDaten(); if (!w || tag < heute) return [];
  const frisch = tag === heute && (Date.now() - new Date(w.zeit)) / 3600000 < 6 && w.jetzt, x = frisch ? w.jetzt : [].concat(w.tage || []).find(t => t.tag === tag);
  if (!x) return [];
  const stand = new Date(w.zeit), wann = stand.toLocaleString(kultur(), { ...(Logik.plus(heute, 0) === w.zeit.slice(0, 10) ? {} : { day: 'numeric', month: 'short' }), hour: '2-digit', minute: '2-digit' });
  return [el('div', { klasse: 'wetter' }, zeichen(x.bild), el('b', { text: x.grad }), el('span', {}, x.text, el('small', { text: x.werte + (Date.now() - stand > 3600000 ? L(' · Stand {0}', wann) : '') }))),
    ...(frisch ? [w.anziehen && el('p', { klasse: 'klein', text: w.anziehen }), ...[].concat(w.hinweise || []).map(h => el('p', { klasse: 'klein warn' + h.stufe }, zeichen(h.stufe >= 2 ? 'warnung' : 'info'), el('span', { text: h.text })))] : [])];
}
// Das Ziel der Route: am PC gewählt oder hier am Handy. Was zuletzt am PC geändert wurde, gilt nach dem Abgleich.
const pcZiel = () => (daten.aussehen || {}).verfolgt || '';
const zielId = () => daten.ziel && daten.ziel.pc === pcZiel() ? daten.ziel.id : pcZiel();
const setzeZiel = id => { wegArten.clear(); return aendern(d => { d.ziel = { id, pc: pcZiel() }; }); };
const kartenDaten = () => (daten.aussehen && daten.aussehen.karte) || {};
// "startwahl" ist ein am Handy gewählter Startort, bis der PC ihn übernommen hat (Merge-Startwahl).
const heimPunkt = () => daten.startwahl || kartenDaten().heim || null;
const netzAn = () => daten.netz !== false && !!speicher.netz;
// --- Eigener Standort. Nur eingeschaltet, solange eine Karte zu sehen ist. Er wird nirgends gespeichert und geht nie an den PC. ---
let ich = null, folge = false, kartenNeu = null, gedrueckt = false, ichUhr = 0;
addEventListener('pointerdown', () => { gedrueckt = true; }, true); for (const n of ['pointerup', 'pointercancel']) addEventListener(n, () => { gedrueckt = false; }, true);
const standortAn = () => !!daten.standort && speicher.darf().includes('standort');
const ichDa = () => standortAn() && ich && Date.now() - ich.zeit < 180000 ? ich : null;
const start = () => ichDa() || heimPunkt();
function setzeStandort(an) { if (!aendern(d => { d.standort = an; })) return; if (!an) { ich = null; folge = false; } else if (!speicher.darf().includes('standort')) speicher.erlauben('standort'); zeichnen(); }
window.standortDa = (lat, lon, genau) => {
  if (!standortAn()) return; const erster = !ich, weg = ich ? Karte.meter(ich, { lat, lon }) : 0; ich = { lat, lon, genau, zeit: Date.now() };
  if (erster || weg > 4 || Date.now() - ichUhr > 15000) { ichUhr = Date.now(); frischeKarte(); }
};
window.standortAus = () => zeigeHinweis(L('Der Standort ist an deinem Handy ausgeschaltet.'));
// Nur die Karte neu zeichnen, damit nichts anderes auf der Seite springt.
let frischUhr = 0;
function frischeKarte() {
  clearTimeout(frischUhr); frischUhr = setTimeout(() => {
    if (gedrueckt) return frischeKarte();
    if (seite === 'Karte' && kartenNeu) kartenNeu(); else if (seite === 'Leiste' && $('kartefeld')) $('kartefeld').replaceChildren(...karteFeld().filter(Boolean));
  }, 120);
}
// --- Was aus dem Internet kommt (Netz.java) ---
const kachelLauf = new Map(), kachelPause = new Map();
function holeKachel(n) { if (!netzAn() || kachelLauf.has(n) || kachelLauf.size >= 24 || Date.now() < (kachelPause.get(n) || 0)) return; kachelLauf.set(n, 1); speicher.netz('kachel', n, true); }
Karte.beiFehl = n => holeKachel(n);
window.netzDa = (art, k, stand, text, zeit) => {
  if (art === 'kachel') { kachelLauf.delete(k); if (stand === 200) Karte.geliefert(k, !!text); else kachelPause.set(k, Date.now() + 30000); if (stand === 200) frischeKarte(); return; }
  if (art === 'weg') { wegDa(k, stand, text); frischeKarte(); return; }
  const w = wetterRoh[k]; if (!w || stand !== 200) return;
  try { w[art] = JSON.parse(text); } catch (e) { return; }
  if (art === 'wetter') w.zeit = zeit; if (seite === 'Leiste' && $('blatt').hidden && !gedrueckt && !tippt()) zeichnen();
};
// --- Wege: den Verlauf rechnet der Routendienst von OpenStreetMap, wie Get-Route in Karte.ps1. ---
const wege = new Map(), wegLauf = new Map(), wegArten = new Map();   // Art|Ziel -> Weg; Schlüssel -> Art|Ziel; Ziel -> zu Fuß oder Auto
const fuenf = p => `${p.lon.toFixed(5)},${p.lat.toFixed(5)}`;
// Von selbst: kurze Strecken zu Fuß, lange mit dem Auto. Unterwegs bleibt es dabei, auch wenn der Rest kurz wird.
function wegArt(von, nach) { if (daten.fortbewegung) return daten.fortbewegung; const z = fuenf(nach); if (!wegArten.has(z)) wegArten.set(z, Karte.meter(von, nach) < 2500 ? 'foot' : 'car'); return wegArten.get(z); }
const wegText = (meter, minuten, art) => `${strecke(meter)}, ${minuten >= 60 ? L('{0} Std. {1} Min.', Math.floor(minuten / 60), minuten % 60) : L('{0} Min.', minuten)} ${art === 'foot' ? L('zu Fuß') : art === 'bike' ? L('mit dem Rad') : L('mit dem Auto')}`;
function holeWeg(von, nach, art) {
  const z = `${art}|${fuenf(nach)}`, k = `${art}|${fuenf(von)};${fuenf(nach)}`, w = wege.get(z) || {}; if (!netzAn() || w.laeuft || Date.now() < (w.pause || 0)) return;
  wege.set(z, { ...w, laeuft: true, von: { lat: von.lat, lon: von.lon } }); wegLauf.set(k, z); speicher.netz('weg', k, von !== ich);   // Wege ab dem eigenen Standort bleiben nirgends liegen
}
function wegDa(k, stand, text) {
  const z = wegLauf.get(k), w = wege.get(z); if (!w) return; wegLauf.delete(k); w.laeuft = false; w.pause = Date.now() + 10000;
  try {
    const r = stand === 200 && JSON.parse(text).routes[0]; if (!r) { w.stand = stand ? 'fehlt' : 'offline'; w.pause = Date.now() + (stand ? 300000 : 30000); return; }
    const p = r.geometry.coordinates, n = Math.max(1, Math.ceil(p.length / 3000)); w.punkte = p.filter((_, i) => i % n === 0 || i === p.length - 1).map(x => ({ lat: x[1], lon: x[0] }));
    w.rest = [0]; for (let i = w.punkte.length - 1; i > 0; i--) w.rest.unshift(w.rest[0] + Karte.meter(w.punkte[i - 1], w.punkte[i])); w.meter = r.distance; w.minuten = r.duration / 60; w.stand = 'da'; w.weg = naechster(w, w.von).weit;
  } catch (e) { w.stand = 'fehlt'; w.pause = Date.now() + 300000; }
}
// Wo auf dem Weg ist dieser Punkt? weit = Abstand in Metern, i = Stück, danach geht es bei punkte[i + 1] weiter
function naechster(w, von) {
  const mx = 111320 * Math.cos(von.lat * Math.PI / 180), my = 111320; let best = { weit: Infinity, i: 0, lat: von.lat, lon: von.lon };
  for (let i = 0; i < Math.max(1, w.punkte.length - 1); i++) {
    const a = w.punkte[i], b = w.punkte[i + 1] || a, ax = (a.lon - von.lon) * mx, ay = (a.lat - von.lat) * my, dx = (b.lon - a.lon) * mx, dy = (b.lat - a.lat) * my, l = dx * dx + dy * dy, t = l ? Math.max(0, Math.min(1, -(ax * dx + ay * dy) / l)) : 0, d = Math.hypot(ax + t * dx, ay + t * dy);
    if (d < best.weit - .01) best = { weit: d, i, lat: a.lat + (b.lat - a.lat) * t, lon: a.lon + (b.lon - a.lon) * t };
  }
  return best;
}
// Der Weg zu einem Eintrag: linie zum Zeichnen, text mit Strecke und Dauer. Eine gerade Linie gibt es nie, sie wäre kein Weg.
function wegZu(e, holen) {
  const von = start(); if (!e || !e.ort || !von) return {}; const m = Karte.meter(von, e.ort), beiMir = von === ich, pc = e.ort.weg, luft = L('{0} Luftlinie', strecke(m));
  if (m < (beiMir ? 25 : 40)) return { text: beiMir ? L('Du bist da') : L('direkt am Startort'), da: true }; if (m > 1500000) return { text: luft };
  const art = wegArt(von, e.ort), z = `${art}|${fuenf(e.ort)}`; let w = wege.get(z);
  if (!beiMir && !daten.fortbewegung && !daten.startwahl && pc && pc.linie) return { linie: Karte.weg(pc.linie), text: pc.text };
  let n = w && w.punkte && naechster(w, von); if (n && n.weit > 3000) n = null;
  // Neu fragen: noch kein Weg, oder man ist deutlich davon abgekommen.
  if (holen && (!n || (n.weit > w.weg + Math.max(art === 'foot' ? 50 : 80, von.genau || 0) && Karte.meter(w.von, von) > 40))) { holeWeg(von, e.ort, art); w = wege.get(z); }
  if (n) {
    const f = w.punkte[n.i + 1], rest = (f ? w.rest[n.i + 1] + Karte.meter(n, f) : 0), meter = w.rest[0] ? w.meter * rest / w.rest[0] : 0;
    return { linie: [von, n, ...w.punkte.slice(n.i + 1)].map(p => `${p.lat},${p.lon}`).join(' '), text: wegText(meter + n.weit, Math.max(1, Math.ceil(w.minuten * (w.rest[0] ? rest / w.rest[0] : 1) - .001)), art) };
  }
  const zusatz = !holen ? '' : w && w.laeuft ? L('Weg wird gesucht …') : w && w.stand === 'fehlt' ? L('kein Weg gefunden') : w && w.stand === 'offline' ? L('Weg gerade nicht erreichbar') : '';
  return { text: [luft, zusatz].filter(Boolean).join(', ') };
}
const farbe = n => getComputedStyle(document.documentElement).getPropertyValue('--' + n).trim();
// Blickrichtung aus dem Kompass: Die Minimap dreht sich mit, oben ist, wohin das Handy zeigt.
let blick = null, drehe = null, ungenau = false;
window.kompassGenau = ja => { if (ungenau === !ja) return; ungenau = !ja; const h = $('kompasshinweis'); if (h) h.hidden = !ungenau; };
window.richtung = grad => { blick = grad; if (drehe) drehe(); };
const KR = 110;   // Radius der Minimap
function karteFeld() {
  const k = kartenDaten(), mitte = start(), selbst = mitte && (speicher.kartenStand() || netzAn()); drehe = null; if (tag !== heute) return [];
  // Ohne Karte vom PC bleibt das Bild mit seiner Zeile darunter.
  const q = k.quest && k.quest === zielId() && daten.quests.find(x => x.id === k.quest && !x.erledigtAm && !x.beendet), ziel = kartenZiele(true).find(e => e.verfolgt) || (q && { id: q.id, art: 'quest', titel: q.titel, eintrag: q }), weg = wegZu(ziel, true), auf = () => zeigeKarte(ziel ? ziel.id : '');
  const text = ziel ? weg.text ? `${ziel.titel}: ${weg.text}` : ziel.id === k.quest ? k.info : ziel.titel : '';   // ohne Ziel nichts, die eigene Adresse wird nie gezeigt
  const info = text && el(ziel ? 'button' : 'p', { klasse: 'karteninfo', text, onclick: ziel ? () => ziel.art === 'quest' ? questBlatt(ziel.eintrag) : glossarBlatt(ziel.eintrag) : null });
  const n = el('i', { text: 'N' }), scheibe = el('div', { klasse: 'scheibe' }), feld = el('button', { klasse: 'minimap', 'aria-label': L('Große Karte öffnen'), onclick: auf }, scheibe, n);
  let nord = 0, ziele = [];
  if (selbst) {
    const m = Karte.punkt(mitte.lat, mitte.lon), z = Math.min(16, k.zoom || 14), welt = 256 * 2 ** z, c = el('canvas'), sicht = kartenZiele(true).filter(e => e.ort);
    const linie = weg.linie || (ziel && ziel.ort && !weg.da ? `${ziel.ort.lat},${ziel.ort.lon}` : ''); Karte.male(c, 2 * KR, 2 * KR, { x: m[0], y: m[1], z }, { flaechen: sicht.filter(e => e.ort.flaeche || e.ort.radius).map(e => ({ ...e.ort, farbe: farbe(e.bonus ? 'bonus' : 'akzent') })), route: weg.linie, akzent: farbe('akzent'), rand: farbe('hinten') });
    scheibe.append(c);
    // Ohne Kompass liegt wie am PC der Anfang der Route oben.
    if (linie) { const p = linie.split(' ').map(t => t.split(',').map(Number)), b = p.find(x => Karte.meter(mitte, { lat: x[0], lon: x[1] }) > 150) || p[p.length - 1], w = Karte.punkt(b[0], b[1]); nord = -Math.atan2(w[0] - m[0], m[1] - w[1]) * 180 / Math.PI; }
    ziele = sicht.map(e => { const s = el('b', { klasse: 'zeiger' + (e.bonus ? ' bonus' : '') + (e.verfolgt ? ' ziel' : '') }); feld.append(s); return [s, (e.x - m[0]) * welt, (e.y - m[1]) * welt, e.ort.flaeche || e.ort.radius]; });
    const NS = 'http://www.w3.org/2000/svg', pfeil = document.createElementNS(NS, 'svg'), w = document.createElementNS(NS, 'path'); pfeil.setAttribute('viewBox', '0 0 24 24'); pfeil.setAttribute('class', 'ich'); w.setAttribute('d', 'M12 2l8 19-8-4.500L4 21z'); pfeil.append(w); feld.append(pfeil);
  } else if (k.bild) { scheibe.append(el('img', { src: k.bild, alt: '' })); if (k.nord) nord = Math.atan2(k.nord[0] - .5, .5 - k.nord[1]) * 180 / Math.PI; }
  else return [];
  const fest = selbst ? 0 : nord;   // das Bild vom PC ist schon gedreht
  drehe = () => {
    const g = blick === null ? nord : -blick, r = g * Math.PI / 180;
    scheibe.style.transform = `rotate(${g - fest}deg)`; n.style.left = `${50 + 50 * Math.sin(r)}%`; n.style.top = `${50 - 50 * Math.cos(r)}%`;
    for (const [s, x, y, gebiet] of ziele) {
      let a = x * Math.cos(r) - y * Math.sin(r), b = x * Math.sin(r) + y * Math.cos(r); const l = Math.hypot(a, b), max = KR - 10; s.hidden = !!gebiet && l < KR;
      if (l > max) { a *= max / l; b *= max / l; } s.style.transform = `translate(${a}px,${b}px) rotate(45deg)`;
    }
  };
  drehe();
  return [feld, el('p', { klasse: 'quelle', text: '© OpenMapTiles © OpenStreetMap' }), el('p', { id: 'kompasshinweis', klasse: 'leise kompass', hidden: !ungenau, text: L('Der Kompass ist gerade ungenau. Beweg das Handy ein paar Mal in Form einer Acht.') }), info];
}
const kategoriepfad = n => { const da = []; for (; n && !da.includes(n); n = Logik.ober(n, daten.kategorien)) da.unshift(n); return da.map(anzeige).join(' '); };
// Wo liegt ein Eintrag? ort: gefunden, fehlt: gesucht und nichts gefunden, ohne: braucht keinen Punkt (online, zu Hause)
// "ortwahl" enthält, was das Handy selbst gefunden hat (Suchtext -> Ort). Der PC übernimmt es beim Abgleich, siehe Merge-Ortwahl.
const ortSchluessel = t => String(t || '').trim().toLowerCase();
function ortZu(e, art, glossar) {
  const k = kartenDaten(), orte = k.orte || {}, offen = k.offen || {}, wahl = daten.ortwahl || {}, text = art === 'quest' ? [e.ort || '', e.wer || ''].join('|') : e.ort || '', gleich = (o, t) => o && (o.text === undefined || o.text === t) ? o : null;
  const da = art !== 'quest' ? [] : (e.ort ? [e.ort] : (e.wer || '').split(/[,;&]/)).map(n => { const s = ortSchluessel(n); return s && (glossar ? glossar.get(s) : daten.glossar.find(x => ortSchluessel(x.titel) === s)); }).filter(g => g && g.ort);
  const fund = g => wahl[ortSchluessel(g.ort)] || gleich(orte[g.id], g.ort), ziel = da.find(fund) || da[0], such = ziel ? ziel.ort : e.ort || '';
  const ort = wahl[ortSchluessel(such)] || gleich(orte[e.id], text) || (ziel && fund(ziel)) || null, stand = gleich(offen[e.id], text) || (ziel && gleich(offen[ziel.id], ziel.ort));
  return { ort, wo: e.ort || (ziel && ziel.titel), such, stand: ort ? '' : ohneOrt(such) ? 'ohne' : (stand || {}).stand || '' };
}
// --- Ortssuche im Internet, nur für eingetragene Orte. Ablauf wie Get-Ort und Complete-Ortsuche in Karte.ps1 ---
const ohneOrt = t => /^\s*(online|telefon|phone|t[eé]l[eé]phone|en ligne|tel[eé]fono|онлайн|телефон|电话|在线|线上)\s*$/i.test(t) || Logik.ortskennung(t) === 'zuhause';
const ortSuchen = {};   // Suchtext -> { stand: 'sucht' | 'da' | 'fehlt' | 'offline', treffer }
let ortAnzeige = null;
const sucheAn = () => daten.ortssuche !== false && !!speicher.ortSuchen;
// Namen von Personen gehen nie hinaus, auch wenn jemand sie bei »Wo« einträgt.
const istPerson = t => { const wer = (Logik.felder(daten.glossar, daten.kategorien).find(f => f.schluessel === 'wer') || { kategorien: [] }).kategorien; return daten.glossar.some(g => wer.includes(g.kategorie) && Logik.ortskennung(g.titel) === Logik.ortskennung(t)); };
function sucheOrt(text, nochmal) {
  const s = ortSchluessel(text), alt = ortSuchen[s]; if (!s || !sucheAn() || ohneOrt(s) || istPerson(text) || (alt && (alt.stand === 'sucht' || !nochmal))) return;
  const m = s.match(/^(-?\d{1,2}[.,]\d+)\s*[,;\s]\s*(-?\d{1,3}[.,]\d+)$/);
  if (m) { const lat = Number(m[1].replace(',', '.')), lon = Number(m[2].replace(',', '.')); ortSuchen[s] = { stand: 'da', treffer: [] }; merkeOrt(s, { lat, lon, name: text.trim(), flaeche: '', radius: 0 }); return; }
  ortSuchen[s] = { stand: 'sucht', treffer: [] }; const h = start(); speicher.ortSuchen(text.trim(), sprache, !!h, h ? h.lat : 0, h ? h.lon : 0);
}
function merkeOrt(s, ort) { aendern(d => { d.ortwahl = { ...(d.ortwahl || {}), [s]: ort }; }); }
function ausTreffer(t) {
  const a = t.address || {}, stadt = a.city || a.town || a.village || a.municipality || a.county, strasse = a.road && [a.road, a.house_number].filter(Boolean).join(' '), eigen = t.name && t.name !== a.road ? t.name : '';
  const name = [...new Set((strasse || stadt !== eigen ? [eigen, strasse, stadt] : [eigen, a.state, a.country]).filter(Boolean))].join(', ') || String(t.display_name || '').split(',').slice(0, 3).join(',');
  const lat = Number(t.lat), lon = Number(t.lon), [s, n, w, o] = (t.boundingbox || [lat, lat, lon, lon]).map(Number), groesse = Karte.meter({ lat: s, lon: w }, { lat: n, lon: o }), g = t.geojson || {}; let flaeche = '';
  if (groesse > 250 && ['Polygon', 'MultiPolygon'].includes(g.type)) {
    const p = g.type === 'Polygon' ? g.coordinates[0] : g.coordinates.map(x => x[0]).sort((x, y) => y.length - x.length)[0], schritt = Math.max(1, Math.ceil(p.length / 300));
    flaeche = p.filter((_, i) => i % schritt === 0).map(x => x[0].toFixed(5) + ',' + x[1].toFixed(5)).join(' ');
  }
  return { lat, lon, name, land: a.country_code || '', flaeche, radius: groesse > 250 && t.category !== 'highway' && !flaeche ? Math.round(groesse / 2) : 0, art: t.category + '/' + t.type, eigen: t.name || '' };
}
window.ortErgebnis = (text, ok, liste) => {
  const s = ortSchluessel(text), h = start(), weit = o => h ? Karte.meter(h, o) : 0; let da = ok ? liste.map(ausTreffer).filter(o => isFinite(o.lat) && isFinite(o.lon)) : [];
  // Heißt ein Ort genau so (Stadt, Stadtteil), gilt er. Sonst der erste Treffer, bei mehreren der gleichen Art, zum Beispiel Filialen, der nächste.
  if (da.length > 1) {
    const genau = da.find(o => /^(boundary|place)\//.test(o.art) && ortSchluessel(o.eigen) === s), art = da[0].art, nah = da.filter(o => o.art === art && o !== genau).sort((a, b) => weit(a) - weit(b));
    da = [...(genau ? [genau] : []), ...nah.slice(0, 4), ...da.filter(o => o.art !== art && o !== genau), ...nah.slice(4)];
  }
  da = da.filter((o, i) => !da.slice(0, i).some(x => x.name === o.name && Karte.meter(x, o) < 100)).slice(0, 6).map(({ art, eigen, ...o }) => o);
  ortSuchen[s] = { stand: !ok ? 'offline' : da.length ? 'da' : 'fehlt', treffer: da }; if (da.length) merkeOrt(s, da[0]);
  if (ortAnzeige) ortAnzeige(); if ($('blatt').hidden && da.length && seite !== 'Optionen' && !tippt()) zeichnen();
};
// Was noch keinen Punkt hat, wird nachgeholt, zum Beispiel wenn unterwegs kein Netz war.
function sucheOffene() {
  if (!sucheAn()) return; const da = new Set();
  for (const q of daten.quests) if (!q.erledigtAm && !q.beendet) { const o = ortZu(q, 'quest'); if (!o.ort && !o.stand && o.such) da.add(o.such); }
  for (const g of daten.glossar) if (g.ort && g.quelle !== 'kontakt') { const o = ortZu(g, 'glossar'); if (!o.ort && !o.stand) da.add(g.ort); }
  for (const t of [...da].filter(t => !ortSuchen[ortSchluessel(t)]).slice(0, 12)) sucheOrt(t);
}
// Unter »Wo« und »Adresse«: Hat die Karte den Ort gefunden? Dann führt ein Tipp dorthin. zeige.suche() startet die Suche.
function ortZeile(e, art, wert) {
  const feld = el('div', { klasse: 'ortzeile' }), stand = () => { const x = { ...e, ...wert() }; return { x, ...ortZu(x, art) }; }, p = (t, k) => el('p', { klasse: k || 'leise', text: t }), knopf = (t, tun) => el('button', { type: 'button', klasse: 'nochmal', text: t, onclick: tun });
  const kontakt = o => art === 'glossar' && o.x.quelle === 'kontakt' && o.x.ort === e.ort, suche = nochmal => { const o = stand(); if (o.such && (nochmal || (!o.ort && !kontakt(o)))) sucheOrt(o.such, nochmal); zeige(); };
  const zeige = () => {
    const o = stand(), s = ortSchluessel(o.such), lauf = ortSuchen[s] || { stand: '', treffer: [] }, h = start(), name = o.ort && o.ort.name;
    if (!(o.x.ort || (o.ort && o.wo)) || o.stand === 'ohne') { feld.replaceChildren(); return; }
    if (lauf.stand === 'sucht') { feld.replaceChildren(p(L('Ort wird gesucht …'))); return; }
    if (o.ort) {
      const text = el('span', {}, el('b', { text: e.id ? L('Auf der Karte anzeigen') : L('Ort gefunden') }), name && el('small', { text: e.id ? L('Gefunden: {0}', name) : name })), andere = lauf.treffer.filter(t => t.lat !== o.ort.lat || t.lon !== o.ort.lon);
      feld.replaceChildren(e.id ? el('button', { type: 'button', klasse: 'gefunden', onclick: () => nachSichern(() => zeigeKarte(e.id, e.id)) }, zeichen('ziel'), text) : el('div', { klasse: 'gefunden' }, zeichen('ziel'), text),
        ...(andere.length ? [p(L('Andere Treffer')), ...andere.map(t => el('button', { type: 'button', klasse: 'treffer', onclick: () => { merkeOrt(s, t); zeige(); } }, el('span', { text: t.name }), h && el('small', { text: strecke(Karte.meter(h, t)) })))]
          : sucheAn() && !lauf.stand && !istPerson(o.such) ? [knopf(L('Falscher Ort? Andere Treffer suchen'), () => suche(true))] : [])); return;
    }
    const geht = sucheAn() && !istPerson(o.such);
    feld.replaceChildren(...(!geht ? [p(L('Noch nicht auf der Karte. Am Kabel sucht dein PC den Ort, das dauert ein paar Sekunden.'))]
      : lauf.stand === 'offline' ? [p(L('Die Ortssuche ist gerade nicht erreichbar. Sobald du wieder Netz hast, geht es von selbst weiter.')), knopf(L('Jetzt suchen'), () => suche(true))]
      : lauf.stand === 'fehlt' || o.stand === 'fehlt' ? [p(L('Nicht gefunden. Versuch es genauer, zum Beispiel mit Straße, Hausnummer und Stadt.'), 'fehler'), !lauf.stand && knopf(L('Jetzt suchen'), () => suche(true))]
      : [kontakt(o) && p(L('Adressen aus deinen Kontakten werden erst gesucht, wenn du es möchtest oder eine Quest sie nennt.')), knopf(L('Jetzt suchen'), () => suche(true))]).filter(Boolean));
  };
  feld.zeige = zeige; feld.suche = () => suche(); ortAnzeige = zeige; zeige(); return feld;
}
// Alles Eingetragene mit Ort. Am Handy Geändertes bekommt seinen Punkt erst beim nächsten Abgleich, außer der Ort steht im Glossar.
function kartenZiele(nurHeute) {
  const jetzt = new Set(Logik.tagesQuests(daten.quests, heute, heute).filter(e => !e.fertig).map(e => e.quest.id)), aus = [], verfolgt = zielId();
  const glossar = new Map(daten.glossar.map(g => [g.titel.trim().toLowerCase(), g])), dazu = (e, art, ort, mehr) => { const p = ort && Karte.punkt(ort.lat, ort.lon); aus.push({ id: e.id, art, titel: e.titel, eintrag: e, ort, x: p && p[0], y: p && p[1], ...mehr }); };
  for (const q of daten.quests) {
    if (nurHeute && q.id !== verfolgt && !jetzt.has(q.id)) continue;
    const { ort, wo } = ortZu(q, 'quest', glossar);
    if (!ort && !q.ort) continue;
    const fertig = !!q.erledigtAm || !!q.beendet; if (nurHeute && (fertig || !ort)) continue;
    dazu(q, 'quest', ort, { gruppe: q.bonus ? '*Bonusquests' : '*Quests', bonus: q.bonus, fertig, aktiv: !fertig && (jetzt.has(q.id) || q.id === verfolgt), verfolgt: q.id === verfolgt, bild: bildQuelle(bildName(q)), unter: [q.datum && datum(q.datum, KURZ) + (q.zeit ? ' ' + q.zeit : ''), wo || q.wer].filter(Boolean).join(' · '), suche: [q.titel, q.ort, q.wer, q.notiz].join(' ') });
  }
  for (const g of daten.glossar) if (g.ort && (!nurHeute || g.id === verfolgt)) { const o = ortZu(g, 'glossar').ort; dazu(g, 'glossar', o, { gruppe: g.kategorie, aktiv: true, verfolgt: g.id === verfolgt, rezension: sterneText(g) && (g.text || '').trim(), bild: bildQuelle(glossarBild(g)), unter: [sterneText(g), anzeige(g.kategorie), g.ort].filter(Boolean).join(' · '), suche: [g.titel, kategoriepfad(g.kategorie), g.ort, g.text].join(' ') }); }
  return aus;
}
// --- Eigene Bewertungen: "sterne" 1 bis 5 am Glossareintrag, wie in Rezension.ps1 am PC ---
const sterne = g => { const n = Number(g.sterne); return n >= 1 && n <= 5 ? Math.floor(n) : 0; };
const sterneText = g => sterne(g) ? '★'.repeat(sterne(g)) + '☆'.repeat(5 - sterne(g)) : '';
// --- Große Karte ---
const welt = { x: -1, y: 0, z: 13, wahl: [], suche: '', menue: false, auf: [] };
let kartenRueck = null;   // von wo aus die Karte aufging: »Zurück« führt wieder dorthin
function zeigeKarte(id, von) { folge = false; const rueck = von && { id: von, seite }; welt.suche = ''; welt.wahl = id ? [id] : []; const e = id && kartenZiele().find(x => x.id === id && x.ort); if (e) { welt.x = e.x; welt.y = e.y; welt.z = e.ort.flaeche || e.ort.radius ? 12 : Math.max(Math.round(welt.z), 15); } gehe('Karte'); kartenRueck = rueck || null; }
const strecke = m => m < 950 ? L('{0} m', Math.round(m / 10) * 10) : (m / 1000).toLocaleString(kultur(), { minimumFractionDigits: m < 20000 ? 1 : 0, maximumFractionDigits: m < 20000 ? 1 : 0 }) + L(' km');
function seiteKarte() {
  const k = kartenDaten(), heimOrt = heimPunkt(), alle = kartenZiele(), mitOrt = alle.filter(e => e.ort);
  if (!speicher.kartenStand() && !netzAn()) return [el('p', { klasse: 'leise', text: L('Für die Karte braucht die App Internet. Schalte es in den Optionen ein, oder lade am PC im Questbuch die Karte fürs Handy und schließ es an.') })];
  const flaeche = el('div', { klasse: 'welt' }), c = el('canvas'), zeichenFeld = el('div', { klasse: 'zeichenfeld' }), info = el('div', { klasse: 'weltinfo' }), liste = el('div', { klasse: 'weltliste', hidden: true });
  const heim = heimOrt && Karte.punkt(heimOrt.lat, heimOrt.lon), ichPunkt = () => { const i = ichDa(); return i && Karte.punkt(i.lat, i.lon); }, masse = () => [flaeche.clientWidth, flaeche.clientHeight];
  // Was ausgeblendet ist, merkt sich jedes Gerät für sich.
  const auswahl = () => ({ aus: [], weg: [], ...(daten.kartenwahl || {}) }), zeigt = e => { const w = auswahl(); return e.aktiv && !w.aus.includes(e.gruppe) && !w.weg.includes(e.id); };
  const schalte = (liste, wert) => { if (aendern(d => { const w = d.kartenwahl = { aus: [], weg: [], ...(d.kartenwahl || {}) }; w[liste] = wert === null ? [] : w[liste].includes(wert) ? w[liste].filter(x => x !== wert) : [...w[liste], wert]; })) { welt.wahl = []; neu(); zeigeFilter(); } };
  // Menü »Anzeigen«, wie Get-Kartenmenue in Weltkarte.ps1: jede Zeile mit Bild, Anzahl, »Nur« und Auge. Eine Oberkategorie schaltet alles darunter.
  const setzeAus = namen => { if (aendern(d => { d.kartenwahl = { aus: [], weg: [], ...(d.kartenwahl || {}) }; d.kartenwahl.aus = [...new Set(namen)]; })) { welt.wahl = []; neu(); zeigeFilter(); } };
  const alleGruppen = () => ['*Quests', '*Bonusquests', ...Logik.kategorien(daten.glossar, daten.kategorien)];
  const kartenMenue = () => {
    const w = auswahl(), zahl = {}, kl = daten.kategorien; for (const e of mitOrt) if (e.aktiv) zahl[e.gruppe] = (zahl[e.gruppe] || 0) + 1;
    return [{ name: '*Quests', tiefe: 0, ober: '', text: L('Quests'), bild: 'aufgabe' }, { name: '*Bonusquests', tiefe: 0, ober: '', text: L('Bonusquests'), bild: 'bonus' }, ...Logik.kategoriebaum(daten.glossar, kl, anzeige).map(b => ({ ...b, text: anzeige(b.name), bild: (k.gruppen || {})[b.name] || 'reise' }))].map(b => {
      const teil = b.name[0] === '*' ? [b.name] : Logik.teilbaum(b.name, kl), hat = teil.filter(n => zahl[n]), aus = hat.filter(n => w.aus.includes(n)).length;
      return { ...b, teil, hat, anzahl: hat.reduce((s, n) => s + zahl[n], 0), stand: !aus ? 'an' : aus === hat.length ? 'aus' : 'teil', kinder: hat.some(n => n !== b.name) };
    }).filter(b => b.hat.length);
  };
  const nur = m => { const w = auswahl(), da = [...new Set(kartenMenue().flatMap(x => x.hat))]; setzeAus(w.aus.length && da.every(n => m.teil.includes(n) !== w.aus.includes(n)) ? [] : alleGruppen().filter(n => !m.teil.includes(n))); };
  const filter = el('div', { klasse: 'weltfilter' }), zeigeFilter = () => {
    const w = auswahl(), menue = kartenMenue(), weg = alle.filter(e => w.weg.includes(e.id)).length, aus = menue.some(m => m.stand !== 'an'), an = menue.filter(m => !m.ober && m.stand !== 'aus').map(m => m.stand === 'an' || !m.kinder ? m.text : menue.filter(x => m.teil.includes(x.name) && x.hat.includes(x.name) && !w.aus.includes(x.name)).map(x => x.text).join(', '));
    const oben = (filter.querySelector('.weltmenue') || {}).scrollTop || 0, sichtbar = new Set(), auf = welt.auf;
    const zeilen = menue.filter(m => { const da = !m.ober || (sichtbar.has(m.ober) && auf.includes(m.ober)); if (da) sichtbar.add(m.name); return da; });
    const klappe = n => { welt.auf = auf.includes(n) ? auf.filter(x => x !== n) : [...auf, n]; zeigeFilter(); };
    filter.replaceChildren(el('button', { klasse: 'weltschalter', 'aria-expanded': String(!!welt.menue), onclick: () => { welt.menue = !welt.menue; zeigeFilter(); } }, zeichen(aus ? 'augezu' : 'auge'), el('b', { text: L('Anzeigen') }), el('small', { text: !aus ? L('alles') : an.join(', ') || L('nichts') }), zeichen('auf')),
      ...(!welt.menue ? [] : [el('div', { klasse: 'weltmenue' }, el('button', { klasse: 'weltalles', text: aus ? L('Alles zeigen') : L('Alles ausblenden'), onclick: () => setzeAus(aus ? [] : alleGruppen()) }), ...zeilen.map(m => el('div', { klasse: 'weltgruppe ' + m.stand, style: `padding-left:${Math.min(4, m.tiefe) * 18}px` },
        m.kinder ? el('button', { klasse: 'symbol klappe' + (auf.includes(m.name) ? '' : ' zu'), 'aria-expanded': String(auf.includes(m.name)), 'aria-label': auf.includes(m.name) ? L('{0} zuklappen', m.text) : L('{0} aufklappen', m.text), onclick: () => klappe(m.name) }, zeichen('auf')) : el('span', { klasse: 'klappe' }),
        ladeBild(bildQuelle(m.bild), 'symbole/reise.jpg', m.name[0] === '*' ? null : 'glossar', 'menue' + m.name), el('span', { klasse: 'name', text: m.text }), el('small', { text: m.anzahl }), el('button', { klasse: 'nur', text: L('Nur'), 'aria-label': L('Nur {0} zeigen', m.text), onclick: () => nur(m) }),
        symbolKnopf(m.stand === 'aus' ? 'augezu' : 'auge', m.stand === 'an' ? L('{0}, sichtbar', m.text) : m.stand === 'aus' ? L('{0}, ausgeblendet', m.text) : L('{0}, teilweise sichtbar', m.text), () => setzeAus(m.stand === 'an' ? [...w.aus, ...m.teil] : w.aus.filter(n => !m.teil.includes(n)))))),
        weg > 0 && el('button', { klasse: 'weltalles', text: L('Einzeln Ausgeblendete zeigen: {0}', weg), onclick: () => schalte('weg', null) }))]));
    const p = filter.querySelector('.weltmenue'); if (p) p.scrollTop = oben;
  };
  const passend = () => mitOrt.filter(e => welt.suche ? passt(welt.suche, e.suche) : zeigt(e) || welt.wahl.includes(e.id));
  const ausschnitt = p => { if (!p.length) return; const [b, h] = masse(), x = p.map(e => e.x), y = p.map(e => e.y), x0 = Math.min(...x), x1 = Math.max(...x), y0 = Math.min(...y), y1 = Math.max(...y); let z = 15; while (z > 3 && ((x1 - x0) * 256 * 2 ** z > b - 80 || (y1 - y0) * 256 * 2 ** z > h - 120)) z--; Object.assign(welt, { x: (x0 + x1) / 2, y: (y0 + y1) / 2, z }); };
  const gruppen = n => { const aus = []; for (const e of passend().sort((a, b) => welt.wahl.includes(b.id) - welt.wahl.includes(a.id) || !!b.verfolgt - !!a.verfolgt || (a.art === 'quest' ? 0 : 1) - (b.art === 'quest' ? 0 : 1) || a.titel.localeCompare(b.titel))) { const g = aus.find(g => Math.abs(g[0].x - e.x) * n < 34 && Math.abs(g[0].y - e.y) * n < 38); if (g) g.push(e); else aus.push([e]); } return aus; };
  const waehle = g => { const weit = Math.max(...g.map(e => Math.max(Math.abs(e.x - g[0].x), Math.abs(e.y - g[0].y)))) * 256 * 2 ** 18; if (g.length > 1 && weit > 40 && welt.z < 18) { const z = welt.z; welt.wahl = []; ausschnitt(g); welt.z = Math.min(18, Math.max(welt.z, z + 1)); } else welt.wahl = g.map(e => e.id); neu(); };
  let vorher = null;
  const male = schnell => {
    const [b, h] = masse(); if (!b || !h) return; const n = 256 * 2 ** welt.z, ax = welt.x * n - b / 2, ay = welt.y * n - h / 2, zeichen = [], belegt = [];
    for (const g of gruppen(n)) { const x = g[0].x * n - ax, y = g[0].y * n - ay, an = g.some(e => welt.wahl.includes(e.id)), s = an || g[0].verfolgt ? 54 : 44; if (x < -30 || y < -10 || x > b + 30 || y > h + 60) continue;
      zeichen.push(el('button', { klasse: 'ortszeichen ' + g[0].art + (g[0].bonus ? ' bonus' : '') + (an ? ' an' : '') + (g[0].fertig ? ' ab' : ''), 'aria-label': g[0].titel, style: `left:${x - s / 2}px;top:${y - s - 7}px;--s:${s}px`, onclick: () => waehle(g) }, ladeBild(g[0].bild, 'symbole/aufgabe.jpg'), g.length > 1 && el('i', { text: g.length }))); belegt.push([x - s / 2, y - s - 7, x + s / 2, y]); }
    if (heim) { const x = heim[0] * n - ax, y = heim[1] * n - ay; zeichen.unshift(el('span', { klasse: 'ichpunkt', style: `left:${x}px;top:${y}px` })); belegt.push([x - 14, y - 14, x + 14, y + 14]); }
    const hier = ichPunkt(); if (hier) { const x = hier[0] * n - ax, y = hier[1] * n - ay, r = Math.min(2000, ich.genau * n / (40075017 * Math.cos(ich.lat * Math.PI / 180))); zeichen.unshift(r > 14 && el('span', { klasse: 'ichkreis', style: `left:${x - r}px;top:${y - r}px;width:${2 * r}px;height:${2 * r}px` }), el('span', { klasse: 'ichpunkt hier', style: `left:${x}px;top:${y}px` })); belegt.push([x - 14, y - 14, x + 14, y + 14]); }
    const da = Karte.male(c, b, h, welt, { flaechen: passend().filter(e => e.ort.flaeche || e.ort.radius).map(e => ({ ...e.ort, farbe: farbe(e.bonus ? 'bonus' : 'akzent') })), route: wegZu(alle.find(e => e.verfolgt && !e.fertig), true).linie, akzent: farbe('akzent'), rand: farbe('hinten'), namen: !schnell, belegt });
    zeichenFeld.replaceChildren(...zeichen.filter(Boolean)); vorher = { ...welt }; c.style.transform = zeichenFeld.style.transform = '';
    flaeche.classList.toggle('leerekarte', !da);
  };
  const fuehre = e => {
    const von = start(); if (!e.verfolgt && !von) { setzeStandort(true); return; }
    if (!setzeZiel(e.verfolgt ? '' : e.id)) return; const mit = !e.verfolgt; welt.wahl = [e.id]; if (mit) { const p = Karte.punkt(von.lat, von.lon); folge = false; ausschnitt([{ x: p[0], y: p[1] }, e]); } gehe('Karte');
    if (mit && !standortAn()) zeigeHinweis(L('Die Route beginnt am Startort. Soll sie bei dir beginnen?'), L('Standort nutzen'), () => { folge = true; setzeStandort(true); });
  };
  // Zu Fuß, Rad oder Auto. Nochmal antippen lässt die App wieder selbst wählen.
  const wahlArt = e => el('div', { klasse: 'wahl wegarten' }, [['foot', L('Zu Fuß')], ['bike', L('Rad')], ['car', L('Auto')]].map(([a, text]) => el('button', { klasse: 'knopf', text, 'aria-pressed': String(wegArt(start(), e.ort) === a), onclick: () => { wegArten.clear(); if (aendern(d => { d.fortbewegung = d.fortbewegung === a ? '' : a; })) neu(); } })));
  const zuMir = () => { const p = ichPunkt(); if (p) Object.assign(welt, { x: p[0], y: p[1], z: Math.max(16, Math.round(welt.z)) }); };
  const neu = () => { runde++; if (folge) { const p = ichPunkt(); if (p) { welt.x = p[0]; welt.y = p[1]; } } male(); const da = alle.filter(e => welt.wahl.includes(e.id)); info.hidden = !da.length;
    info.replaceChildren(...da.map(e => el('div', { klasse: 'weltzeile' }, el('button', { klasse: 'eintrag buchzeile' + (e.bonus ? ' bonus' : ''), onclick: () => e.art === 'quest' ? questBlatt(e.eintrag) : glossarBlatt(e.eintrag) }, ladeBild(e.bild, 'symbole/aufgabe.jpg', e.art), el('span', {}, el('b', { text: e.titel }), el('small', { text: [e.unter, wegZu(e, da.length === 1).text].filter(Boolean).join(' · ') }), e.rezension && el('span', { klasse: 'rezension', text: e.rezension.length > 280 ? e.rezension.slice(0, 280).trimEnd() + ' …' : e.rezension }))), symbolKnopf(auswahl().weg.includes(e.id) ? 'auge' : 'augezu', auswahl().weg.includes(e.id) ? L('Einblenden') : L('Ausblenden'), () => schalte('weg', e.id)), e.ort && !e.fertig && el('button', { klasse: 'knopf' + (e.verfolgt ? '' : ' voll'), text: e.verfolgt ? L('Route beenden') : L('Route hierhin'), onclick: () => fuehre(e) }), e.verfolgt && !e.fertig && e.ort && start() && netzAn() && wahlArt(e)))); };
  const stufe = (um, px, py) => { const [b, h] = masse(), z = Math.max(3, Math.min(18, welt.z + um)), dx = px === undefined ? 0 : px - b / 2, dy = py === undefined ? 0 : py - h / 2, a = 256 * 2 ** welt.z, n = 256 * 2 ** z; welt.x += dx / a - dx / n; welt.y = Math.min(1, Math.max(0, welt.y + dy / a - dy / n)); welt.z = z; };
  const zeigeListe = () => { liste.hidden = !welt.suche && document.activeElement !== feld; if (liste.hidden) return; const da = alle.filter(e => welt.suche ? passt(welt.suche, e.suche) : zeigt(e)).sort((a, b) => !!b.verfolgt - !!a.verfolgt || !!a.fertig - !!b.fertig || a.titel.localeCompare(b.titel, kultur()));
    runde++; liste.replaceChildren(...(da.length ? da.slice(0, 60).map(e => el('button', { klasse: 'eintrag buchzeile' + (e.bonus ? ' bonus' : ''), onclick: () => { feld.blur(); feld.value = welt.suche = ''; folge = false; welt.wahl = [e.id]; if (e.ort) { welt.x = e.x; welt.y = e.y; welt.z = e.ort.flaeche || e.ort.radius ? 12 : Math.max(15, Math.round(welt.z)); } liste.hidden = true; neu(); } }, ladeBild(e.bild, 'symbole/aufgabe.jpg', e.art), el('span', {}, el('b', { text: e.titel }), el('small', { text: e.ort ? e.unter : L('Kommt mit dem nächsten Abgleich auf die Karte') })))) : [el('p', { klasse: 'leise', text: welt.suche ? L('Nichts gefunden zu »{0}«.', welt.suche) : L('Noch nichts mit Ort. Trag bei einer Quest einen Ort ein oder im Glossar eine Adresse, dann erscheint sie hier.') })])); };
  const feld = el('input', { type: 'search', placeholder: L('Auf der Karte finden'), 'aria-label': L('Auf der Karte finden'), value: welt.suche, oninput: e => { welt.suche = e.target.value.trim(); welt.wahl = []; zeigeListe(); neu(); }, onfocus: () => zeigeListe(), onblur: () => setTimeout(zeigeListe, 200) });
  // Ein Finger schiebt, zwei Finger zoomen. Beim Ziehen wird das Bild nur bewegt, gezeichnet wird höchstens einmal je Bildwechsel.
  const finger = new Map(); let zug = null, geplant = 0, tipp = 0;
  const bewege = () => { if (geplant) return; geplant = requestAnimationFrame(() => { geplant = 0; if (!vorher) return; const n = 256 * 2 ** welt.z, f = 2 ** (welt.z - vorher.z), dx = (vorher.x - welt.x) * n, dy = (vorher.y - welt.y) * n; if (Math.abs(dx) + Math.abs(dy) > 160 || f > 1.6 || f < .65) { runde++; male(true); } else c.style.transform = zeichenFeld.style.transform = `translate(${dx}px,${dy}px) scale(${f})`; }); };
  const lage = () => { const p = [...finger.values()], r = flaeche.getBoundingClientRect(), x = p.reduce((s, q) => s + q[0], 0) / p.length - r.left, y = p.reduce((s, q) => s + q[1], 0) / p.length - r.top; return { x, y, w: p.length > 1 ? Math.hypot(p[0][0] - p[1][0], p[0][1] - p[1][1]) : 0 }; };
  flaeche.addEventListener('pointerdown', e => { if (e.target.closest('.weltknoepfe,.kartenquelle')) return; feld.blur(); if (welt.menue) { welt.menue = false; zeigeFilter(); } finger.set(e.pointerId, [e.clientX, e.clientY]); const l = lage(); zug = { ...l, weit: zug ? zug.weit : 0 }; });
  flaeche.addEventListener('pointermove', e => { if (!finger.has(e.pointerId) || !zug) return; finger.set(e.pointerId, [e.clientX, e.clientY]); const l = lage(), n = 256 * 2 ** welt.z; zug.weit += Math.abs(l.x - zug.x) + Math.abs(l.y - zug.y);
    if (zug.weit < 6 && finger.size < 2) { zug.x = l.x; zug.y = l.y; return; } if (!flaeche.hasPointerCapture(e.pointerId)) flaeche.setPointerCapture(e.pointerId); folge = false;
    welt.x -= (l.x - zug.x) / n; welt.y = Math.min(1, Math.max(0, welt.y - (l.y - zug.y) / n)); if (l.w && zug.w) { stufe(Math.log2(l.w / zug.w), l.x, l.y); zug.weit += 10; } Object.assign(zug, l); bewege(); });
  const los = e => { if (!finger.delete(e.pointerId)) return; if (finger.size) { Object.assign(zug, lage()); return; } const kurz = zug && zug.weit < 6; zug = null; welt.x -= Math.floor(welt.x);
    if (kurz) { if (e.target.closest('.ortszeichen')) return; const j = Date.now(), r = flaeche.getBoundingClientRect(); if (j - tipp < 320) { stufe(1, e.clientX - r.left, e.clientY - r.top); tipp = 0; } else { tipp = j; welt.wahl = []; } } if (geplant) { cancelAnimationFrame(geplant); geplant = 0; } neu(); };
  flaeche.addEventListener('pointerup', los); flaeche.addEventListener('pointercancel', los);
  flaeche.addEventListener('wheel', e => { e.preventDefault(); const r = flaeche.getBoundingClientRect(); stufe(e.deltaY < 0 ? 1 : -1, e.clientX - r.left, e.clientY - r.top); neu(); }, { passive: false });
  flaeche.append(c, zeichenFeld, el('p', { klasse: 'kartenquelle', text: '© OpenMapTiles © OpenStreetMap' }), el('div', { klasse: 'weltknoepfe' }, symbolKnopf('plus', L('Näher ran'), () => { stufe(1); neu(); }), symbolKnopf('minus', L('Weiter weg'), () => { stufe(-1); neu(); }),
    symbolKnopf('hier', L('Mein Standort'), () => { folge = true; if (!standortAn()) setzeStandort(true); zuMir(); neu(); }),
    heim && symbolKnopf('heute', L('Zum Startort'), () => { folge = false; Object.assign(welt, { x: heim[0], y: heim[1], z: Math.max(14, Math.round(welt.z)) }); neu(); }), symbolKnopf('alles', L('Alles zeigen'), () => { folge = false; welt.wahl = []; ausschnitt(passend()); neu(); })));
  requestAnimationFrame(() => { if (welt.x < 0) { if (heim) Object.assign(welt, { x: heim[0], y: heim[1], z: 13 }); else if (mitOrt.length) ausschnitt(passend().length ? passend() : mitOrt); else Object.assign(welt, { x: .5, y: .35, z: 3 }); } neu(); new ResizeObserver(() => { const [b, h] = masse(); if (c.clientWidth !== b || c.clientHeight !== h) neu(); }).observe(flaeche); });
  kartenNeu = () => { if (finger.size) return; if (folge && ichPunkt() && welt.z < 14) zuMir(); neu(); };
  zeigeFilter();
  return [el('div', { klasse: 'weltsuche' }, feld, liste), filter, flaeche, info];
}
function neueZeile() {
  const feld = el('input', { placeholder: L('Neue Quest, z. B. Zahnarzt 14:30'), 'aria-label': L('Neue Quest'), enterkeyhint: 'done', onkeydown: e => { if (e.key === 'Enter') anlegen(); } });
  const anlegen = () => {
    const text = feld.value.trim(); if (!text) { questBlatt(null, tag < heute ? heute : tag); return; }
    const m = text.match(/(^|\s)([01]?\d|2[0-3]):([0-5]\d)(?=\s|$)/), titel = m ? text.replace(m[0], ' ').replace(/\s+/g, ' ').trim() : text;
    if (aendern(d => { d.quests.push({ id: neueId(), titel: titel || text, datum: tag < heute ? heute : tag, zeit: m && titel ? m[2].padStart(2, '0') + ':' + m[3] : '', ort: '', wer: '', notiz: '', wiederholung: '', bis: '', bonus: false, abstand: 0, erledigtAm: '', erledigtTage: [] }); })) { feld.value = ''; if (tag < heute) tag = heute; feld.blur(); zeichnen(); }
  };
  return el('div', { klasse: 'neuzeile' }, feld, symbolKnopf('plus', L('Neue Quest'), anlegen));
}
function seiteLeiste() {
  const jetzt = Logik.tagesQuests(daten.quests, tag, heute), zaehlt = jetzt.filter(e => e.bereich !== 'Bonusquests'), fertig = zaehlt.filter(e => e.fertig).length, bonus = jetzt.filter(e => e.bereich === 'Bonusquests' && e.fertig).length;
  const n = Logik.abstandTage(heute, tag), geh = t => { tag = t; zeichnen(); }, uhr = new Date().toTimeString().slice(0, 5), q = daten.quellen || {};
  const naechste = n === 0 && jetzt.find(e => e.bereich === 'Termine' && !e.fertig && e.quest.zeit > uhr);
  const bald = [];
  if (n === 0) for (let i = 1; i <= 14 && bald.length < 3; i++) { const t = Logik.plus(heute, i); for (const e of Logik.tagesQuests(daten.quests, t, heute)) if (!e.fertig && bald.length < 3 && Logik.imAusblick(e.quest, t)) bald.push([t, e.quest]); }
  return [el('section', { klasse: 'leiste' },
    el('div', { klasse: 'kopf' }, el('div', {}, el('h1', { text: n === 0 ? L('Heute') : n === 1 ? L('Morgen') : n === -1 ? L('Gestern') : datum(tag, { weekday: 'long' }) }), el('div', { klasse: 'leise', text: datum(tag, Math.abs(n) <= 1 ? LANG : { day: 'numeric', month: 'long', year: 'numeric' }) })),
      el('div', { klasse: 'symbole' }, symbolKnopf('zurueck', L('Tag zurück'), () => geh(Logik.plus(tag, -1))), n !== 0 && symbolKnopf('heute', L('Zurück zu heute'), () => geh(heute)), symbolKnopf('vor', L('Tag vor'), () => geh(Logik.plus(tag, 1))),
        symbolKnopf('kalender', L('Kalender'), () => { monat = tag.slice(0, 7); auswahl = tag; gehe('Kalender'); }), symbolKnopf('buch', L('Questbuch und Glossar'), () => gehe('Quests')))),
    el('div', { klasse: 'stand' }, el('div', { klasse: 'balken' }, el('i', { style: `width:${zaehlt.length ? 100 * fertig / zaehlt.length : 0}%` })), el('span', { klasse: 'leise', text: L('{0} von {1} erledigt', fertig, zaehlt.length) + (bonus ? L(' · +{0} Bonus', bonus) : '') })),
    !daten.abgeglichen && el('p', { klasse: 'karte', text: L('Schließ das Handy per Kabel an den PC an, dann kommen deine Quests herüber. Eintragen kannst du schon jetzt.') }),
    !q.kalenderAn && !q.kontakteAn && !q.gefragt && el('div', { klasse: 'karte' }, L('Soll die App Termine und Kontakte von diesem Handy übernehmen? Sie liest nur und ändert dort nichts.'),
      el('div', { klasse: 'wahl' }, el('button', { klasse: 'knopf', text: L('Nein danke'), onclick: () => { aendern(d => { (d.quellen = d.quellen || {}).gefragt = true; }); zeichnen(); } }), el('button', { klasse: 'knopf voll', text: L('Auswählen'), onclick: () => gehe('Optionen') }))),
    ...wetterFeld(), el('div', { id: 'kartefeld' }, karteFeld()), laufFeld(),
    ...(jetzt.length ? gruppen(jetzt, tag, naechste && naechste.quest.id) : [el('p', { klasse: 'leise', text: L('Nichts geplant.') })]),
    bald.length > 0 && el('h2', { text: L('Demnächst') }), ...bald.map(([t, x]) => el('button', { klasse: 'bald', onclick: () => questBlatt(x) }, el('span', { text: datum(t, KURZ) }), [x.zeit, x.titel].filter(Boolean).join(' '))), ...(n === 0 ? essZeile() : [])), neueZeile()];
}
// Aufklappbare Rubrik wie im Questbuch
function rubrik(name, titel, anzahl, inhalt, immerOffen) {
  const zu = !immerOffen && zugeklappt[name];
  return [el('button', { klasse: 'rubrik' + (zu ? ' zu' : ''), 'aria-expanded': String(!zu), onclick: () => { zugeklappt[name] = !zugeklappt[name]; zeichnen(); } }, zeichen('auf'), el('b', { text: titel }), el('small', { text: anzahl })), ...(zu ? [] : inhalt())];
}
const buchZeile = (q, unter, tun) => el('button', { klasse: 'eintrag buchzeile' + (q.bonus ? ' bonus' : ''), onclick: tun }, bild(q), el('span', {}, el('b', { text: q.titel }), unter && el('small', { text: unter })));
// Suchfeld, das beim Tippen stehen bleibt
function suchSeite(text, wert, setze, liste) {
  const teil = el('div', {}, liste());
  return [el('input', { type: 'search', placeholder: text, 'aria-label': text, value: wert, oninput: e => { setze(e.target.value); runde++; teil.replaceChildren(...liste()); } }), teil];
}
const passt = (worte, t) => { const s = Logik.suchform(t); return Logik.suchform(worte).trim().split(' ').filter(Boolean).every(w => s.includes(w)); };
const NAMEN = () => ({ 'Aktive Quests': L('Aktive Quests'), 'Demnächst': L('Demnächst'), Bonusquests: L('Bonusquests'), Geplant: L('Geplant'), Wiederkehrend: L('Wiederkehrend'), Notizbuch: L('Notizbuch'), 'Vergangene Termine': L('Vergangene Termine') });
function questListe() {
  const alle = daten.quests.filter(q => !questSuche || passt(questSuche, [q.titel, ...angaben(q), q.notiz, q.datum && datum(q.datum, { ...LANG, year: 'numeric' })].join(' ')));
  const aus = Logik.GRUPPEN.flatMap(g => {
    const wann = q => (Logik.naechsterTag(q, heute) || q.bis || '') + (q.zeit || ''), um = g === 'Vergangene Termine' ? -1 : 1;
    const teil = alle.filter(q => Logik.gruppe(q, heute) === g).sort((a, b) => um * wann(a).localeCompare(wann(b)) || a.titel.localeCompare(b.titel));
    return teil.length ? rubrik(g, NAMEN()[g], teil.length, () => teil.map(q => {
      const n = Logik.naechsterTag(q, heute) || q.bis;
      return buchZeile(q, [zielId() === q.id && L('Verfolgt'), n && datum(n, KURZ) + (q.zeit ? ' ' + q.zeit : ''), q.wiederholung && wiederholText(q), ...angaben(q), !q.datum && ersteZeile(q.notiz)].filter(Boolean).join(' · '), () => questBlatt(q));
    }), questSuche) : [];
  });
  return aus.length ? aus : [el('p', { klasse: 'leise', text: questSuche ? L('Nichts gefunden zu »{0}«.', questSuche) : L('Nichts geplant.') })];
}
const seiteQuests = () => [...suchSeite(L('In den Quests suchen'), questSuche, w => { questSuche = w; }, questListe), el('button', { klasse: 'neu', text: L('Neue Quest'), onclick: () => questBlatt(null, heute) })];
function chronikListe() {
  const alle = Logik.chronik(daten.quests).filter(c => !chronikSuche || passt(chronikSuche, [c.quest.titel, ...angaben(c.quest), c.quest.notiz, datum(c.tag, { ...LANG, year: 'numeric' })].join(' '))), da = alle.slice(0, 200);
  if (!da.length) return [el('p', { klasse: 'leise', text: chronikSuche ? L('Nichts gefunden zu »{0}«.', chronikSuche) : L('Hier steht alles, was du erledigt hast, nach Tagen sortiert.') })];
  const aus = [...new Set(da.map(c => c.tag))].flatMap(t => {
    const teil = da.filter(c => c.tag === t), n = Logik.abstandTage(t, heute);
    return rubrik('c' + t, n === 0 ? L('Heute') : n === 1 ? L('Gestern') : datum(t, { weekday: 'short', day: 'numeric', month: 'long', year: 'numeric' }), teil.length, () => teil.map(c => buchZeile(c.quest, [c.quest.zeit, ...angaben(c.quest), ersteZeile(c.quest.notiz)].filter(Boolean).join(' · '), () => questBlatt(c.quest, null, t))), chronikSuche);
  });
  return alle.length > 200 ? [...aus, el('p', { klasse: 'leise', text: L('{0} ältere Einträge findest du über die Suche.', alle.length - 200) })] : aus;
}
const seiteChronik = () => [...rubrik('zeiten', L('Zeitübersicht'), '', zeitUebersicht), ...suchSeite(L('In der Chronik suchen'), chronikSuche, w => { chronikSuche = w; }, chronikListe)];
// Der Startort: Mitte der Minimap ohne eigenen Standort, Beginn der Routen und Ort fürs Wetter.
function setzeStart(text, o) { if (aendern(d => { d.startwahl = { text, lat: o.lat, lon: o.lon, name: o.name || text, land: o.land || ((kartenDaten().heim || {}).land === 'de' ? 'de' : '') }; })) { wegArten.clear(); welt.x = -1; zeigeHinweis(L('Startort: {0}', text)); if ($('blatt').hidden) zeichnen(); } }
function startFeld() {
  const jetzt = (daten.startwahl || {}).text || kartenDaten().start || '', feld = el('input', { value: jetzt, placeholder: L('Stadt oder Adresse'), 'aria-label': L('Startort') }), info = el('div', { klasse: 'ortzeile' });
  const ziel = () => { const g = daten.glossar.find(x => x.ort && Logik.ortskennung(x.titel) === Logik.ortskennung(feld.value)); return g ? g.ort : feld.value.trim(); };   // »Zuhause« wird durch seine Adresse ersetzt
  const zeige = () => {
    const s = ortSchluessel(ziel()), l = ortSuchen[s]; if (!l) { info.replaceChildren(); return; }
    info.replaceChildren(...(l.stand === 'sucht' ? [el('p', { klasse: 'leise', text: L('Ort wird gesucht …') })] : l.stand === 'da' ? (l.treffer.length ? l.treffer : [daten.ortwahl[s]]).map(o => el('button', { klasse: 'treffer', onclick: () => { delete ortSuchen[s]; setzeStart(ziel(), o); } }, el('span', { text: o.name })))
      : [el('p', { klasse: 'fehler', text: l.stand === 'fehlt' ? L('Nicht gefunden. Versuch es genauer, zum Beispiel mit Straße, Hausnummer und Stadt.') : L('Die Ortssuche ist gerade nicht erreichbar. Sobald du wieder Netz hast, geht es von selbst weiter.') })]));
  };
  const los = () => { const t = ziel(); if (!t || t === jetzt) return; feld.blur(); ortAnzeige = zeige; const da = daten.ortwahl && daten.ortwahl[ortSchluessel(t)]; if (da) { setzeStart(t, da); return; } sucheOrt(t, true); zeige(); };
  feld.addEventListener('keydown', e => { if (e.key === 'Enter') los(); });
  return [el('p', { klasse: 'leise', text: L('Hier beginnt die Route, solange dein Standort aus ist. Auch das Wetter gilt für diesen Ort.') }), el('div', { klasse: 'startzeile' }, feld, el('button', { klasse: 'knopf', text: L('Suchen'), onclick: los })), info];
}
function seiteOptionen() {
  const q = daten.quellen || {}, darf = speicher.darf(), setze = tun => { if (aendern(d => { tun(d.quellen = d.quellen || {}); })) { speicher.holen(); zeichnen(); } };
  const schalter = (art, an, text, info) => [el('button', { klasse: 'schalter', role: 'switch', 'aria-checked': String(!!an), onclick: () => { setze(x => { x[art + 'An'] = !an; x.gefragt = true; }); if (!an && !darf.includes(art)) speicher.erlauben(art); } }, el('span', {}, el('b', { text }), el('small', { text: info })), el('i')),
    an && !darf.includes(art) && el('button', { klasse: 'knopf', text: L('Zugriff erlauben'), onclick: () => speicher.erlauben(art) })];
  return [el('h2', { text: L('Von diesem Handy übernehmen') }), el('p', { klasse: 'leise', text: L('Neues kommt von selbst dazu, sobald du die App öffnest oder das Handy an den PC anschließt. Die App liest nur, in Kalender und Kontakten ändert sie nie etwas.') }),
    ...schalter('kalender', q.kalenderAn, L('Kalender'), L('Termine mit Uhrzeit werden Termine, ganztägige werden Aufgaben.')),
    q.kalenderAn && [].concat(q.kalender || []).some(k => !k.leer) && el('div', { klasse: 'wahl', style: 'margin:4px 0 12px' }, q.kalender.filter(k => !k.leer).map(k => el('button', { klasse: 'knopf', text: /^[a-z_]*display_?name[a-z_]*$/i.test(k.name) ? L('Auf diesem Handy') : k.name, 'aria-pressed': String(k.an), onclick: () => setze(x => { const y = x.kalender.find(z => z.id === k.id); if (y) y.an = !k.an; }) }))),
    ...schalter('kontakte', q.kontakteAn, L('Kontakte'), L('Namen, Nummern und Adressen kommen ins Glossar, Geburtstage in den Kalender.')),
    el('p', { klasse: 'leise', text: L('Schaltest du etwas aus, bleibt das schon Übernommene stehen.') }),
    el('h2', { text: L('Startort') }), ...startFeld(),
    el('h2', { text: L('Unterwegs') }),
    el('button', { klasse: 'schalter', role: 'switch', 'aria-checked': String(!!daten.standort), onclick: () => setzeStandort(!daten.standort) }, el('span', {}, el('b', { text: L('Meinen Standort nutzen') }), el('small', { text: L('Zeigt auf der Karte, wo du bist, und führt von dort zum Ziel. Nur solange die Karte zu sehen ist. Für den Weg geht er an den Routendienst von OpenStreetMap, die App speichert ihn nicht.') })), el('i')),
    daten.standort && !darf.includes('standort') && el('button', { klasse: 'knopf', text: L('Zugriff erlauben'), onclick: () => speicher.erlauben('standort') }),
    el('button', { klasse: 'schalter', role: 'switch', 'aria-checked': String(daten.netz !== false), onclick: () => { if (aendern(d => { d.netz = d.netz === false; })) { Karte.vergiss(); zeichnen(); } } }, el('span', {}, el('b', { text: L('Karte, Wege und Wetter laden') }), el('small', { text: L('Wege kommen von OpenStreetMap, die Karte von OpenFreeMap, das Wetter von Open-Meteo.com und dem Deutschen Wetterdienst über Bright Sky. Hinaus gehen nur Start und Ziel, der Kartenausschnitt und grob dein Startort, nie Titel oder Notizen.') })), el('i')),
    el('button', { klasse: 'schalter', role: 'switch', 'aria-checked': String(daten.ortssuche !== false), onclick: () => { if (aendern(d => { d.ortssuche = d.ortssuche === false; })) { zeichnen(); sucheOffene(); } } }, el('span', {}, el('b', { text: L('Orte im Internet suchen') }), el('small', { text: L('Fragt OpenStreetMap nach eingetragenen Orten. Dabei gehen nur der Ort und grob die Gegend hinaus, in der du suchst. Alles andere bleibt auf dem Handy.') })), el('i')),
    el('h2', { text: L('Abgleich mit dem PC') }), el('p', { klasse: 'leise', text: daten.abgeglichen ? L('Zuletzt mit dem PC abgeglichen: {0}', new Date(daten.abgeglichen).toLocaleString(kultur(), { ...KURZ, hour: '2-digit', minute: '2-digit' })) : L('Schließ das Handy per Kabel an den PC an, dann kommen deine Quests herüber. Eintragen kannst du schon jetzt.') }),
    el('p', { klasse: 'leise', text: L('Farben, Sprache und der Saisonkalender kommen beim Abgleich vom PC. Ist eine Seite älter, bekommt sie dabei die neuere Version.') }),
    speicher.version() && el('p', { klasse: 'leise', text: L('Version {0}', speicher.version()) })];
}
// --- Gourmet-Event ---
const essName = n => (LEBENSMITTEL[sprache] || {})[n] || (sprache !== 'de' && LEBENSMITTEL.en[n]) || n;
const ESSGRUPPE = () => ({ Gemüse: L('Gemüse'), Salate: L('Salate'), Obst: L('Obst'), Kräuter: L('Kräuter'), Weiteres: L('Weiteres') });
const STUFEN = () => [L('Krümelsucher'), L('Naschkatze'), L('Marktgänger'), L('Topfgucker'), L('Kräuterkenner'), L('Küchenheld'), L('Feinschmecker'), L('Gaumenmeister'), L('Saisonmeister'), L('Gourmet-Legende')];
const MEDAILLE = () => [[L('Bronze'), '#C07F45'], [L('Silber'), '#BCC3CC'], [L('Gold'), '#E8B93C']];
const stufeTitel = nr => STUFEN()[Math.min(nr, 10) - 1];
const essen = () => [].concat((daten.gourmet && daten.gourmet.lebensmittel) || []).filter(Boolean);
const essBild = l => { const b = (l && l.bild) || 'weiteres', eigene = (daten.gourmet && daten.gourmet.bilder) || {}; return ladeBild(eigene[b] || `saison/${b}.jpg`, 'saison/weiteres.jpg'); };
const nachName = (a, b) => b.letzter - a.letzter || essName(a.name).localeCompare(essName(b.name), kultur());
const balken = (wert, ziel) => el('div', { klasse: 'balken' }, el('i', { style: `width:${ziel ? Math.min(100, 100 * wert / ziel) : 0}%` }));
const essStand = m => { const da = Logik.monatGegessen(daten.gegessen, m), frisch = Logik.saison(essen(), Number(m.slice(5))).filter(l => l.art === 'frisch'); return { anzahl: frisch.length, fertig: frisch.filter(l => da.includes(l.name)).length }; };
let essMonat = '';
function essKlick(l, an, m) {
  // Nachgetragenes zählt für den gezeigten Monat, wie am PC.
  const am = m === heute.slice(0, 7) ? heute : `${m}-${String(Logik.monatsTage(Number(m.slice(0, 4)), Number(m.slice(5)) - 1)).padStart(2, '0')}`;
  const punkte = Logik.punktestand(daten.gegessen), alt = essStand(m);
  if (!aendern(d => Logik.setzeGegessen(d.gegessen, l.name, an, am, Logik.essPunkte(l, d.gegessen)))) return;
  zeichnen();
  const neu = Logik.punktestand(daten.gegessen), s = essStand(m), teile = [L('+{0} Punkte', neu - punkte)]; if (neu <= punkte) { $('hinweis').hidden = true; return; }
  const med = Logik.medaille(s.fertig, s.anzahl); if (med > Logik.medaille(alt.fertig, alt.anzahl)) teile.push(L('Medaille in {0}!', MEDAILLE()[med - 1][0]));
  const st = Logik.stufe(neu).nr; if (st > Logik.stufe(punkte).nr) teile.push(L('Stufe {0} erreicht: {1}!', st, stufeTitel(st)));
  zeigeHinweis(`${essName(l.name)}: ${teile.join(' · ')}`, L('Rückgängig'), () => { aendern(d => Logik.setzeGegessen(d.gegessen, l.name, false, am, 0)); zeichnen(); });
}
function kachel(l, hat, m) {
  return el('button', { klasse: 'kachel' + (hat ? ' hat' : l.letzter ? ' letzter' : ''), role: 'checkbox', 'aria-checked': String(hat), 'aria-label': essName(l.name), disabled: m > heute.slice(0, 7), onclick: () => essKlick(l, !hat, m) },
    el('span', { klasse: 'essbild' }, essBild(l), hat ? el('i', { klasse: 'haken' }, zeichen('haken')) : [l.letzter ? el('i', { klasse: 'schild gold', text: L('letzter Monat') }) : l.neu && el('i', { klasse: 'schild', text: L('neu') }), el('i', { klasse: 'plus', text: '+' + Logik.essPunkte(l, daten.gegessen) })]), el('b', { text: essName(l.name) }));
}
function seiteGourmet() {
  const m = essMonat || heute.slice(0, 7), erster = m + '-01', nr = Number(m.slice(5)), alle = daten.gegessen, jahr = m.slice(0, 4), dieses = alle.filter(e => e.tag.startsWith(jahr + '-'));
  const da = Logik.monatGegessen(alle, m), jetzt = Logik.saison(essen(), nr), { anzahl, fertig } = essStand(m), bonus = jetzt.filter(l => l.art === 'lager' && da.includes(l.name)).length, verschieden = new Set(dieses.map(e => e.name)).size;
  const punkte = Logik.punktestand(alle), s = Logik.stufe(punkte), blaettern = n => { essMonat = Logik.plusMonate(erster, n).slice(0, 7); zeichnen(); }, g = daten.gourmet || {}, rest = da.filter(n => !jetzt.some(l => l.name === n));
  const teil = (art, titel) => { const t = jetzt.filter(l => l.art === art); return t.length ? [el('h2', { klasse: 'titel' + (art === 'lager' ? ' bonus' : ''), text: titel }), ...Logik.ESSGRUPPEN.flatMap(gr => { const x = t.filter(l => l.gruppe === gr).sort(nachName); return x.length ? [el('h2', { text: ESSGRUPPE()[gr] }), el('div', { klasse: 'kacheln' }, x.map(l => kachel(l, da.includes(l.name), m)))] : []; })] : []; };
  const kommt = Logik.saison(essen(), nr % 12 + 1).filter(l => l.neu).map(l => essName(l.name)).sort((a, b) => a.localeCompare(b, kultur())), letzte = [...alle].sort((a, b) => a.tag < b.tag ? -1 : a.tag > b.tag ? 1 : 0).slice(-6).reverse();
  return [el('div', { klasse: 'kopf mitte' }, el('h1', { text: L('Gourmet-Event im {0}', datum(erster, jahr === heute.slice(0, 4) ? { month: 'long' } : { month: 'long', year: 'numeric' })) }),
    el('div', { klasse: 'symbole' }, symbolKnopf('zurueck', L('Monat zurück'), () => blaettern(-1)), symbolKnopf('vor', L('Monat vor'), () => blaettern(1)))),
    ...(essen().length ? [
      anzahl > 0 && el('div', { klasse: 'medaillen' }, balken(fertig, anzahl), MEDAILLE().map(([name, farbe], i) => { const ziel = Logik.medaillenziel(i, anzahl), an = fertig >= ziel; return el('i', { klasse: an ? 'an' : null, role: 'img', style: `--f:${farbe};left:${[25, 60, 100][i]}%`, 'aria-label': L('Medaille {0}{1}', name, an ? L(', erreicht') : L(', ab {0}', ziel)), text: an ? '★' : ziel }); })),
      el('p', { klasse: 'leise', text: (anzahl ? fertig === anzahl ? L('Geschafft! Alles Frische dieses Monats probiert') : L('{0} von {1} frischen Lebensmitteln gegessen', fertig, anzahl) : L('Hier ist noch nichts Frisches eingetragen')) + (bonus ? L(' · +{0} Bonus', bonus) : '') + (verschieden ? L(' · {0} verschiedene im Jahr {1}', verschieden, jahr) : '') }),
      el('div', { klasse: 'stufe' }, el('b', { text: s.nr }), el('div', {}, el('strong', { text: stufeTitel(s.nr) }), balken(punkte - s.von, s.bis - s.von), el('small', { text: L('{0} Punkte · noch {1} bis Stufe {2}', punkte, s.bis - punkte, s.nr + 1) }))),
      ...teil('frisch', L('Frisch geerntet')), ...teil('lager', L('Bonus: aus dem Lager')),
      rest.length > 0 && el('p', { klasse: 'leise', text: L('Außerdem gegessen: {0}', rest.map(essName).join(', ')) }),
      kommt.length > 0 && el('p', { klasse: 'leise', text: L('Frisch dazu im {0}: {1}', datum(Logik.plusMonate(erster, 1), { month: 'long' }), kommt.join(', ')) }),
      el('h2', { klasse: 'titel', text: L('Sammlung {0}', jahr) }),
      ...Logik.ESSGRUPPEN.map(gr => { const soll = essen().filter(l => l.gruppe === gr).map(l => l.name); if (!soll.length) return null; const hat = new Set(dieses.map(e => e.name).filter(n => soll.includes(n))).size;
        return el('div', { klasse: 'sammlung' }, essBild({ bild: { Gemüse: 'gemuese', Kräuter: 'kraeuter' }[gr] || gr.toLowerCase() }), el('div', {}, L('{0}  {1} von {2}', ESSGRUPPE()[gr], hat, soll.length), balken(hat, soll.length))); }),
      el('h2', { klasse: 'titel', text: L('Zuletzt gegessen') }),
      ...(letzte.length ? letzte.map(e => el('div', { klasse: 'sammlung' }, essBild(essen().find(l => l.name === e.name)), el('div', { text: `${essName(e.name)}, ${datum(e.tag, { day: 'numeric', month: 'short' })}` }), el('b', { text: '+' + Logik.eintragspunkte(e) }))) : [el('p', { klasse: 'leise', text: L('Noch nichts. Tipp oben auf ein Bild, sobald du etwas davon gegessen hast.') })]),
      el('p', { klasse: 'leise', text: (g.region || '') + (g.ki ? L(' · Kalender von einer KI erstellt, kann Fehler enthalten') : g.quelle ? L(' · Quelle: {0}', g.quelle) : '') })]
    : [el('p', { klasse: 'leise', text: L('Hier steht, was in deiner Region gerade frisch ist. Der Kalender dazu kommt beim Abgleich vom PC.') })])];
}
// Kurzer Stand in der Leiste, wenn er am PC eingeschaltet ist
function essZeile() {
  if (!daten.gourmet || !daten.gourmet.an || !essen().length) return [];
  const m = heute.slice(0, 7), da = Logik.monatGegessen(daten.gegessen, m), frisch = Logik.saison(essen(), Number(m.slice(5))).filter(l => l.art === 'frisch'), offen = frisch.filter(l => !da.includes(l.name)).sort((a, b) => b.letzter - a.letzter || b.neu - a.neu || essName(a.name).localeCompare(essName(b.name), kultur()));
  if (!frisch.length) return [];
  return [el('h2', { text: L('Gourmet-Event') }), el('button', { klasse: 'esszeile', 'aria-label': L('Gourmet-Event öffnen'), onclick: () => { essMonat = ''; gehe('Gourmet'); } },
    L('{0}: {1} von {2} · Stufe {3}', datum(heute, { month: 'long' }), frisch.length - offen.length, frisch.length, Logik.stufe(Logik.punktestand(daten.gegessen)).nr), balken(frisch.length - offen.length, frisch.length), el('span', { klasse: 'essreihe' }, offen.slice(0, 6).map(l => essBild(l))),
    el('small', { text: offen.length ? L('Jetzt frisch: ') + offen.slice(0, 3).map(l => essName(l.name)).join(', ') + (offen.length > 3 ? ' …' : '') : L('Alles Frische probiert') }))];
}
function seiteKalender() {
  monat = monat || heute.slice(0, 7); auswahl = auswahl || heute;
  const erster = monat + '-01', [j, m] = monat.split('-').map(Number), zellen = [];
  const blaettern = n => { monat = Logik.plusMonate(erster, n).slice(0, 7); auswahl = monat === heute.slice(0, 7) ? heute : monat + '-01'; zeichnen(); };
  for (let i = 0; i < 7; i++) zellen.push(el('em', { text: datum(Logik.plus('2024-01-01', i), { weekday: 'short' }) }));
  const luecke = (Logik.wochentag(erster) + 6) % 7;
  for (let d = 1; d <= Logik.monatsTage(j, m - 1); d++) {
    const t = `${monat}-${String(d).padStart(2, '0')}`, da = Logik.tagesQuests(daten.quests, t, heute);
    zellen.push(el('button', { style: d === 1 ? `grid-column:${luecke + 1}` : null, 'aria-pressed': String(t === auswahl), 'aria-label': `${datum(t, LANG)}, ${da.length}`, onclick: () => { auswahl = t; zeichnen(); } },
      el('span', { klasse: t === heute ? 'heute' : null, text: da.length > 2 ? `${d}  +${da.length - 2}` : d }), el('span', { klasse: 'bilder' }, da.slice(0, 2).map(e => bild(e.quest, e.fertig ? 'ab' : null)))));
  }
  const tag = Logik.tagesQuests(daten.quests, auswahl, heute);
  return [el('div', { klasse: 'kopf mitte' }, el('h1', { text: datum(erster, { month: 'long', year: 'numeric' }) }),
    el('div', { klasse: 'symbole' }, symbolKnopf('zurueck', L('Monat zurück'), () => blaettern(-1)), symbolKnopf('vor', L('Monat vor'), () => blaettern(1)))),
    el('div', { klasse: 'monat' }, zellen), el('p', { style: 'margin:20px 0 0;font-weight:600', text: datum(auswahl, LANG) }),
    ...(tag.length ? gruppen(tag, auswahl) : [el('p', { klasse: 'leise', text: L('Nichts geplant.') })]),
    el('button', { klasse: 'neu', text: L('Neue Quest'), onclick: () => questBlatt(null, auswahl < heute ? heute : auswahl) })];
}
function glossarListe() {
  const treffer = daten.glossar.filter(g => passt(suche, [g.titel, kategoriepfad(g.kategorie), g.text, g.ort].join(' ')));
  if (!treffer.length) return [el('p', { klasse: 'leise', text: suche ? L('Nichts gefunden zu »{0}«.', suche) : L('Noch nichts im Glossar.') })];
  const kl = daten.kategorien, zu = new Set(), rang = Logik.glossarRang(treffer, daten.quests, heute), wichtig = g => rang.has(g.id) ? rang.get(g.id).rang : 1000;
  const zeile = (g, unter) => el('button', { klasse: 'eintrag buchzeile', onclick: () => glossarBlatt(g) }, ladeBild(bildQuelle(glossarBild(g)), 'symbole/reise.jpg', 'glossar'), el('span', {}, el('b', { text: g.titel }), unter && el('small', { text: unter })));
  const grund = g => { const r = rang.get(g.id); if (!r) return L('Wieder mal ansehen'); if (!r.quest) return L('Vor Kurzem geändert'); return `${r.rang === 0 ? L('Heute') : r.rang === 1 ? L('Morgen') : datum(r.tag, KURZ)} · ${r.quest.titel}`; };
  const aktuell = suche ? [] : Logik.aktuelle(treffer, rang, heute);
  return (aktuell.length ? rubrik('*Aktuell', L('Aktuell'), aktuell.length, () => aktuell.map(g => zeile(g, grund(g)))) : []).concat(Logik.kategoriebaum(treffer, kl, anzeige).flatMap(({ name: k, tiefe, ober }) => {
    const baum = Logik.teilbaum(k, kl), anzahl = treffer.filter(g => baum.includes(g.kategorie)).length;
    if (!anzahl || zu.has(ober)) { zu.add(k); return []; } if (!suche && zugeklappt['g' + k]) zu.add(k);
    const teil = treffer.filter(g => g.kategorie === k).sort((a, b) => wichtig(a) - wichtig(b) || a.titel.localeCompare(b.titel, kultur()));
    const aus = rubrik('g' + k, anzeige(k), anzahl, () => teil.map(g => { const unter = [sterneText(g), g.ort, (g.text || '').split('\n')[0]].filter(Boolean).join(' · ');
      return zeile(g, unter); }), suche);
    if (tiefe) for (const e of aus) e.style.marginLeft = Math.min(4, tiefe) * 16 + 'px';
    return aus;
  }));
}
const seiteGlossar = () => [...suchSeite(L('Im Glossar suchen'), suche, w => { suche = w; }, glossarListe), el('button', { klasse: 'neu', text: L('Neuer Glossareintrag'), onclick: () => glossarBlatt(null) })];
const SEITEN = { Leiste: seiteLeiste, Quests: seiteQuests, Kalender: seiteKalender, Karte: seiteKarte, Glossar: seiteGlossar, Chronik: seiteChronik, Gourmet: seiteGourmet, Optionen: seiteOptionen };
let gezeichnet = '';
function gehe(n) { blattStapel = []; kartenRueck = null; if (!$('blatt').hidden) blattZu(); seite = n; zeichnen(); }
function zeichnen() {
  const s = $('seite'), oben = gezeichnet === seite ? s.scrollTop : 0, reiter = $('reiter');
  runde++; s.replaceChildren(...SEITEN[seite]().filter(Boolean)); s.scrollTop = oben; document.body.classList.toggle('istleiste', seite === 'Leiste'); document.body.classList.toggle('istkarte', seite === 'Karte');
  if (seite !== 'Leiste') drehe = null; if (seite !== 'Karte') kartenNeu = null; const h = heimPunkt() || {}; speicher.kompass(!!drehe, h.lat || 0, h.lon || 0); speicher.standort(!!daten.standort && (seite === 'Karte' || !!drehe));
  reiter.hidden = seite === 'Leiste';
  if (!reiter.hidden) {
    const namen = { Quests: L('Quests'), Kalender: L('Kalender'), Karte: L('Karte'), Glossar: L('Glossar'), Chronik: L('Chronik'), Gourmet: L('Gourmet'), Optionen: L('Optionen') };
    reiter.replaceChildren(el('div', {}, Object.keys(namen).map(n => el('button', { text: namen[n], 'aria-current': n === seite ? 'page' : null, onclick: () => gehe(n) }))), symbolKnopf('zu', L('Schließen'), () => gehe('Leiste')));
    if (gezeichnet !== seite) reiter.querySelector('[aria-current]').scrollIntoView({ inline: 'center', block: 'nearest' });
  }
  gezeichnet = seite;
}
// Wischen blättert in der Leiste durch die Tage.
let wisch = null;
$('seite').addEventListener('touchstart', e => { wisch = seite === 'Leiste' && e.touches.length === 1 ? [e.touches[0].clientX, e.touches[0].clientY] : null; }, { passive: true });
$('seite').addEventListener('touchend', e => { if (!wisch) return; const x = e.changedTouches[0].clientX - wisch[0], y = e.changedTouches[0].clientY - wisch[1]; if (Math.abs(x) > 70 && Math.abs(x) > 2.5 * Math.abs(y)) { tag = Logik.plus(tag, x < 0 ? 1 : -1); zeichnen(); } }, { passive: true });
setInterval(() => { if (seite === 'Leiste' && $('blatt').hidden && !tippt()) neuerStand(); }, 60000);

// --- Bearbeiten ---
// Von einem Blatt geht es über Verknüpfungen zum nächsten und mit Zurück wieder hierher. Vorher wird Geändertes gesichert.
let blattStapel = [], blattNeu = false, blattSichern = null;
$('blatt').addEventListener('input', () => { blattNeu = true; });
$('blatt').addEventListener('click', e => { if (e.target.closest('.wahl button, .sterne button, .vorschlag button')) blattNeu = true; });
const nachSichern = tun => { if (!blattNeu || blattSichern()) tun(); };
const oeffne = id => { const q = daten.quests.find(x => x.id === id), g = !q && daten.glossar.find(x => x.id === id); if (q) questBlatt(q); else if (g) glossarBlatt(g); return !!(q || g); };
// Nach dem Sichern neu nachsehen: Umbenennen kann auch andere Einträge geändert haben.
const springe = (von, tun) => nachSichern(() => { blattStapel.push(() => oeffne(von)); tun(); });
// menue: liefert beim Öffnen die Zeilen [Text, Aktion], damit unter dem Titel keine Knöpfe herumstehen
function blattAuf(titel, inhalt, speichern, loeschen, symbol, menue) {
  const liste = menue && el('div', { klasse: 'blattmenue', role: 'menu', hidden: true }), punkte = menue && symbolKnopf('mehr', L('Weitere Möglichkeiten'), e => {
    e.stopPropagation(); if (!liste.hidden) { liste.hidden = true; return; }
    liste.replaceChildren(...menue().filter(Boolean).map(([t, tun]) => el('button', { role: 'menuitem', text: t, onclick: () => { liste.hidden = true; tun(); } }))); liste.hidden = false;
  });
  const b = $('blatt'); b.onclick = () => { if (liste) liste.hidden = true; }; fotoZiel = null; blattNeu = false; blattSichern = speichern;
  b.replaceChildren(el('div', { klasse: 'inhalt' }, el('div', { klasse: 'blattkopf' }, symbol, el('h1', { text: titel }), punkte, liste), inhalt),
    el('div', { klasse: 'fuss' }, loeschen && el('button', { klasse: 'knopf weg', text: L('Löschen'), onclick: loeschen }), el('button', { klasse: 'knopf', text: speichern ? L('Abbrechen') : L('Schließen'), onclick: () => blattZu() }), speichern && el('button', { klasse: 'knopf voll', text: L('Speichern'), onclick: () => { if (speichern()) blattZu(); } })));
  b.hidden = false; b.firstChild.scrollTop = 0;
}
function setzeBild(id, name) { return aendern(d => { (d.bildwahl = d.bildwahl || {})[id] = name; }); }
// Allgemeine Bilder: Stand vom PC und was hier seitdem gelöscht, aufgehoben oder hinzugefügt wurde, wie Merge-Bildaktionen am PC
function bilderStand(id) {
  const a = daten.aussehen || {}; let bilder = [].concat(a.allgemein || []), ohne = new Set([].concat(a.ohne || [])); const weg = new Set();
  for (const x of [].concat(daten.bildaktionen || [])) {
    if (x.a === 'dazu') bilder = [x.n, ...bilder.filter(n => n !== x.n)]; else if (x.a === 'heraus') bilder = bilder.filter(n => n !== x.n);
    else if (x.a === 'weg' && x.id === id) weg.add(x.n); else if (x.a === 'ohne') ohne.add(x.n); else if (x.a === 'alle') ohne = new Set();
  }
  return { bilder, ohne, weg };
}
// Bild ändern wie am PC: Vorschläge von ChatGPT, mitgelieferte Symbole, eigene Bilder oder ein Foto.
// Das Handy ist nie online: Der Wunsch wartet in »zeichnen«, der PC zeichnet nach dem Abgleich und schickt die Vorschläge in aussehen.zeichnet zurück.
function bildBlatt(e, art) {
  const ist = art === 'quest' ? bildName(e) : glossarBild(e), setze = n => { if (setzeBild(e.id, n)) blattZu(); }, knopf = (t, tun) => el('button', { klasse: 'knopf', text: t, onclick: tun });
  const wunsch = el('input', { maxlength: 120, 'aria-label': L('Wunsch, freiwillig') }), feld = el('div', { klasse: 'feld' }), sammlung = el('div', { klasse: 'feld' }); let bearbeiten = false;
  const tu = (a, n, id) => { if (aendern(d => { d.bildaktionen = [].concat(d.bildaktionen || [], { a, n, id: id || '' }); if (a === 'weg' && eigenesBild(id) === n) (d.bildwahl = d.bildwahl || {})[id] = ''; })) zeige(); };
  const ecke = (zeichen, name, seite, tun) => el('button', { klasse: 'ecke ' + seite, 'aria-label': name, text: zeichen, onclick: tun });
  // Beim Bearbeiten wählt ein Tipp auf das Bild nichts aus, dann zählen nur die Knöpfe in den Ecken.
  const kachel = (n, name, rolle, ...ecken) => el('div', { klasse: 'bildkachel' }, el('button', { 'aria-label': name, 'aria-pressed': String(n === ist), onclick: () => { if (!bearbeiten) setze(n); } }, ladeBild(bildQuelle(n), 'symbole/aufgabe.jpg', null, rolle)), bearbeiten && ecken);
  const zeigeVorschlaege = s => {
    const z = ((daten.aussehen || {}).zeichnet || {})[e.id] || {}, w = (daten.zeichnen || {})[e.id], wartet = typeof w === 'string', malt = !wartet && w !== null && z.stand === 'offen';
    const eigen = /^(eigen-|[a-f0-9]{32}$)/, bilder = [...new Set([eigen.test(ist) && !s.bilder.includes(ist) ? ist : '', ...[].concat(z.bilder || [])])].filter(n => n && !s.weg.has(n));
    const merke = x => { if (aendern(d => { d.zeichnen = d.zeichnen || {}; if (x === undefined) delete d.zeichnen[e.id]; else d.zeichnen[e.id] = x; })) zeige(); };
    const zeile = (n, i) => { const drin = s.bilder.includes(n); return kachel(n, L('Vorschlag {0}', i + 1), 'vorschlag', eigen.test(n) && ecke(drin ? '✓' : '+', drin ? L('Aus den allgemeinen Bildern nehmen') : L('Zu den allgemeinen Bildern legen'), 'links', () => tu(drin ? 'heraus' : 'dazu', n)), ecke('✕', L('Bild löschen'), 'rechts', () => tu('weg', n, e.id))); };
    feld.replaceChildren(...[el('span', { text: L('Vorschläge') }), bilder.length && el('div', { klasse: 'bildwahl vorschlaege' }, bilder.map(zeile)), !wartet && !malt && z.stand === 'fehler' && el('p', { klasse: 'fehler', text: L('Kein Logo gezeichnet: {0}', z.text) }),
      el('p', { klasse: 'leise', text: wartet ? L('Vorgemerkt. Steck das Handy an deinen PC, dann zeichnet er die Vorschläge.') : malt ? L('Dein PC zeichnet gerade, das dauert ein paar Minuten. Danach kommen die Vorschläge beim Abgleich hierher.') : L('Dein PC zeichnet drei Vorschläge mit ChatGPT, sobald du das Handy ansteckst. Hinaus gehen nur der Titel und dein Wunsch, bei Personen nur der Wunsch.') }),
      !wartet && !malt && beschriftet(L('Wunsch, freiwillig'), wunsch), el('div', { klasse: 'taten' }, wartet || malt ? knopf(L('Abbrechen'), () => merke(z.stand === 'offen' ? null : undefined)) : knopf(L('Drei neue Vorschläge zeichnen'), () => merke(wunsch.value.trim())))].filter(Boolean));
  };
  const zeigeSammlung = s => sammlung.replaceChildren(...[el('span', { text: L('Allgemeine Bilder') }),
    el('div', { klasse: 'taten' }, knopf(L('Bild hinzufügen'), () => speicher.fotoHolen(false, 'samm:' + e.id)), knopf(bearbeiten ? L('Fertig') : L('Bilder bearbeiten'), () => { bearbeiten = !bearbeiten; zeige(); }), bearbeiten && s.ohne.size > 0 && knopf(L('Gelöschte Symbole zurückholen'), () => tu('alle', ''))),
    bearbeiten && el('p', { klasse: 'leise', text: L('Mit dem Plus kommt ein Vorschlag zu den allgemeinen Bildern, mit dem X löschst du ein Bild.') }),
    el('div', { klasse: 'bildwahl allgemein' }, s.bilder.map((n, i) => kachel(n, L('Eigenes Bild {0}', i + 1), 'wahl', ecke('✕', L('Bild löschen'), 'rechts', () => tu('heraus', n)))), Object.keys(SYMBOLE).filter(n => !s.ohne.has(n)).map(n => kachel(n, L('Symbol {0}', n), 'wahl', ecke('✕', L('Bild löschen'), 'rechts', () => tu('ohne', n)))))].filter(Boolean));
  const zeige = () => { const s = bilderStand(e.id); zeigeVorschlaege(s); zeigeSammlung(s); };
  zeige();
  blattAuf(L('Bild ändern'), el('div', {}, el('p', { klasse: 'leise', text: e.titel }), el('div', { klasse: 'taten' }, knopf(L('Foto aufnehmen'), () => speicher.fotoHolen(true, 'bild:' + e.id)), knopf(L('Foto auswählen'), () => speicher.fotoHolen(false, 'bild:' + e.id)), eigenesBild(e.id) && knopf(L('Zurücksetzen'), () => setze(''))), feld, sammlung));
  fotoZiel = { id: 'bild:' + e.id, setze, zeige };
}
const bildKnopf = (e, art, quelle) => el('button', { klasse: 'bildknopf', 'aria-label': L('Bild ändern'), onclick: () => springe(e.id, () => bildBlatt(e, art)) }, ladeBild(quelle, 'symbole/aufgabe.jpg', 'gross' + (art === 'quest' ? '' : ' rund'), 'blatt'));
// Verknüpfungen in beide Richtungen, wie Update-Bezug am PC
function bezugFeld(e, istQuest) {
  if (istQuest) {
    const da = daten.glossar.filter(g => Logik.nennt(e, g.titel));
    return da.length ? el('div', { klasse: 'feld' }, el('span', { text: L('Im Glossar') }), el('div', { klasse: 'bezug' }, da.map(g => el('button', { 'aria-label': L('{0} öffnen', g.titel), onclick: () => springe(e.id, () => oeffne(g.id)) }, ladeBild(bildQuelle(glossarBild(g)), 'symbole/reise.jpg', 'glossar', 'bezug' + g.id), g.titel)))) : null;
  }
  const zu = q => !!(q.erledigtAm || q.beendet), da = daten.quests.filter(q => Logik.nennt(q, e.titel)).sort((a, b) => zu(a) - zu(b) || (b.datum || '').localeCompare(a.datum || '')).slice(0, 8);
  const wann = q => { if (q.erledigtAm) return L('Erledigt am {0}', datum(q.erledigtAm, { ...KURZ, year: 'numeric' })); const t = Logik.istFest(q) ? Logik.naechster(q, heute) : q.datum; return [t && datum(t, KURZ), q.zeit].filter(Boolean).join(' '); };
  return da.length ? el('div', { klasse: 'feld' }, el('span', { text: L('Quests') }), da.map(q => el('button', { klasse: 'eintrag buchzeile' + (q.bonus ? ' bonus' : ''), 'aria-label': L('{0} öffnen', q.titel), onclick: () => springe(e.id, () => oeffne(q.id)) }, ladeBild(bildQuelle(bildName(q)), 'symbole/aufgabe.jpg', null, 'bezug' + q.id), el('span', {}, el('b', { text: q.titel }), el('small', { text: wann(q) }))))) : null;
}
// Dieselben Punkte wie im Menü der Quest am PC
function questTaten(q, ausChronik) {
  const offen = !q.erledigtAm && !q.beendet, legbar = offen && !Logik.istFest(q), knopf = (t, tun) => [t, () => nachSichern(tun)], mach = tun => { if (aendern(d => { const x = d.quests.find(y => y.id === q.id); if (x) tun(x); })) blattZu(); };
  const mitOrt = q.ort || Logik.namen(q.wer).some(n => daten.glossar.some(g => g.ort && Logik.ortskennung(g.titel) === Logik.ortskennung(n)));
  const z = Logik.offeneZeit(daten.zeiten, q.id), nach = tun => () => { if (tun()) blattZu(); };
  return [offen && knopf(!z ? L('Zeit messen') : z.stand === 'laeuft' ? L('Pausieren') : L('Weitermachen'), nach(() => zeitTun(q.id, z && z.stand === 'laeuft' ? 'pause' : 'start'))), offen && z && knopf(L('Beenden'), nach(() => zeitEnde(q.id))), z && knopf(L('Zeitmessung abbrechen'), nach(() => zeitWeg(q.id))),
    !z && !ausChronik && !q.beendet && (q.erledigtAm || (offen && !q.wiederholung) || (legbar && q.datum <= heute)) && knopf(q.erledigtAm ? L('Wieder öffnen') : L('Erledigt'), () => mach(x => Logik.setzeFertig(x, !q.erledigtAm, heute, heute))),
    legbar && q.datum !== heute && knopf(L('Heute angehen'), () => { if (mitOrt) setzeZiel(q.id); mach(x => { x.datum = heute; }); }),
    offen && knopf(zielId() === q.id ? L('Nicht mehr verfolgen') : L('Auf der Minimap verfolgen'), () => { if (setzeZiel(zielId() === q.id ? '' : q.id)) blattZu(); }),
    offen && !q.wiederholung && q.datum && knopf(L('Ins Notizbuch'), () => mach(x => { x.datum = ''; x.zeit = ''; })), knopf(L('Bild ändern …'), () => { blattStapel.push(() => oeffne(q.id)); bildBlatt(q, 'quest'); })];
}
function blattZu() { fotoZiel = null; ortAnzeige = null; while (blattStapel.length) if (blattStapel.pop()()) return; $('blatt').hidden = true; $('blatt').replaceChildren(); zeichnen(); sucheOffene(); }
window.zurueck = () => {
  if (!$('blatt').hidden) { const m = document.querySelector('.blattmenue'); if (m && !m.hidden) m.hidden = true; else blattZu(); return true; }
  if (seite === 'Karte' && kartenRueck) { const r = kartenRueck; gehe(r.seite); oeffne(r.id); return true; }
  if (seite !== 'Leiste') { gehe('Leiste'); return true; } if (tag !== heute) { tag = heute; zeichnen(); return true; } return false;
};
const beschriftet = (text, feld) => el('label', {}, el('span', { text }), feld);
function wahl(moeglich, start, beiWahl) {
  const w = el('div', { klasse: 'wahl' }); w.wert = start;
  w.setze = x => { w.wert = x; for (const k of w.children) k.setAttribute('aria-pressed', String(k.dataset.wert === String(x))); };
  for (const [x, t] of moeglich) w.append(el('button', { klasse: 'knopf', text: t, 'data-wert': x, onclick: () => { w.setze(x); beiWahl && beiWahl(x); } }));
  w.setze(start); return w;
}
// Eingabe mit passenden Namen aus dem Glossar darunter
function mitVorschlag(feld, kategorien, mehrere) {
  const v = el('div', { klasse: 'vorschlag' });
  const zeige = () => {
    const teile = mehrere ? feld.value.split(',') : [feld.value], tippt = teile[teile.length - 1].trim().toLowerCase(), da = teile.map(t => t.trim().toLowerCase());
    v.replaceChildren(...daten.glossar.filter(g => kategorien.includes(g.kategorie) && !da.includes(g.titel.toLowerCase()) && g.titel.toLowerCase().includes(tippt)).slice(0, 5)
      .map(g => el('button', { text: g.titel, onclick: () => { feld.value = mehrere ? [...teile.slice(0, -1).map(t => t.trim()).filter(Boolean), g.titel].join(', ') : g.titel; feld.dispatchEvent(new Event('input', { bubbles: true })); feld.dispatchEvent(new Event('change', { bubbles: true })); } })));
  };
  feld.addEventListener('input', zeige); feld.addEventListener('focus', zeige);
  return el('div', {}, feld, v);
}
// erledigt: der Tag, wenn die Quest aus der Chronik geöffnet wurde
function questBlatt(q, tag, erledigt) {
  const alt = q || { titel: '', datum: tag, zeit: '', ort: '', wer: '', notiz: '', wiederholung: '', bis: '', bonus: false, abstand: 0, erledigtAm: '', erledigtTage: [] };
  // Bei laufenden Serien steht der nächste Tag da, nicht der Anfang.
  const start = Logik.istFest(alt) && !Logik.istZeitraum(alt) ? Logik.naechster(alt, heute) || alt.datum : alt.datum || '';
  const titel = el('input', { value: alt.titel, enterkeyhint: 'done' }), wann = el('input', { type: 'date', value: start }), zeit = el('input', { type: 'time', value: alt.zeit || '' });
  let artGewaehlt = false;
  const art = wahl([['aufgabe', L('Aufgabe')], ['termin', L('Termin')]], Logik.istTermin(alt) ? 'termin' : 'aufgabe', () => { artGewaehlt = true; artText(); });
  const artInfo = el('div', { klasse: 'leise', style: 'margin-top:6px' });
  const artText = () => { artInfo.textContent = art.wert === 'termin' ? L('Termin: gilt nur an seinem Tag') : L('Aufgabe: bleibt stehen bis zum Abhaken'); };
  const serie = el('select', {}, [['', L('Einmalig')], ['zeitraum', L('Über mehrere Tage')], ['taeglich', L('Täglich')], ['werktags', L('Werktags')], ['woechentlich', L('Wöchentlich')], ['monatlich', L('Monatlich')], ['jaehrlich', L('Jährlich, z. B. Geburtstage')], ['nachErledigung', L('Ab dem Abhaken')]].map(([w, t]) => el('option', { value: w, text: t })));
  serie.value = Logik.istZeitraum(alt) ? 'zeitraum' : alt.wiederholung || '';
  const abstand = el('input', { type: 'number', inputmode: 'numeric', min: 1, max: 999, value: Number(alt.abstand) || 1 }), bis = el('input', { type: 'date', value: alt.bis || '' });
  const abstandInfo = el('div', { klasse: 'leise', style: 'margin-top:6px' }), abstandFeld = el('div', {}, beschriftet(L('Abstand'), abstand), abstandInfo), bisFeld = beschriftet(L('Letzter Tag, freiwillig'), bis); let vorher = serie.value;
  const artFeld = el('div', { klasse: 'feld' }, el('span', { text: L('Art') }), art, artInfo);
  const serieText = () => {
    const raum = serie.value === 'zeitraum'; if (vorher === 'zeitraum' && !raum) bis.value = ''; if (raum && vorher !== 'zeitraum') { art.setze('termin'); artGewaehlt = true; } vorher = serie.value;
    bisFeld.querySelector('span').textContent = raum ? L('Letzter Tag') : L('Letzter Tag, freiwillig'); artFeld.hidden = raum;
    abstandFeld.hidden = ['', 'zeitraum', 'werktags'].includes(serie.value); bisFeld.hidden = ['', 'nachErledigung'].includes(serie.value);
    abstandInfo.textContent = wiederholText({ wiederholung: serie.value, abstand: Math.max(1, Number(abstand.value) || 1) });
    if (!artGewaehlt && (alt.termin === null || alt.termin === undefined)) art.setze(zeit.value || serie.value === 'jaehrlich' ? 'termin' : 'aufgabe');
    artText();
  };
  for (const f of [serie, abstand, zeit]) f.addEventListener('input', serieText);
  const bonus = wahl([['nein', L('Normale Quest')], ['ja', L('Bonusquest')]], alt.bonus ? 'ja' : 'nein');
  const eingaben = {}, wo = ortZeile(alt, 'quest', () => ({ ort: eingaben.ort ? eingaben.ort.value.trim() : alt.ort || '', wer: eingaben.wer ? eingaben.wer.value.trim() : alt.wer || '' }));
  const alleFelder = Logik.felder(daten.glossar, daten.kategorien), alsFeld = f => { const e = eingaben[f.schluessel] = el('input', { value: Logik.feldwert(alt, f.schluessel) }); e.addEventListener('input', wo.zeige); e.addEventListener('change', wo.suche); const teil = beschriftet(anzeige(f.frage), mitVorschlag(e, f.kategorien, f.schluessel !== 'ort')); return { ...f, e, teil: f.schluessel === 'ort' ? el('div', {}, teil, wo) : teil }; };
  // Weitere Felder aus eigenen Kategorien lassen sich dazuholen.
  const felder = Logik.questFelder(alt, alleFelder).map(alsFeld), felderTeil = el('div'), mehr = el('div', { klasse: 'taten' }); let felderNeu = false;
  const zeigeFelder = () => { felderTeil.replaceChildren(...felder.map(f => f.teil)); mehr.replaceChildren(...alleFelder.filter(f => !felder.some(x => x.schluessel === f.schluessel)).map(f => el('button', { klasse: 'knopf', text: '+ ' + anzeige(f.frage), onclick: () => { const n = alsFeld(f); felder.push(n); felderNeu = blattNeu = true; zeigeFelder(); n.e.focus(); } }))); };
  zeigeFelder();
  const notiz = el('textarea', { rows: 4 }); notiz.value = (alt.notiz || '').replace(/\r/g, '');
  serieText();
  const speichern = () => {
    const name = titel.value.trim(); if (!name) { zeigeHinweis(L('Da fehlt noch, was zu tun ist.')); titel.focus(); return; }
    const raum = serie.value === 'zeitraum';
    if (raum && !bis.value) { zeigeHinweis(L('Wann ist der letzte Tag?')); bis.focus(); return; }
    if (raum && bis.value <= (wann.value || heute)) { zeigeHinweis(L('Der letzte Tag muss nach dem ersten liegen.')); bis.focus(); return; }
    const n = raum ? 1 : Math.min(999, Math.max(1, Math.round(Number(abstand.value)) || 1));
    const ok = aendern(d => {
      let x = q && d.quests.find(y => y.id === q.id);
      if (!x) { x = { ...alt, id: q ? q.id : neueId() }; d.quests.push(x); }
      x.titel = name; x.zeit = zeit.value;
      const w = raum ? 'taeglich' : serie.value, neuerAbstand = w === '' || w === 'werktags' || (n === 1 && w !== 'nachErledigung') ? 0 : n;
      if (w !== (x.wiederholung || '') || neuerAbstand !== (Number(x.abstand) || 0)) Logik.setzeWiederholung(x, w, n, wann.value !== start || !q ? wann.value : '', heute);
      else if (wann.value !== start) { x.datum = wann.value; if (!x.wiederholung) x.erledigtAm = ''; }
      if (!x.datum && (x.zeit || x.wiederholung)) x.datum = heute;
      x.bis = ['', 'nachErledigung'].includes(w) ? '' : bis.value;
      Logik.setzeTermin(x, raum || art.wert === 'termin'); x.bonus = bonus.wert === 'ja';
      if (felderNeu) x.zeigen = felder.map(f => f.schluessel);
      for (const f of felder) if (f.e.value.trim() !== Logik.feldwert(alt, f.schluessel)) Logik.setzeFeld(x, f.schluessel, f.e.value.trim());
      Logik.feldEintraege(d.glossar, d.kategorien, x, neueId);
      if (notiz.value.trim() !== (alt.notiz || '').replace(/\r/g, '').trim()) x.notiz = notiz.value.trim().replace(/\n/g, '\r\n');
    });
    return ok;
  };
  const loeschen = q && (() => {
    let weg, stelle;
    if (!aendern(d => { stelle = d.quests.findIndex(y => y.id === q.id); if (stelle < 0) return; weg = JSON.parse(JSON.stringify(d.quests[stelle])); if (!weg.beendet && Logik.tageVon(weg).length) d.quests[stelle].beendet = true; else d.quests.splice(stelle, 1); })) return;
    blattZu();
    if (weg) zeigeHinweis(L('Gelöscht'), L('Rückgängig'), () => { aendern(d => { const i = d.quests.findIndex(y => y.id === weg.id); if (i >= 0) d.quests[i] = weg; else d.quests.splice(stelle, 0, weg); }); zeichnen(); });
  });
  const gemessen = q && Logik.zeitStatistik(daten.zeiten.filter(z => z.quest === q.id), [], '0000', '9999').liste[0];
  blattAuf(q ? q.titel : L('Neue Quest'), el('div', {}, gemessen && gemessen.male > 0 && el('p', { klasse: 'leise', text: L('{0}-mal beendet, im Schnitt {1}', gemessen.male, zeitText(gemessen.schnitt)) }), q && bezugFeld(q, true), erledigt && el('div', { klasse: 'wahl', style: 'align-items:center;margin-top:14px' }, el('span', { klasse: 'leise', text: L('Erledigt am {0}', datum(erledigt, { ...KURZ, year: 'numeric' })) }), !q.beendet && el('button', { klasse: 'knopf', text: L('Wieder öffnen'), onclick: () => { if (aendern(d => { const x = d.quests.find(y => y.id === q.id); if (x) Logik.setzeFertig(x, false, erledigt, heute); })) blattZu(); } })), beschriftet(L('Titel'), titel), el('div', { klasse: 'paar' }, beschriftet(L('Wann'), wann), beschriftet(L('Uhrzeit'), zeit)), artFeld,
    beschriftet(L('Wiederholung'), serie), abstandFeld, bisFeld, felderTeil, mehr, beschriftet(L('Notizen'), notiz), el('div', { klasse: 'feld' }, bonus)), speichern, loeschen, q && bildKnopf(q, 'quest', bildQuelle(bildName(q))), q && (() => questTaten(q, erledigt)));
  if (!q) titel.focus();
}
function glossarBlatt(g) {
  const alt = g || { titel: '', kategorie: 'Besondere Personen', text: '', ort: '' };
  const titel = el('input', { value: alt.titel }), ort = el('input', { value: alt.ort || '' }), text = el('textarea', { rows: 6 }); text.value = (alt.text || '').replace(/\r/g, '');
  const alle = Logik.kategoriebaum(daten.glossar.concat(['Personen', 'Orte', 'Allgemein'].map(k => ({ kategorie: k }))), daten.kategorien, anzeige), wahl = () => alle.map(k => el('option', { value: k.name, text: '\u00a0\u00a0\u00a0'.repeat(k.tiefe) + anzeige(k.name) }));
  const kategorie = el('select', {}, wahl(), el('option', { value: '+', text: L('Neue Kategorie …') })); kategorie.value = alt.kategorie;
  const neue = el('input'), ueber = el('select', {}, el('option', { value: '', text: L('eigenständig') }), wahl()), neueFeld = el('div', {}, beschriftet(L('Neue Kategorie'), neue), beschriftet(L('Gehört zu'), ueber)); neueFeld.hidden = true;
  kategorie.addEventListener('input', () => { neueFeld.hidden = kategorie.value !== '+'; });
  const speichern = () => {
    const name = titel.value.trim(), k = kategorie.value === '+' ? kennung(neue.value.trim()) : kategorie.value;
    if (!name || !k) { zeigeHinweis(L('Der Name fehlt noch.')); (name ? neue : titel).focus(); return; }
    if (daten.glossar.some(x => x.titel.toLowerCase() === name.toLowerCase() && (!g || x.id !== g.id))) { zeigeHinweis(L('»{0}« gibt es schon.', name)); return; }
    const ok = aendern(d => {
      if (kategorie.value === '+' && ueber.value && !Logik.teilbaum(k, d.kategorien).includes(ueber.value) && !Logik.kategorien(d.glossar, d.kategorien).some(n => n.toLowerCase() === k.toLowerCase())) d.kategorien.push({ name: k, frage: '', ober: ueber.value });
      let x = g && d.glossar.find(y => y.id === g.id);
      if (!x) { x = { id: g ? g.id : neueId(), titel: name, kategorie: k, text: '', ort: '' }; d.glossar.push(x); }
      // Quests, die den alten Namen nennen, ziehen mit.
      Logik.benenneUm(d.quests, name, x.titel);
      x.titel = name; x.kategorie = k; x.ort = ort.value.trim(); if (n !== sterne(x)) x.sterne = n; if (foto !== (alt.foto || '')) x.foto = foto;
      if (text.value.trim() !== (alt.text || '').replace(/\r/g, '').trim()) x.text = text.value.trim().replace(/\n/g, '\r\n');
    });
    return ok;
  };
  let n = sterne(alt); const reihe = el('div', { klasse: 'sterne', role: 'group', 'aria-label': L('Bewertung') });
  const zeigeSterne = () => reihe.replaceChildren(...[1, 2, 3, 4, 5].map(i => el('button', { type: 'button', klasse: i <= n ? 'an' : null, 'aria-label': L('{0} von 5 Sternen', i), 'aria-pressed': String(i === n), text: i <= n ? '★' : '☆', onclick: () => { n = i === n ? 0 : i; zeigeSterne(); } })));
  zeigeSterne();
  let foto = alt.foto || ''; const fotoId = g ? g.id : 'neu', fotoFeld = el('div', { klasse: 'foto' });
  const zeigeFoto = () => {
    const b = foto && speicher.foto(foto);
    fotoFeld.replaceChildren(...(b ? [el('img', { src: 'data:image/jpeg;base64,' + b, alt: L('Foto'), onclick: e => e.target.classList.toggle('ganz') })] : foto ? [el('p', { klasse: 'leise', text: L('Das Foto kommt beim nächsten Abgleich.') })] : []));
  };
  zeigeFoto();
  const wo = ortZeile(alt, 'glossar', () => ({ ort: ort.value.trim() })); ort.addEventListener('input', wo.zeige); ort.addEventListener('change', wo.suche);
  const ziel = g && zielId() === g.id, menue = () => [g && g.ort && [ziel ? L('Route beenden') : L('Route hierhin'), () => nachSichern(() => { if (!setzeZiel(ziel ? '' : g.id)) return; if (ziel) blattZu(); else zeigeKarte(g.id); })],
    g && g.ort && ortZu(g, 'glossar').ort && [L('Als Startort nehmen'), () => nachSichern(() => { setzeStart(g.ort, ortZu(g, 'glossar').ort); })],
    g && [L('Bild ändern …'), () => springe(g.id, () => bildBlatt(g, 'glossar'))], [L('Foto aufnehmen'), () => speicher.fotoHolen(true, fotoId)], [L('Foto auswählen'), () => speicher.fotoHolen(false, fotoId)], foto && [L('Foto entfernen'), () => { foto = ''; blattNeu = true; zeigeFoto(); }]];
  const loeschen = g && (() => {
    let weg, stelle;
    if (!aendern(d => { stelle = d.glossar.findIndex(y => y.id === g.id); if (stelle >= 0) weg = d.glossar.splice(stelle, 1)[0]; })) return;
    blattZu(); if (weg) zeigeHinweis(L('Gelöscht'), L('Rückgängig'), () => { aendern(d => { d.glossar.splice(stelle, 0, weg); }); zeichnen(); });
  });
  blattAuf(g ? g.titel : L('Neuer Glossareintrag'), el('div', {}, fotoFeld, g && bezugFeld(g, false), beschriftet(L('Name'), titel), beschriftet(L('Kategorie'), kategorie), neueFeld, beschriftet(L('Adresse'), ort), wo, el('div', { klasse: 'feld' }, el('span', { text: L('Bewertung') }), reihe), beschriftet(L('Notizen'), text)), speichern, loeschen, g && bildKnopf(g, 'glossar', bildQuelle(glossarBild(g))), menue);
  fotoZiel = { id: fotoId, setze: name => { foto = name; blattNeu = true; zeigeFoto(); }, zeige: zeigeFoto };
  if (!g) titel.focus();
}
if (window.Handy || window.TESTDATEN) neuerStand();
