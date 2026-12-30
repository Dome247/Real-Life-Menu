// Oberfläche der Handy-App. Texte laufen wie am PC über L, der deutsche Text ist der Schlüssel.
'use strict';
const $ = id => document.getElementById(id);
const speicher = window.Handy || { laden: () => window.TESTDATEN, speichern: t => { const d = JSON.parse(t); d.version++; window.TESTDATEN = JSON.stringify(d); return true; }, leiste: () => {} };
let daten, sprache = 'de', seite = 'Quests', monat, auswahl, suche = '', notizbuchOffen = false, heute = Logik.heute(), hinweisUhr;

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
  for (const k of ['quests', 'glossar', 'kategorien']) d[k] = [].concat(d[k] || []).filter(Boolean);
  return d;
}
// Immer auf dem neuesten Stand ändern: Währenddessen kann der PC etwas geschickt haben.
function aendern(tun) {
  for (let i = 0; i < 3; i++) {
    const d = laden(); tun(d);
    if (speicher.speichern(JSON.stringify(d))) { daten = laden(); return true; }
  }
  zeigeHinweis(L('Nicht gespeichert. Bitte nochmal versuchen.')); return false;
}
window.neuerStand = () => { heute = Logik.heute(); daten = laden(); gestalten(); zeichnen(); };

// --- Aussehen, kommt vom PC ---
const rgb = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
const hex = f => '#' + f.map(x => Math.round(x).toString(16).padStart(2, '0')).join('');
const mische = (a, b, n) => hex(rgb(a).map((x, i) => x * (1 - n) + rgb(b)[i] * n));
const helligkeit = h => rgb(h).map(x => x / 255).map(c => c <= .04045 ? c / 12.92 : ((c + .055) / 1.055) ** 2.4).reduce((s, x, i) => s + x * [.2126, .7152, .0722][i], 0);
function gestalten() {
  const a = daten.aussehen || {}, eigene = (navigator.language || 'en').slice(0, 2);
  sprache = a.sprache && SPRACHEN.includes(a.sprache) ? a.sprache : SPRACHEN.includes(eigene) ? eigene : 'en';
  document.documentElement.lang = sprache;
  const h = [].concat(a.hinten || '#1B2026'), oben = h[0], unten = h[1] || h[0], s = a.schrift || '#F1EBDD', mitte = mische(oben, unten, .5), dunkel = helligkeit(mitte) < .18;
  const w = { hinten: oben, verlauf: unten, schrift: s, akzent: a.akzent || '#E3B341', leise: mische(s, mitte, .25), feld: mische(mitte, s, .08), rand: mische(mitte, s, .28),
    fertig: dunkel ? '#8FBF7A' : '#3A6E27', bonus: dunkel ? '#8EC5E8' : '#1B557D', fehler: dunkel ? '#F0907F' : '#A32A18', zier: a.zier ? '"Noto Serif", Georgia, serif' : 'Roboto, sans-serif' };
  for (const k in w) document.documentElement.style.setProperty('--' + k, w[k]);
  document.body.classList.toggle('hell', !dunkel);
  speicher.leiste(unten, !dunkel);
}
const symbole = {};
function bildName(q) {
  if (q.symbol && SYMBOLE[q.symbol]) return q.symbol;
  const k = sprache + q.titel;
  if (!(k in symbole)) symbole[k] = Logik.findeSymbol(q.titel, [SYMBOLE_SPRACHE[sprache] || {}, SYMBOLE]);
  return symbole[k] || (q.bonus ? 'bonus' : Logik.istTermin(q) ? 'termin' : 'aufgabe');
}
const bild = (q, klasse) => el('img', { src: `symbole/${bildName(q)}.jpg`, alt: '', klasse });

// --- Bausteine ---
function wiederholText(q) {
  const n = Number(q.abstand) || 0, w = q.wiederholung;
  if (w === 'nachErledigung') return n === 1 ? L('am Tag nach dem Abhaken wieder') : n === 7 ? L('1 Woche nach dem Abhaken wieder') : n % 7 === 0 ? L('{0} Wochen nach dem Abhaken wieder', n / 7) : L('{0} Tage nach dem Abhaken wieder', n);
  if (n > 1) { const t = { taeglich: L('alle {0} Tage', n), woechentlich: L('alle {0} Wochen', n), monatlich: L('alle {0} Monate', n), jaehrlich: L('alle {0} Jahre', n) }[w]; if (t) return t; }
  return { taeglich: L('täglich'), werktags: L('werktags'), woechentlich: L('wöchentlich'), monatlich: L('monatlich'), jaehrlich: L('jährlich') }[w] || L('einmalig');
}
function questZeile(q, tag, fertig, davor) {
  const unter = [davor, q.zeit, q.ort, q.wer, q.wiederholung && wiederholText(q)].filter(Boolean).join(' · ');
  const raute = el('button', { klasse: 'raute', role: 'checkbox', 'aria-checked': String(fertig), 'aria-label': q.titel, onclick: () => { if (aendern(d => { const x = d.quests.find(y => y.id === q.id); if (x) Logik.setzeFertig(x, !fertig, tag || heute, heute); })) zeichnen(); } }, el('i'));
  return el('div', { klasse: 'quest' + (fertig ? ' fertig' : '') + (q.bonus ? ' bonus' : '') }, raute,
    el('button', { klasse: 'eintrag', onclick: () => questBlatt(q) }, bild(q), el('span', {}, el('b', { text: q.titel }), unter && el('small', { text: unter }))));
}
function gruppen(eintraege, tag) {
  return Logik.BEREICHE.flatMap(b => {
    const teil = eintraege.filter(e => e.bereich === b);
    return teil.length ? [el('h2', { text: { Termine: L('Termine'), Aufgaben: L('Aufgaben'), Bonusquests: L('Bonusquests') }[b] }), ...teil.map(e => questZeile(e.quest, tag, e.fertig))] : [];
  });
}
function zeigeHinweis(text, knopf, tun) {
  clearTimeout(hinweisUhr); const h = $('hinweis');
  h.replaceChildren(el('span', { text }), ...(knopf ? [el('button', { text: knopf, onclick: () => { h.hidden = true; tun(); } })] : [])); h.hidden = false;
  hinweisUhr = setTimeout(() => { h.hidden = true; }, knopf ? 7000 : 3500);
}

// --- Seiten ---
function seiteQuests() {
  const jetzt = Logik.tagesQuests(daten.quests, heute, heute), zaehlt = jetzt.filter(e => e.bereich !== 'Bonusquests'), fertig = zaehlt.filter(e => e.fertig).length;
  const teile = [el('h1', { text: datum(heute, LANG) })];
  if (!daten.abgeglichen) teile.push(el('p', { klasse: 'karte', text: L('Schließ das Handy per Kabel an den PC an, dann kommen deine Quests herüber. Eintragen kannst du schon jetzt.') }));
  if (zaehlt.length) teile.push(el('div', { klasse: 'leise', text: L('{0} von {1} erledigt', fertig, zaehlt.length) }), el('div', { klasse: 'balken' }, el('i', { style: `width:${100 * fertig / zaehlt.length}%` })));
  teile.push(...(jetzt.length ? gruppen(jetzt, heute) : [el('p', { klasse: 'leise', text: L('Nichts geplant.') })]));
  const bald = [];
  for (let i = 1; i <= 7; i++) { const t = Logik.plus(heute, i); for (const e of Logik.tagesQuests(daten.quests, t, heute)) bald.push(questZeile(e.quest, t, e.fertig, i === 1 ? L('Morgen') : datum(t, KURZ))); }
  if (bald.length) teile.push(el('h2', { text: L('Demnächst') }), ...bald);
  const notizbuch = daten.quests.filter(q => !q.datum && !q.wiederholung && !q.erledigtAm && !q.beendet);
  if (notizbuch.length) {
    teile.push(el('h2', {}, el('button', { text: `${L('Notizbuch')} (${notizbuch.length})`, 'aria-expanded': String(notizbuchOffen), style: 'min-height:44px', onclick: () => { notizbuchOffen = !notizbuchOffen; zeichnen(); } })));
    if (notizbuchOffen) teile.push(...notizbuch.map(q => questZeile(q, heute, false)));
  }
  if (daten.abgeglichen) teile.push(el('p', { klasse: 'leise', style: 'margin-top:28px', text: L('Zuletzt mit dem PC abgeglichen: {0}', new Date(daten.abgeglichen).toLocaleString(kultur(), { ...KURZ, hour: '2-digit', minute: '2-digit' })) }));
  teile.push(el('button', { klasse: 'neu', text: L('Neue Quest'), onclick: () => questBlatt(null, heute) }));
  return teile;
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
  return [el('div', { klasse: 'kopf', style: 'align-items:center' }, el('h1', { text: datum(erster, { month: 'long', year: 'numeric' }) }),
    el('div', { klasse: 'pfeile' }, el('button', { 'aria-label': L('Monat zurück'), onclick: () => blaettern(-1) }, el('i')), el('button', { 'aria-label': L('Monat vor'), onclick: () => blaettern(1) }, el('i')))),
    el('div', { klasse: 'monat' }, zellen), el('p', { style: 'margin:20px 0 0;font-weight:600', text: datum(auswahl, LANG) }),
    ...(tag.length ? gruppen(tag, auswahl) : [el('p', { klasse: 'leise', text: L('Nichts geplant.') })]),
    el('button', { klasse: 'neu', text: L('Neue Quest'), onclick: () => questBlatt(null, auswahl < heute ? heute : auswahl) })];
}
function glossarListe() {
  const worte = Logik.suchform(suche).trim().split(' ').filter(Boolean);
  const treffer = daten.glossar.filter(g => { const t = Logik.suchform([g.titel, g.kategorie, g.text, g.ort].join(' ')); return worte.every(w => t.includes(w)); });
  if (!treffer.length) return [el('p', { klasse: 'leise', text: suche ? L('Nichts gefunden zu »{0}«.', suche) : L('Noch nichts im Glossar.') })];
  return Logik.kategorien(treffer, []).flatMap(k => {
    const teil = treffer.filter(g => g.kategorie === k).sort((a, b) => a.titel.localeCompare(b.titel, kultur()));
    return teil.length ? [el('h2', { text: anzeige(k) }), ...teil.map(g => { const unter = [g.ort, (g.text || '').split('\n')[0]].filter(Boolean).join(' · ');
      return el('button', { klasse: 'eintrag', style: 'width:100%', onclick: () => glossarBlatt(g) }, el('span', {}, el('b', { text: g.titel }), unter && el('small', { text: unter }))); })] : [];
  });
}
function seiteGlossar() {
  const liste = el('div', {}, glossarListe());
  return [el('h1', { text: L('Glossar') }), el('input', { type: 'search', style: 'margin-top:14px', placeholder: L('Im Glossar suchen'), 'aria-label': L('Im Glossar suchen'), value: suche, oninput: e => { suche = e.target.value; liste.replaceChildren(...glossarListe()); } }),
    liste, el('button', { klasse: 'neu', text: L('Neuer Glossareintrag'), onclick: () => glossarBlatt(null) })];
}
const SEITEN = { Quests: seiteQuests, Kalender: seiteKalender, Glossar: seiteGlossar };
let gezeichnet = '';
function zeichnen() {
  const s = $('seite'), oben = gezeichnet === seite ? s.scrollTop : 0;
  s.replaceChildren(...SEITEN[seite]()); s.scrollTop = oben; gezeichnet = seite;
  $('reiter').replaceChildren(...Object.keys(SEITEN).map(n => el('button', { text: { Quests: L('Quests'), Kalender: L('Kalender'), Glossar: L('Glossar') }[n], 'aria-current': n === seite ? 'page' : null, onclick: () => { seite = n; zeichnen(); } })));
}

// --- Bearbeiten ---
function blattAuf(titel, inhalt, speichern, loeschen) {
  const b = $('blatt');
  b.replaceChildren(el('div', { klasse: 'inhalt' }, el('h1', { text: titel }), inhalt),
    el('div', { klasse: 'fuss' }, loeschen && el('button', { klasse: 'knopf weg', text: L('Löschen'), onclick: loeschen }), el('button', { klasse: 'knopf', text: L('Abbrechen'), onclick: blattZu }), el('button', { klasse: 'knopf voll', text: L('Speichern'), onclick: speichern })));
  b.hidden = false; b.firstChild.scrollTop = 0;
}
function blattZu() { $('blatt').hidden = true; $('blatt').replaceChildren(); zeichnen(); }
window.zurueck = () => { if (!$('blatt').hidden) { blattZu(); return true; } if (seite !== 'Quests') { seite = 'Quests'; zeichnen(); return true; } return false; };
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
      .map(g => el('button', { text: g.titel, onclick: () => { feld.value = mehrere ? [...teile.slice(0, -1).map(t => t.trim()).filter(Boolean), g.titel].join(', ') : g.titel; zeige(); } })));
  };
  feld.addEventListener('input', zeige); feld.addEventListener('focus', zeige);
  return el('div', {}, feld, v);
}
function questBlatt(q, tag) {
  const alt = q || { titel: '', datum: tag, zeit: '', ort: '', wer: '', notiz: '', wiederholung: '', bis: '', bonus: false, abstand: 0, erledigtAm: '', erledigtTage: [] };
  // Bei laufenden Serien steht der nächste Tag da, nicht der Anfang.
  const start = Logik.istFest(alt) ? Logik.naechster(alt, heute) || alt.datum : alt.datum || '';
  const titel = el('input', { value: alt.titel, enterkeyhint: 'done' }), wann = el('input', { type: 'date', value: start }), zeit = el('input', { type: 'time', value: alt.zeit || '' });
  let artGewaehlt = false;
  const art = wahl([['aufgabe', L('Aufgabe')], ['termin', L('Termin')]], Logik.istTermin(alt) ? 'termin' : 'aufgabe', () => { artGewaehlt = true; artText(); });
  const artInfo = el('div', { klasse: 'leise', style: 'margin-top:6px' });
  const artText = () => { artInfo.textContent = art.wert === 'termin' ? L('Termin: gilt nur an seinem Tag') : L('Aufgabe: bleibt stehen bis zum Abhaken'); };
  const serie = el('select', {}, [['', L('Einmalig')], ['taeglich', L('Täglich')], ['werktags', L('Werktags')], ['woechentlich', L('Wöchentlich')], ['monatlich', L('Monatlich')], ['jaehrlich', L('Jährlich, z. B. Geburtstage')], ['nachErledigung', L('Ab dem Abhaken')]].map(([w, t]) => el('option', { value: w, text: t })));
  serie.value = alt.wiederholung || '';
  const abstand = el('input', { type: 'number', inputmode: 'numeric', min: 1, max: 999, value: Number(alt.abstand) || 1 }), bis = el('input', { type: 'date', value: alt.bis || '' });
  const abstandInfo = el('div', { klasse: 'leise', style: 'margin-top:6px' }), abstandFeld = el('div', {}, beschriftet(L('Abstand'), abstand), abstandInfo), bisFeld = beschriftet(L('Letzter Tag, freiwillig'), bis);
  const serieText = () => {
    abstandFeld.hidden = ['', 'werktags'].includes(serie.value); bisFeld.hidden = ['', 'nachErledigung'].includes(serie.value);
    abstandInfo.textContent = wiederholText({ wiederholung: serie.value, abstand: Math.max(1, Number(abstand.value) || 1) });
    if (!artGewaehlt && (alt.termin === null || alt.termin === undefined)) art.setze(zeit.value || serie.value === 'jaehrlich' ? 'termin' : 'aufgabe');
    artText();
  };
  for (const f of [serie, abstand, zeit]) f.addEventListener('input', serieText);
  const bonus = wahl([['nein', L('Normale Quest')], ['ja', L('Bonusquest')]], alt.bonus ? 'ja' : 'nein');
  const felder = Logik.questFelder(alt, Logik.felder(daten.glossar, daten.kategorien)).map(f => { const e = el('input', { value: Logik.feldwert(alt, f.schluessel) }); return { ...f, e, teil: beschriftet(anzeige(f.frage), mitVorschlag(e, f.kategorien, f.schluessel !== 'ort')) }; });
  const notiz = el('textarea', { rows: 4 }); notiz.value = (alt.notiz || '').replace(/\r/g, '');
  serieText();
  const speichern = () => {
    const name = titel.value.trim(); if (!name) { zeigeHinweis(L('Da fehlt noch, was zu tun ist.')); titel.focus(); return; }
    const n = Math.min(999, Math.max(1, Math.round(Number(abstand.value)) || 1));
    const ok = aendern(d => {
      let x = q && d.quests.find(y => y.id === q.id);
      if (!x) { x = { ...alt, id: q ? q.id : neueId() }; d.quests.push(x); }
      x.titel = name; x.zeit = zeit.value;
      const w = serie.value, neuerAbstand = w === '' || w === 'werktags' || (n === 1 && w !== 'nachErledigung') ? 0 : n;
      if (w !== (x.wiederholung || '') || neuerAbstand !== (Number(x.abstand) || 0)) Logik.setzeWiederholung(x, w, n, wann.value !== start || !q ? wann.value : '', heute);
      else if (wann.value !== start) { x.datum = wann.value; if (!x.wiederholung) x.erledigtAm = ''; }
      if (!x.datum && (x.zeit || x.wiederholung)) x.datum = heute;
      x.bis = ['', 'nachErledigung'].includes(w) ? '' : bis.value;
      Logik.setzeTermin(x, art.wert === 'termin'); x.bonus = bonus.wert === 'ja';
      for (const f of felder) if (f.e.value.trim() !== Logik.feldwert(alt, f.schluessel)) Logik.setzeFeld(x, f.schluessel, f.e.value.trim());
      if (notiz.value.trim() !== (alt.notiz || '').replace(/\r/g, '').trim()) x.notiz = notiz.value.trim().replace(/\n/g, '\r\n');
    });
    if (ok) blattZu();
  };
  const loeschen = q && (() => {
    let weg, stelle;
    if (!aendern(d => { stelle = d.quests.findIndex(y => y.id === q.id); if (stelle < 0) return; weg = JSON.parse(JSON.stringify(d.quests[stelle])); if (!weg.beendet && Logik.tageVon(weg).length) d.quests[stelle].beendet = true; else d.quests.splice(stelle, 1); })) return;
    blattZu();
    if (weg) zeigeHinweis(L('Gelöscht'), L('Rückgängig'), () => { aendern(d => { const i = d.quests.findIndex(y => y.id === weg.id); if (i >= 0) d.quests[i] = weg; else d.quests.splice(stelle, 0, weg); }); zeichnen(); });
  });
  blattAuf(q ? L('Quest') : L('Neue Quest'), el('div', {}, beschriftet(L('Titel'), titel), el('div', { klasse: 'paar' }, beschriftet(L('Wann'), wann), beschriftet(L('Uhrzeit'), zeit)), el('div', { klasse: 'feld' }, el('span', { text: L('Art') }), art, artInfo),
    beschriftet(L('Wiederholung'), serie), abstandFeld, bisFeld, felder.map(f => f.teil), beschriftet(L('Notizen'), notiz), el('div', { klasse: 'feld' }, bonus)), speichern, loeschen);
  if (!q) titel.focus();
}
function glossarBlatt(g) {
  const alt = g || { titel: '', kategorie: 'Besondere Personen', text: '', ort: '' };
  const titel = el('input', { value: alt.titel }), ort = el('input', { value: alt.ort || '' }), text = el('textarea', { rows: 6 }); text.value = (alt.text || '').replace(/\r/g, '');
  const alle = [...new Set([...Logik.kategorien(daten.glossar, daten.kategorien), 'Personen', 'Orte', 'Allgemein'])];
  const kategorie = el('select', {}, alle.map(k => el('option', { value: k, text: anzeige(k) })), el('option', { value: '+', text: L('Neue Kategorie …') })); kategorie.value = alt.kategorie;
  const neue = el('input'), neueFeld = beschriftet(L('Neue Kategorie'), neue); neueFeld.hidden = true;
  kategorie.addEventListener('input', () => { neueFeld.hidden = kategorie.value !== '+'; });
  const speichern = () => {
    const name = titel.value.trim(), k = kategorie.value === '+' ? kennung(neue.value.trim()) : kategorie.value;
    if (!name || !k) { zeigeHinweis(L('Der Name fehlt noch.')); (name ? neue : titel).focus(); return; }
    if (daten.glossar.some(x => x.titel.toLowerCase() === name.toLowerCase() && (!g || x.id !== g.id))) { zeigeHinweis(L('»{0}« gibt es schon.', name)); return; }
    const ok = aendern(d => {
      let x = g && d.glossar.find(y => y.id === g.id);
      if (!x) { x = { id: g ? g.id : neueId(), titel: name, kategorie: k, text: '', ort: '' }; d.glossar.push(x); }
      // Quests, die den alten Namen nennen, ziehen mit.
      if (x.titel !== name) for (const q of d.quests) { if (q.ort === x.titel) q.ort = name; if (q.wer) q.wer = q.wer.split(/(\s*[,;&]\s*)/).map(t => t === x.titel ? name : t).join(''); }
      x.titel = name; x.kategorie = k; x.ort = ort.value.trim();
      if (text.value.trim() !== (alt.text || '').replace(/\r/g, '').trim()) x.text = text.value.trim().replace(/\n/g, '\r\n');
    });
    if (ok) blattZu();
  };
  const loeschen = g && (() => {
    let weg, stelle;
    if (!aendern(d => { stelle = d.glossar.findIndex(y => y.id === g.id); if (stelle >= 0) weg = d.glossar.splice(stelle, 1)[0]; })) return;
    blattZu(); if (weg) zeigeHinweis(L('Gelöscht'), L('Rückgängig'), () => { aendern(d => { d.glossar.splice(stelle, 0, weg); }); zeichnen(); });
  });
  blattAuf(g ? L('Glossar') : L('Neuer Glossareintrag'), el('div', {}, beschriftet(L('Name'), titel), beschriftet(L('Kategorie'), kategorie), neueFeld, beschriftet(L('Adresse'), ort), beschriftet(L('Notizen'), text)), speichern, loeschen);
  if (!g) titel.focus();
}
if (window.Handy || window.TESTDATEN) neuerStand();
