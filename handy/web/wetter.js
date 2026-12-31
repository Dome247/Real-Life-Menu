// Wetter am Handy. Rechnet aus denselben Rohdaten dieselben Hinweise wie Wetter.ps1 am PC, Änderungen immer in beiden.
// rechne() liefert dieselbe Form wie Get-HandyWetter in Handyapp.ps1.
'use strict';
const Wetter = (() => {
  const EIS = [56, 57, 66, 67], SCHNEE = [71, 73, 75, 77, 85, 86], STUNDE = 3600000;
  // PowerShell rundet genau die Hälfte zur geraden Zahl.
  const rund = x => { const f = Math.floor(x), r = x - f; return r > .5 || (r === .5 && f % 2 !== 0) ? f + 1 : f; };
  const grad = t => `${rund(t) || 0}°`, tagVon = d => new Date(d.getFullYear(), d.getMonth(), d.getDate()), plusTage = (d, n) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + n, d.getHours()), fern = (a, b) => Math.round((tagVon(a) - tagVon(b)) / (24 * STUNDE)), wochentag = d => d.toLocaleDateString(kultur(), { weekday: 'long' });
  const zahl = x => Number(x) || 0, max = (l, f) => l.length ? Math.max(...l.map(f)) : 0, min = (l, f) => l.length ? Math.min(...l.map(f)) : 0;
  function lies(r) {
    if (!r.current || !r.hourly) throw new Error('Wetter');
    const c = r.current, h = r.hourly, d = r.daily, zeit = u => new Date(u * 1000);
    return {
      hoehe: zahl(r.elevation), jetzt: { temp: zahl(c.temperature_2m), gefuehlt: zahl(c.apparent_temperature), feuchte: rund(zahl(c.relative_humidity_2m)), regen: zahl(c.precipitation), wind: zahl(c.wind_speed_10m), boeen: zahl(c.wind_gusts_10m), code: c.weather_code | 0, hell: !!c.is_day },
      // Regen und Böen gelten für die Stunde VOR dem Zeitstempel, deshalb um eins versetzt.
      stunden: h.time.slice(0, -1).map((t, i) => ({ zeit: zeit(t), temp: zahl(h.temperature_2m[i]), gefuehlt: zahl(h.apparent_temperature[i]), uv: zahl(h.uv_index[i]), regen: zahl(h.precipitation[i + 1]), wahrsch: zahl(h.precipitation_probability[i + 1]), code: h.weather_code[i + 1] | 0, boeen: zahl(h.wind_gusts_10m[i + 1]) })),
      tage: d.time.map((t, i) => ({ tag: tagVon(zeit(t)), code: d.weather_code[i] | 0, max: zahl(d.temperature_2m_max[i]), min: zahl(d.temperature_2m_min[i]), regen: zahl(d.precipitation_sum[i]), schnee: zahl(d.snowfall_sum[i]), boeen: zahl(d.wind_gusts_10m_max[i]) }))
    };
  }
  function warnungen(r) {
    const s = sprache === 'de' ? 'de' : 'en';   // Den Deutschen Wetterdienst gibt es auf Deutsch und Englisch.
    return (r.alerts || []).filter(a => a.status === 'actual' && a.response_type !== 'allclear').map(a => {
      const ab = new Date(a.onset || a.effective), hoch = /oberhalb (?:von )?(\d+) m/i.exec(a.description_de || '');
      return { ereignis: a.event_de || '', name: String(a['event_' + s] || '').toLocaleLowerCase(kultur()).replace(/(^|[^\p{L}\p{N}'])(\p{L})/gu, (_, v, b) => v + b.toLocaleUpperCase(kultur())), ab, bis: a.expires ? new Date(a.expires) : new Date(+ab + 24 * STUNDE), stufe: a.severity === 'minor' ? 1 : a.severity === 'moderate' ? 2 : 3, ueber: hoch ? Number(hoch[1]) : 0 };
    });
  }
  function name(c, hell = true) {
    if (c === 0) return hell ? L('Sonnig') : L('Klar'); if (c === 1) return hell ? L('Meist sonnig') : L('Meist klar'); if (c === 2) return L('Teils bewölkt'); if (c === 3) return L('Bedeckt');
    if ([45, 48].includes(c)) return L('Nebel'); if ([51, 53, 55].includes(c)) return L('Nieselregen'); if (EIS.includes(c)) return L('Gefrierender Regen');
    if (c === 61) return L('Leichter Regen'); if (c === 63) return L('Regen'); if (c === 65) return L('Starker Regen'); if (c === 71) return L('Leichter Schneefall'); if ([73, 77].includes(c)) return L('Schneefall'); if (c === 75) return L('Starker Schneefall');
    if ([80, 81].includes(c)) return L('Regenschauer'); if (c === 82) return L('Starke Regenschauer'); if ([85, 86].includes(c)) return L('Schneeschauer'); if (c === 95) return L('Gewitter'); if ([96, 99].includes(c)) return L('Gewitter mit Hagel');
    return L('Wetter');
  }
  const bild = (c, hell = true) => c <= 1 ? hell ? '☀' : '☽' : c === 2 ? '⛅' : c <= 48 ? '☁' : c >= 95 ? '⚡' : SCHNEE.includes(c) ? '❄' : '☔';
  const boeenName = b => b >= 118 ? L('Orkanböen') : b >= 103 ? L('Orkanartige Böen') : b >= 89 ? L('Schwere Sturmböen') : b >= 65 ? L('Sturmböen') : L('Windböen'), boeenStufe = b => b >= 89 ? 3 : b >= 65 ? 2 : 1;
  const istNass = s => s.regen >= .5 || (s.regen >= .2 && s.wahrsch >= 40);
  const hinweis = (stufe, art, text, ab, tage = 1) => ({ stufe, art, text, ab, tage });

  // Was bringt der Rest des Tages? jetzt ist nur für heute gesetzt, dann zählt die Abweichung vom Wetter gerade eben.
  function tagesHinweise(st, vor, jetzt) {
    const aus = []; if (!st.length) return aus;
    const ende = +st[st.length - 1].zeit + STUNDE, ab = s => jetzt && s === st[0] ? L('in der nächsten Stunde') : L('ab etwa {0} Uhr', s.zeit.getHours());
    const eis = st.find(s => EIS.includes(s.code) && s.regen > 0); if (eis) aus.push(hinweis(3, 'eis', L('{0}Gefrierender Regen {1}, Glatteisgefahr', vor, ab(eis)), eis.zeit));
    const blitz = st.find(s => s.code >= 95); if (blitz) aus.push(hinweis(2, 'gewitter', L('{0}Gewitter möglich {1}', vor, ab(blitz)), blitz.zeit));
    // Regen: läuft er schon, zählt das Ende, sonst der Anfang des nächsten Regens. Kurze Pausen gehören dazu.
    const nass = jetzt && (jetzt.regen > 0 || jetzt.code >= 51) && st[0].regen >= .1; let start = 0; if (!nass) while (start < st.length && !istNass(st[start])) start++;
    if (start < st.length) {
      let letzte = start; for (let i = start; i < st.length && i <= letzte + 2; i++) if (st[i].regen >= .1) letzte = i;
      const teil = st.slice(start, letzte + 1), staerke = max(teil, s => s.regen), schnee = teil.filter(s => SCHNEE.includes(s.code)).length * 2 > teil.length;
      const was = schnee ? L('Schnee') : staerke >= 4 ? L('Kräftiger Regen') : staerke < .5 ? L('Leichter Regen') : L('Regen'), bis = new Date(+st[letzte].zeit + STUNDE), offen = +bis >= ende;
      let wann = nass ? offen ? L('hält heute an') : L('noch bis etwa {0} Uhr', bis.getHours()) : offen || (jetzt && start === 0) ? ab(st[start]) : L('etwa {0} bis {1} Uhr', st[start].zeit.getHours(), bis.getHours());
      if (!offen && st.some(s => s.zeit >= bis && istNass(s))) wann += L(', später wieder');
      aus.push(hinweis(staerke >= 4 || schnee ? 2 : 1, schnee ? 'schnee' : 'regen', `${vor}${was} ${wann}`, st[start].zeit));
    }
    const spitze = st.reduce((a, s) => s.boeen > a.boeen ? s : a);
    if (spitze.boeen >= 50 && (!jetzt || spitze.boeen >= 65 || spitze.boeen >= jetzt.boeen + 12)) { const erste = st.find(s => s.boeen >= Math.max(50, spitze.boeen * .85)); aus.push(hinweis(boeenStufe(spitze.boeen), 'wind', L('{0}{1} bis {2} km/h {3}', vor, boeenName(spitze.boeen), rund(spitze.boeen), ab(erste)), erste.zeit)); }
    const glatt = st.find((s, i) => s.temp <= 0 && st.slice(Math.max(0, i - 4), i + 1).reduce((a, x) => a + x.regen, 0) >= .5); if (glatt && !eis) aus.push(hinweis(2, 'eis', L('{0}Glätte möglich {1}', vor, ab(glatt)), glatt.zeit));
    if (jetzt) {
      const kalt = st.reduce((a, s) => s.temp < a.temp ? s : a), warm = st.reduce((a, s) => s.temp > a.temp ? s : a), frost = st.find(s => s.temp < 0);
      if (jetzt.temp - kalt.temp >= 8) aus.push(hinweis(jetzt.temp - kalt.temp >= 13 ? 2 : 1, 'temperatur', L('Kühlt bis {0} Uhr auf {1} ab', kalt.zeit.getHours(), grad(kalt.temp)), kalt.zeit));
      else if (frost && jetzt.temp > 1) aus.push(hinweis(1, 'temperatur', L('Frost {0}, bis {1}', ab(frost), grad(kalt.temp)), frost.zeit));
      if (warm.temp - jetzt.temp >= 8) aus.push(hinweis(1, 'waerme', L('Wird bis {0} Uhr {1} warm', warm.zeit.getHours(), grad(warm.temp)), warm.zeit));
    }
    const heiss = st.reduce((a, s) => s.gefuehlt > a.gefuehlt ? s : a); if (heiss.gefuehlt >= 32) aus.push(hinweis(2, 'hitze', L('{0}Hitze, gefühlt bis {1}', vor, grad(heiss.gefuehlt)), heiss.zeit));
    const sonne = st.reduce((a, s) => s.uv > a.uv ? s : a); if (sonne.uv >= 6) aus.push(hinweis(1, 'uv', L('{0}Starke Sonne, UV-Index {1}', vor, rund(sonne.uv)), sonne.zeit));
    return aus;
  }
  // Die nächsten Tage: nur, worauf man sich früh einstellen will. Je heftiger, desto früher.
  function ausblick(tage, heute) {
    const aus = [], basis = tage.find(t => +t.tag === +heute), kommend = tage.filter(t => t.tag > heute), weit = t => fern(t.tag, heute);
    const namen = l => l.map(t => weit(t) === 1 ? L('Morgen') : wochentag(t.tag)).join(', ') + (weit(l[0]) >= 4 ? L(' (noch unsicher)') : '');
    const melde = (l, art, feld, stufe, text) => { if (!l.length) return; const w = max(l, t => t[feld]); aus.push(hinweis(stufe(w), art, `${namen(l)}: ${text(w)}`, l[0].tag, l.length)); };
    // Je Windstärke ein eigener Hinweis, damit ein Sturm morgen nicht wie der Orkan am Sonntag klingt.
    const wind = new Map(); for (const t of kommend) if (t.boeen >= (weit(t) <= 3 ? 70 : 89)) { const n = boeenName(t.boeen); wind.set(n, [...(wind.get(n) || []), t]); }
    for (const l of wind.values()) melde(l, 'wind', 'boeen', boeenStufe, x => L('{0} bis {1} km/h', boeenName(x), rund(x)));
    const nah = kommend.filter(t => weit(t) <= 3), zwei = () => 2;
    melde(nah.filter(t => t.regen >= 25 && t.schnee < 5), 'regen', 'regen', zwei, x => L('Sehr viel Regen, bis {0} l/m²', rund(x)));
    melde(nah.filter(t => t.schnee >= 5), 'schnee', 'schnee', zwei, x => L('Viel Neuschnee, etwa {0} cm', rund(x)));
    melde(nah.filter(t => EIS.includes(t.code)), 'eis', 'code', zwei, () => L('Gefrierender Regen möglich, Glatteisgefahr'));
    melde(nah.filter(t => t.max >= 33), 'hitze', 'max', zwei, x => L('Hitze bis {0}', grad(x)));
    const frostig = nah.filter(t => t.min <= -10);
    if (frostig.length) aus.push(hinweis(2, 'temperatur', L('{0}: Strenger Frost bis {1}', namen(frostig), grad(min(frostig, t => t.min))), frostig[0].tag, frostig.length));
    else if (basis) { const w = kommend.find(t => weit(t) <= 2 && Math.abs(t.max - basis.max) >= 8); if (w) aus.push(hinweis(1, 'temperatur', L('{0}: {1}° {2} als heute, höchstens {3}', namen([w]), Math.abs(rund(w.max - basis.max)), w.max < basis.max ? L('kälter') : L('wärmer'), grad(w.max)), w.tag)); }
    return aus;
  }
  const zeitpunkt = (z, heute) => { const n = fern(z, heute); return L('{0} {1} Uhr', n === 0 ? L('heute') : n === 1 ? L('morgen') : wochentag(z), z.getHours()); };
  const ARTEN = [[/Gewitter/i, 'gewitter'], [/Böen|Sturm|Orkan/i, 'wind'], [/Schnee/i, 'schnee'], [/Glätte|Glatteis/i, 'eis'], [/Regen/i, 'regen'], [/Hitze/i, 'hitze'], [/Frost/i, 'temperatur']];
  // Alles zusammen, das Wichtigste zuerst.
  function hinweise(d, warn, jetzt) {
    const heute = tagVon(jetzt), morgen = plusTage(heute, 1); let amtlich = [];
    for (const w of warn) {
      if (w.bis <= jetzt || (w.ueber && d.hoehe < w.ueber)) continue;
      const art = (ARTEN.find(a => a[0].test(w.ereignis || w.name)) || [0, 'sonst'])[1], spaeter = w.ab > jetzt;
      const wann = (spaeter ? zeitpunkt(w.ab, heute) + ' ' : '') + L('bis {0}', +tagVon(w.bis) === +(spaeter ? tagVon(w.ab) : heute) ? L('{0} Uhr', w.bis.getHours()) : zeitpunkt(w.bis, heute));
      amtlich.push({ ...hinweis(w.stufe, art, L('Amtliche Warnung: {0}, {1}', w.name, wann), w.ab), bis: w.bis });
    }
    amtlich = amtlich.filter((a, i) => amtlich.findIndex(b => b.text === a.text) === i);
    let eigene = tagesHinweise(d.stunden.filter(s => +s.zeit > +jetzt - STUNDE && s.zeit < morgen), '', d.jetzt);
    if (jetzt.getHours() >= 18) eigene.push(...tagesHinweise(d.stunden.filter(s => +s.zeit >= +heute + 30 * STUNDE && +s.zeit < +heute + 46 * STUNDE), L('Morgen: '), null));   // Abends zählt schon der nächste Tag.
    eigene.push(...ausblick(d.tage, heute)); const gesehen = new Set();
    eigene = eigene.sort((a, b) => b.stufe - a.stufe || b.tage - a.tage).filter(h => {
      const k = `${h.art}|${+tagVon(h.ab)}`; if (gesehen.has(k)) return false; gesehen.add(k);
      // Regen bleibt immer stehen, sonst genügt die amtliche Warnung für denselben Tag.
      return !(h.art !== 'regen' && h.tage === 1 && amtlich.some(a => a.art === h.art && a.stufe >= h.stufe && tagVon(a.ab) <= tagVon(h.ab) && a.bis > h.ab));
    });
    return [...amtlich, ...eigene].sort((a, b) => b.stufe - a.stufe || a.ab - b.ab);
  }
  // Kleidung für die nächsten acht Stunden, nach gefühlter Temperatur
  function kleidung(d, jetzt) {
    const bald = d.stunden.filter(s => +s.zeit > +jetzt - STUNDE && +s.zeit < +jetzt + 8 * STUNDE), klassen = [L('T-Shirt'), L('dünner Pullover'), L('leichte Jacke'), L('warme Jacke'), L('Winterjacke'), L('Winterjacke, Mütze und Handschuhe')];
    const klasse = g => g >= 22 ? 0 : g >= 17 ? 1 : g >= 11 ? 2 : g >= 5 ? 3 : g >= -3 ? 4 : 5, nun = klasse(d.jetzt.gefuehlt), kalt = klasse(Math.min(d.jetzt.gefuehlt, min(bald, s => s.gefuehlt)));
    const teile = [kalt - nun >= 2 ? L('{0}, für später {1}', klassen[nun], klassen[kalt]) : klassen[kalt]], nass = bald.filter(istNass);
    if (nass.length || d.jetzt.regen > 0) teile.push(nass.filter(s => SCHNEE.includes(s.code)).length * 2 > nass.length ? L('feste Schuhe') : max(bald, s => s.boeen) >= 40 ? kalt >= 3 ? L('wasserdicht statt Schirm') : L('Regenjacke statt Schirm') : kalt >= 3 ? L('wasserdicht oder mit Schirm') : L('Regenjacke oder Schirm'));
    if (max(bald, s => s.uv) >= 6) teile.push(L('Sonnencreme'));
    const t = teile.join(', '); return t[0].toLocaleUpperCase(kultur()) + t.slice(1);
  }
  function rechne(roh, warnRoh, jetzt, zeit) {
    const d = lies(roh), j = d.jetzt, tag = t => `${t.getFullYear()}-${String(t.getMonth() + 1).padStart(2, '0')}-${String(t.getDate()).padStart(2, '0')}`;
    return {
      zeit, anziehen: kleidung(d, jetzt), jetzt: { bild: bild(j.code, j.hell), grad: grad(j.temp), text: L('{0}, gefühlt {1}', name(j.code, j.hell), grad(j.gefuehlt)), werte: L('Luftfeuchte {0} % · Wind {1} km/h', j.feuchte, rund(j.wind)) + (j.boeen >= j.wind + 10 ? L(', Böen {0}', rund(j.boeen)) : '') },
      hinweise: hinweise(d, warnRoh ? warnungen(warnRoh) : [], jetzt).slice(0, 5).map(h => ({ stufe: h.stufe, text: h.text })),
      tage: d.tage.map(t => ({ tag: tag(t.tag), bild: bild(t.code), grad: grad(t.max), text: L('{0}, nachts {1}', name(t.code), grad(t.min)), werte: L('Böen bis {0} km/h', rund(t.boeen)) + (t.regen >= .1 ? L(' · {0} l/m² Niederschlag', t.regen.toLocaleString(kultur(), { maximumFractionDigits: 1, useGrouping: false })) : '') }))
    };
  }
  return { rechne };
})();
