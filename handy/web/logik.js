// Regeln für Termine, Aufgaben und Wiederholungen. Gleich wie in questlib.ps1 am PC, Änderungen immer in beiden Dateien machen.
// Tage sind Texte wie "2027-01-31", dadurch lassen sie sich direkt vergleichen.
'use strict';
const Logik = (() => {
  const TAG = 86400000;
  const zahl = t => { const [j, m, d] = t.split('-').map(Number); return Date.UTC(j, m - 1, d); };
  const text = n => new Date(n).toISOString().slice(0, 10);
  const plus = (t, tage) => text(zahl(t) + tage * TAG);
  const abstandTage = (a, b) => Math.round((zahl(b) - zahl(a)) / TAG);
  const wochentag = t => new Date(zahl(t)).getUTCDay();
  const monatsTage = (j, m) => new Date(Date.UTC(j, m + 1, 0)).getUTCDate();
  const heute = () => { const d = new Date(); return text(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate())); };
  function plusMonate(t, n) {
    const [j, m, d] = t.split('-').map(Number), k = j * 12 + m - 1 + n, jahr = Math.floor(k / 12), monat = k - jahr * 12;
    return text(Date.UTC(jahr, monat, Math.min(d, monatsTage(jahr, monat))));
  }
  const monate = (a, b) => { const x = a.split('-').map(Number), y = b.split('-').map(Number); return (y[0] - x[0]) * 12 + y[1] - x[1]; };
  const tageVon = q => (Array.isArray(q.erledigtTage) ? q.erledigtTage : [q.erledigtTage]).filter(Boolean);

  const istTerminAuto = q => !!(q.zeit || q.wiederholung === 'jaehrlich');
  const istTermin = q => q.termin === true || q.termin === false ? q.termin : istTerminAuto(q);
  const setzeTermin = (q, an) => { q.termin = an !== istTerminAuto(q) ? an : null; };
  // Ein Ereignis über mehrere Tage am Stück, wie Test-Zeitraum am PC
  const istZeitraum = q => q.wiederholung === 'taeglich' && !(Number(q.abstand) > 1) && !!q.bis && istTermin(q);
  const istFest = q => !!(q.wiederholung && q.wiederholung !== 'nachErledigung');

  // Jährliches, dessen Datum wandert: "ostern+39", "advent-14" oder "5.2.0" (zweiter Sonntag im Mai). Wie Get-Regeltag am PC.
  function regelTag(regel, jahr) {
    let r = /^(0?[1-9]|1[0-2])\.([1-5])\.([0-6])$/.exec(regel || '');
    if (r) { const e = text(Date.UTC(jahr, r[1] - 1, 1)); return plus(e, (r[3] - wochentag(e) + 7) % 7 + 7 * (r[2] - 1)); }
    r = /^(ostern|advent)([+-]\d{1,3})?$/.exec(regel || ''); if (!r) return null;
    const tage = Number(r[2] || 0), g = Math.floor;
    if (r[1] === 'advent') { const t = `${jahr}-11-27`; return plus(t, (7 - wochentag(t)) % 7 + tage); }
    const a = jahr % 19, b = g(jahr / 100), c = jahr % 100, h = (19 * a + b - g(b / 4) - g((b - g((b + 8) / 25) + 1) / 3) + 15) % 30;
    const l = (32 + 2 * (b % 4) + 2 * g(c / 4) - h - c % 4) % 7, m = g((a + 11 * h + 22 * l) / 451), s = h + l - 7 * m + 114;
    return plus(text(Date.UTC(jahr, g(s / 31) - 1, s % 31 + 1)), tage);
  }
  // Gilt nur, solange das Startdatum selbst zur Regel passt. Wer den Tag von Hand ändert, bekommt ein festes Datum.
  const hatRegel = q => !!(q.regel && q.wiederholung === 'jaehrlich' && regelTag(q.regel, Number(q.datum.slice(0, 4))) === q.datum);
  function serieAmTag(q, tag) {
    if (tag < q.datum || (q.bis && tag > q.bis)) return false;
    const n = Math.max(1, Number(q.abstand) || 0), [j, m, d] = tag.split('-').map(Number);
    const imMonat = () => d === Math.min(Number(q.datum.slice(8)), monatsTage(j, m - 1));
    switch (q.wiederholung) {
      case 'taeglich': return abstandTage(q.datum, tag) % n === 0;
      case 'werktags': return ![0, 6].includes(wochentag(tag));
      case 'woechentlich': return abstandTage(q.datum, tag) % (7 * n) === 0;
      case 'monatlich': return monate(q.datum, tag) % n === 0 && imMonat();
      case 'jaehrlich': if (hatRegel(q)) return (j - Number(q.datum.slice(0, 4))) % n === 0 && tag === regelTag(q.regel, j); return monate(q.datum, tag) % (12 * n) === 0 && imMonat();
    }
    return false;
  }
  function naechster(q, ab) {
    const n = Math.max(1, Number(q.abstand) || 0); let tag = q.datum;
    if (q.datum < ab && hatRegel(q)) {
      const von = Number(q.datum.slice(0, 4)); let jahr = von + Math.floor((Number(ab.slice(0, 4)) - von) / n) * n;
      do { tag = regelTag(q.regel, jahr); jahr += n; } while (tag < ab);
    } else if (q.datum < ab) {
      if (q.wiederholung === 'taeglich' || q.wiederholung === 'woechentlich') {
        const s = n * (q.wiederholung === 'taeglich' ? 1 : 7); tag = plus(q.datum, Math.ceil(abstandTage(q.datum, ab) / s) * s);
      } else if (q.wiederholung === 'monatlich' || q.wiederholung === 'jaehrlich') {
        const s = n * (q.wiederholung === 'monatlich' ? 1 : 12); let i = Math.floor(monate(q.datum, ab) / s);
        do { tag = plusMonate(q.datum, i * s); i++; } while (tag < ab);
      }
    }
    if (q.wiederholung === 'werktags') { if (tag < ab) tag = ab; while ([0, 6].includes(wochentag(tag))) tag = plus(tag, 1); }
    return !q.bis || tag <= q.bis ? tag : null;
  }

  const BEREICHE = ['Termine', 'Aufgaben', 'Bonusquests'];
  // Was steht an einem Tag? Offene Aufgaben von früher stehen heute.
  function tagesQuests(quests, t, h) {
    const treffer = [];
    quests.forEach((q, nr) => {
      if (q.beendet) return;
      const art = istTermin(q) ? 'Termine' : 'Aufgaben', offenHeute = t === h && (q.datum || '') <= h;
      let fertig = false, bereich = null;
      if (q.wiederholung === 'nachErledigung') {
        if (offenHeute || (q.datum === t && t > h)) bereich = art;
        else if (tageVon(q).includes(t)) { fertig = true; bereich = art; }
      } else if (q.wiederholung) {
        fertig = tageVon(q).includes(t);
        if (fertig || serieAmTag(q, t)) bereich = art;
      } else if (q.erledigtAm) {
        const zeigen = (q.datum || '') > q.erledigtAm ? q.datum : q.erledigtAm;
        if (zeigen === t) { fertig = true; bereich = art; }
      } else if (!q.datum) return;
      else if (art === 'Termine') { if (q.datum === t) bereich = art; }
      else if (offenHeute || (q.datum === t && t > h)) bereich = art;
      if (q.bonus && bereich) bereich = 'Bonusquests';
      if (bereich) treffer.push({ quest: q, bereich, fertig, nr });
    });
    const vergleich = (a, b) => a < b ? -1 : a > b ? 1 : 0;
    return treffer.sort((a, b) => BEREICHE.indexOf(a.bereich) - BEREICHE.indexOf(b.bereich) || vergleich(a.quest.zeit || '', b.quest.zeit || '') || a.fertig - b.fertig || a.nr - b.nr);
  }

  function setzeFertig(q, fertig, tag, h) {
    if (q.wiederholung) {
      if (fertig && q.wiederholung === 'nachErledigung' && tag > h && q.datum <= h) tag = h;
      const tage = tageVon(q).filter(t => t !== tag);
      if (fertig) tage.push(tag);
      q.erledigtTage = tage;
      if (q.wiederholung === 'nachErledigung') q.datum = fertig ? plus(tag, Math.max(1, Number(q.abstand) || 0)) : tag;
    } else {
      q.erledigtAm = !fertig ? '' : q.datum && istTermin(q) && q.datum < h ? q.datum : h;
    }
  }
  function setzeWiederholung(q, art, abstand, ab, h) {
    if (art === '' || art === 'werktags' || (abstand === 1 && art !== 'nachErledigung')) abstand = 0;
    if (q.erledigtAm) { q.erledigtTage = tageVon(q).filter(t => t !== q.erledigtAm).concat(q.erledigtAm); q.erledigtAm = ''; }
    if (ab) q.datum = ab;
    else if (!q.datum) q.datum = h;
    else if (istFest(q) && q.datum < h) {
      if (art === '' || art === 'nachErledigung') q.datum = h;
      else if (abstand !== (Number(q.abstand) || 0)) { const n = naechster(q, h); if (n) q.datum = n; }
    }
    q.wiederholung = art; q.abstand = abstand;
    if (!art) q.bis = '';
  }

  // Nächster Tag, Ausblick und Rubrik im Questbuch, wie Get-NaechsterTag bis Get-Gruppe und Get-Chronik am PC
  const naechsterTag = (q, h) => !q.datum ? null : !istFest(q) ? q.datum : naechster(q, tageVon(q).includes(h) ? plus(h, 1) : h);
  const imAusblick = (q, tag) => istZeitraum(q) ? q.datum === tag : !q.wiederholung || q.wiederholung === 'jaehrlich' || (['woechentlich', 'monatlich'].includes(q.wiederholung) && q.abstand > 1);
  const GRUPPEN = ['Aktive Quests', 'Demnächst', 'Geplant', 'Bonusquests', 'Wiederkehrend', 'Notizbuch', 'Vergangene Termine'];
  function gruppe(q, h) {
    if (q.erledigtAm || q.beendet) return 'Erledigt';
    if (!q.datum) return 'Notizbuch';
    const tag = naechsterTag(q, h);
    if (!tag || (tag < h && !q.wiederholung && istTermin(q))) return 'Vergangene Termine';
    if (q.bonus) return 'Bonusquests';
    if (tag <= h) return 'Aktive Quests';
    if (tag <= plus(h, 14) && imAusblick(q, tag)) return 'Demnächst';
    return !q.wiederholung || istZeitraum(q) ? 'Geplant' : 'Wiederkehrend';
  }
  const chronik = quests => quests.flatMap(q => [...new Set(tageVon(q).concat(q.erledigtAm || []))].map(tag => ({ tag, quest: q })))
    .sort((a, b) => a.tag < b.tag ? 1 : a.tag > b.tag ? -1 : (a.quest.zeit || '').localeCompare(b.quest.zeit || '') || a.quest.titel.localeCompare(b.quest.titel));

  // --- Zeitmessung, wie Get-Zeitteile, Set-Zeit und Get-Zeitstatistik am PC ---
  const jetztSek = () => Math.floor(Date.now() / 1000);
  function zeitTeile(z, bis) {
    const summe = new Map(); for (const t of [].concat(z.teile || [])) if (t) summe.set(t.tag, (summe.get(t.tag) || 0) + Number(t.sek));
    if (z.stand === 'laeuft') for (let von = Number(z.seit); von < bis;) {
      const d = new Date(von * 1000), ende = Math.min(bis, Math.floor(new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1) / 1000)), k = text(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
      summe.set(k, (summe.get(k) || 0) + ende - von); von = ende;
    }
    return [...summe].map(([tag, sek]) => ({ tag, sek }));
  }
  const zeitSumme = (z, bis) => zeitTeile(z, bis).reduce((s, t) => s + t.sek, 0);
  const offeneZeit = (zl, quest) => zl.find(z => z.quest === quest && z.stand !== 'fertig');
  const setzeStand = (z, stand, jetzt) => { z.teile = zeitTeile(z, jetzt); z.seit = stand === 'laeuft' ? jetzt : 0; z.stand = stand; z.geaendert = jetzt; };
  // was: start (auch weitermachen), pause, ende, abbruch (die Messung zählt nicht)
  function setzeZeit(zl, q, was, neueId, jetzt = jetztSek()) {
    let z = offeneZeit(zl, q.id);
    if (was === 'start') {
      if (z && z.stand === 'laeuft') return;
      for (const x of zl) if (x.stand === 'laeuft') setzeStand(x, 'pause', jetzt);
      if (!z) { z = { id: neueId(), quest: q.id, titel: q.titel, stand: 'pause', seit: 0, teile: [], geaendert: 0 }; zl.push(z); }
      setzeStand(z, 'laeuft', jetzt);
    } else if (!z) return;
    else if (was === 'abbruch') zl.splice(zl.indexOf(z), 1);
    else if (was === 'ende') { z.titel = q.titel; setzeStand(z, 'fertig', jetzt); }
    else if (z.stand === 'laeuft') setzeStand(z, 'pause', jetzt);
  }
  function zeitTag(z, q, h) {
    if (!z || !istFest(q) || serieAmTag(q, h)) return h;
    const erster = zeitTeile(z, jetztSek())[0]; return erster && serieAmTag(q, erster.tag) ? erster.tag : h;
  }
  function beendeZeit(zl, q, h, neueId) { const t = zeitTag(offeneZeit(zl, q.id), q, h); setzeZeit(zl, q, 'ende', neueId); setzeFertig(q, true, t, h); }
  // Wer eine Quest anderswo abhakt oder löscht, beendet damit auch ihre Messung.
  const erledigtZahl = q => q ? tageVon(q).length + (q.erledigtAm ? 1 : 0) : 0;
  const zeitWache = (quests, zl) => { const w = {}; for (const z of zl) if (z.stand !== 'fertig') w[z.quest] = erledigtZahl(quests.find(q => q.id === z.quest)); return w; };
  function schliesseZeiten(quests, zl, wache) {
    for (const z of zl) if (z.stand !== 'fertig') { const q = quests.find(x => x.id === z.quest); if (!q || q.beendet || (z.quest in wache && erledigtZahl(q) > wache[z.quest])) setzeStand(z, 'fertig', jetztSek()); }
  }
  function zeitStatistik(zl, quests, von, bis, jetzt = jetztSek()) {
    const namen = new Map(quests.map(q => [q.id, q.titel])), je = new Map(), tage = {}; let summe = 0;
    for (const z of zl) {
      const titel = (namen.get(z.quest) || z.titel || '').trim(), alle = zeitTeile(z, jetzt), drin = alle.filter(t => t.tag >= von && t.tag <= bis); if (!drin.length) continue;
      const k = titel.toLowerCase(); if (!je.has(k)) je.set(k, { titel, quest: '', sek: 0, anteil: 0, male: 0, dauer: 0, schnitt: 0 });
      const e = je.get(k); e.quest = z.quest; for (const t of drin) { e.sek += t.sek; summe += t.sek; tage[t.tag] = (tage[t.tag] || 0) + t.sek; }
      if (z.stand === 'fertig') { e.male++; for (const t of alle) e.dauer += t.sek; }
    }
    for (const e of je.values()) { if (summe) e.anteil = e.sek / summe; if (e.male) e.schnitt = Math.floor(e.dauer / e.male + .5); }
    return { summe, tage, liste: [...je.values()].sort((a, b) => b.sek - a.sek || a.titel.localeCompare(b.titel)) };
  }

  // --- Gourmet-Event, wie Gourmet.ps1 und Gourmetspiel.ps1 am PC ---
  const ESSGRUPPEN = ['Gemüse', 'Salate', 'Obst', 'Kräuter', 'Weiteres'];
  const liste = x => [].concat(x === null || x === undefined ? [] : x).map(Number);
  function saison(essen, monat) {
    const aus = [];
    for (const l of essen) {
      const f = liste(l.frisch), art = f.includes(monat) ? 'frisch' : liste(l.lager).includes(monat) ? 'lager' : ''; if (!art) continue;
      aus.push({ ...l, art, neu: art === 'frisch' && !f.includes((monat + 10) % 12 + 1), letzter: art === 'frisch' && !f.includes(monat % 12 + 1) });
    }
    return aus;
  }
  const monatGegessen = (gegessen, monat) => [...new Set(gegessen.filter(e => e.tag.startsWith(monat + '-')).map(e => e.name))];
  // Frisch 10, letzte Gelegenheit 15, aus dem Lager 5. Zum allerersten Mal gegessen gibt 5 dazu.
  const essPunkte = (l, gegessen) => (l.art === 'lager' ? 5 : l.letzter ? 15 : 10) + (gegessen.some(e => e.name === l.name) ? 0 : 5);
  const eintragspunkte = e => e.punkte === null || e.punkte === undefined ? 10 : Number(e.punkte);
  const punktestand = gegessen => gegessen.reduce((s, e) => s + eintragspunkte(e), 0);
  function stufe(punkte) { let n = 1; while (punkte >= 25 * (n + 1) * n) n++; return { nr: n, von: 25 * n * (n - 1), bis: 25 * (n + 1) * n }; }
  const MEDAILLEN = [.25, .6, 1], medaillenziel = (i, anzahl) => Math.ceil(Number((MEDAILLEN[i] * anzahl).toFixed(6)));
  const medaille = (fertig, anzahl) => anzahl ? MEDAILLEN.filter((m, i) => fertig >= medaillenziel(i, anzahl)).length : 0;
  function setzeGegessen(gegessen, name, an, tag, punkte) {
    const da = gegessen.filter(e => e.name === name && e.tag.startsWith(tag.slice(0, 8)));
    if (an) { if (!da.length) gegessen.push({ name, tag, punkte }); } else for (const e of da) gegessen.splice(gegessen.indexOf(e), 1);
  }

  // --- Felder und Kategorien ---
  const FRAGEN = { 'Besondere Orte': 'Wo', 'Besondere Personen': 'Wer', 'Orte': 'Wo', 'Personen': 'Wer', 'Allgemein': '' };
  const gleich = (a, b) => a.toLowerCase() === b.toLowerCase();
  // Kategorien sind verschachtelt, "ober" nennt die darüber. Das Feld in Quests gehört der obersten.
  const ober = (kategorie, kl) => { const k = kl.find(x => gleich(x.name, kategorie)); return k && k.ober && !gleich(k.ober, k.name) ? k.ober : ''; };
  function oberste(kategorie, kl) { const da = [kategorie.toLowerCase()]; for (let o; (o = ober(kategorie, kl)) && !da.includes(o.toLowerCase());) { da.push(o.toLowerCase()); kategorie = o; } return kategorie; }
  function teilbaum(kategorie, kl) { const da = [kategorie]; for (let i = 0; i < da.length; i++) for (const k of kl) if (k.ober && gleich(k.ober, da[i]) && !da.some(n => gleich(n, k.name))) da.push(k.name); return da; }
  function kategoriebaum(gl, kl, name = n => n) {
    const alle = kategorien(gl, kl), unter = new Map(), aus = [];
    for (const n of alle) { let o = ober(n, kl).toLowerCase(); if (o && teilbaum(n, kl).some(x => x.toLowerCase() === o)) o = ''; if (!unter.has(o)) unter.set(o, []); unter.get(o).push(n); }
    const rein = (n, tiefe, o) => { aus.push({ name: n, tiefe, ober: o }); for (const k of (unter.get(n.toLowerCase()) || []).sort((a, b) => name(a).localeCompare(name(b)))) rein(k, tiefe + 1, n); };
    for (const n of unter.get('') || []) rein(n, 0, '');
    return aus;
  }
  function frage(kategorie, kl) {
    kategorie = oberste(kategorie, kl);
    const k = kl.find(x => gleich(x.name, kategorie));
    return k ? k.frage || '' : kategorie in FRAGEN ? FRAGEN[kategorie] : kategorie;
  }
  const schluessel = (f, kl) => !f ? '' : gleich(f, frage('Besondere Orte', kl)) ? 'ort' : gleich(f, frage('Besondere Personen', kl)) ? 'wer' : f;
  function kategorien(gl, kl) {
    const fest = ['Besondere Orte', 'Besondere Personen'];
    const rest = [...new Set([...gl.map(g => g.kategorie), ...kl.flatMap(k => [k.name, k.ober])].filter(n => n && !fest.includes(n)))];
    return fest.concat(rest.sort((a, b) => a.localeCompare(b)));
  }
  function felder(gl, kl) {
    const alle = new Map();
    for (const n of kategorien(gl, kl)) {
      const f = frage(n, kl); if (!f) continue;
      const s = schluessel(f, kl);
      if (!alle.has(s)) alle.set(s, { schluessel: s, frage: f, kategorien: [] });
      alle.get(s).kategorien.push(n);
    }
    return [...alle.values()];
  }
  const feldwert = (q, s) => (s === 'ort' || s === 'wer' ? q[s] : q.angaben && q.angaben[s]) || '';
  function setzeFeld(q, s, wert) {
    if (s === 'ort' || s === 'wer') { q[s] = wert; return; }
    if (!q.angaben) { if (!wert) return; q.angaben = {}; }
    if (wert) q.angaben[s] = wert; else delete q.angaben[s];
  }
  function questFelder(q, alle) {
    const wahl = Array.isArray(q.zeigen) ? q.zeigen : typeof q.zeigen === 'string' ? [q.zeigen] : ['ort', 'wer'];
    const da = alle.filter(f => wahl.includes(f.schluessel) || feldwert(q, f.schluessel));
    for (const n of Object.keys(q.angaben || {})) if (q.angaben[n] && !alle.some(f => f.schluessel === n)) da.push({ schluessel: n, frage: n, kategorien: [] });
    return da;
  }

  // --- Verknüpfungen, wie Test-Bezug, Test-Nennung, Rename-Bezug, Get-GlossarRang und Get-Aktuelle ---
  let und = 'und'; const setzeUnd = w => { und = w || 'und'; };
  const ohneDoppelte = l => l.map(x => x.trim()).filter((x, i, a) => x && a.findIndex(y => gleich(x, y)) === i);
  const namen = wer => ohneDoppelte((wer || '').split(new RegExp('\\s*[,;&、，；]\\s*|\\s+' + und + '\\s+', 'iu')));
  const werte = (s, t) => s === 'wer' ? namen(t) : ohneDoppelte(s === 'ort' ? [t || ''] : (t || '').split(/[,;]/));
  const ZUHAUSE = ['hause', 'zuhause', 'daheim', 'mir', 'home', 'athome', 'maison', 'àlamaison', 'chezmoi', 'casa', 'encasa', 'acasa', 'dom', 'wdomu', 'дом', 'дома', '家', '在家', '家里'];
  function ortskennung(t) {
    t = t.trim().toLowerCase().replace(/^(?:nach|zu|zum|zur|bei|beim|im|in|am|an)\s+/, '').replace(/^(?:meinem|mein|meiner|meine|der|dem|den)\s+/, '').replace(/[^\p{L}\p{N}\p{Mn}\p{Pc}]/gu, '');
    return ZUHAUSE.includes(t) ? 'zuhause' : t;
  }
  const angabenNamen = q => Object.keys(q.angaben || {}).filter(n => q.angaben[n]);
  const bezug = (q, titel) => !!q.ort && ortskennung(q.ort) === ortskennung(titel) || namen(q.wer).some(n => gleich(n, titel)) || angabenNamen(q).some(n => werte(n, q.angaben[n]).some(w => gleich(w, titel)));
  const muster = new Map();
  function nennt(q, titel) {
    if (bezug(q, titel)) return true;
    const cjk = /[\u4E00-\u9FFF]/.test(titel); if (titel.length <= 2 && !cjk) return false;
    if (!muster.has(titel)) { const t = titel.replace(/[.*+?^${}()|[\]\\\/]/g, '\\$&'); muster.set(titel, new RegExp(cjk ? t : `(?<![\\p{L}\\p{N}_])${t}(?![\\p{L}\\p{N}_])`, 'iu')); }
    return muster.get(titel).test(q.titel);
  }
  function benenneUm(quests, neu, alt) {
    if (neu === alt) return;
    for (const q of quests) {
      if (!bezug(q, alt)) continue;
      if (q.ort && ortskennung(q.ort) === ortskennung(alt)) q.ort = neu;
      for (const s of ['wer', ...angabenNamen(q)]) { const w = werte(s, feldwert(q, s)); if (w.some(x => gleich(x, alt))) setzeFeld(q, s, w.map(x => gleich(x, alt) ? neu : x).join(', ')); }
    }
  }
  // Neue Namen kommen von selbst ins Glossar, wie Add-FeldEintraege
  function feldEintraege(gl, kl, q, neueId) {
    for (const f of felder(gl, kl)) if (f.schluessel !== 'ort') for (const n of werte(f.schluessel, feldwert(q, f.schluessel))) if (!gl.some(g => gleich(g.titel, n))) gl.push({ id: neueId(), titel: n, kategorie: f.kategorien[0], text: '', ort: '' });
  }
  // Zuerst Einträge, die in den nächsten 14 Tagen in einer Quest vorkommen, dann kürzlich Geändertes
  function glossarRang(gl, quests, h) {
    const bald = quests.filter(q => !q.beendet && !q.erledigtAm && q.datum).map(q => ({ quest: q, tag: istFest(q) ? naechster(q, tageVon(q).includes(h) ? plus(h, 1) : h) : q.datum >= h ? q.datum : !q.wiederholung && istTermin(q) ? null : h }))
      .filter(e => e.tag && abstandTage(h, e.tag) <= 14).sort((a, b) => a.tag < b.tag ? -1 : a.tag > b.tag ? 1 : (a.quest.zeit || '') < (b.quest.zeit || '') ? -1 : (a.quest.zeit || '') > (b.quest.zeit || '') ? 1 : 0);
    const rang = new Map();
    for (const g of gl) {
      const e = bald.find(x => nennt(x.quest, g.titel));
      if (e) rang.set(g.id, { rang: abstandTage(h, e.tag), tag: e.tag, quest: e.quest });
      else if (g.stand && g.quelle !== 'google') { const alter = Math.max(0, abstandTage(g.stand, h)); if (alter <= 14) rang.set(g.id, { rang: 20 + alter }); }
    }
    return rang;
  }
  // Bis zu 6 wichtige Einträge und 2 andere, die jeden Tag wechseln
  function aktuelle(gl, rang, h) {
    if (gl.length < 8) return [];
    const nachTitel = (a, b) => a.titel.localeCompare(b.titel), aus = gl.filter(g => rang.has(g.id)).sort((a, b) => rang.get(a.id).rang - rang.get(b.id).rang || nachTitel(a, b)).slice(0, 6);
    const rest = gl.filter(g => !rang.has(g.id)).sort(nachTitel), start = 2 * abstandTage('2020-01-01', h);
    return rest.length ? aus.concat([...new Set([start % rest.length, (start + 1) % rest.length])].map(i => rest[i])) : aus;
  }

  // --- Symbole ---
  const suchform = t => ' ' + t.toLowerCase().replace(/ä/g, 'ae').replace(/ö/g, 'oe').replace(/ü/g, 'ue').replace(/ß/g, 'ss').replace(/ł/g, 'l').normalize('NFD').replace(/\p{Mn}/gu, '').replace(/[^\p{L}\p{Nd}]+/gu, ' ').trim() + ' ';
  const schriftzeichen = t => /[\u4E00-\u9FFF]/.test(t);
  function findeSymbol(titel, listen) {
    const t = suchform(titel); let bester = '', laenge = 0;
    for (const liste of listen) {
      for (const name of Object.keys(liste)) for (const wort of liste[name]) {
        const w = wort.replace(/^=+/, '');
        const da = schriftzeichen(w) ? t.includes(w) : wort[0] === '=' ? t.includes(` ${w} `) : w.length < 7 ? t.includes(' ' + w) : t.includes(w);
        if (da && w.length > laenge) { bester = name; laenge = w.length; }
      }
      if (bester) break;
    }
    return bester;
  }
  return { heute, regelTag, plus, plusMonate, wochentag, monatsTage, abstandTage, istTermin, istTerminAuto, setzeTermin, istFest, istZeitraum, naechsterTag, imAusblick, serieAmTag, naechster, tagesQuests, setzeFertig, setzeWiederholung, tageVon, gruppe, chronik, GRUPPEN,
    jetztSek, zeitSumme, zeitTeile, offeneZeit, setzeZeit, beendeZeit, zeitWache, schliesseZeiten, zeitStatistik,
    ESSGRUPPEN, saison, monatGegessen, essPunkte, eintragspunkte, punktestand, stufe, medaillenziel, medaille, setzeGegessen,
    kategorien, ober, teilbaum, kategoriebaum, felder, feldwert, setzeFeld, questFelder, setzeUnd, namen, ortskennung, bezug, nennt, benenneUm, feldEintraege, glossarRang, aktuelle, schluessel, frage, suchform, findeSymbol, BEREICHE };
})();
