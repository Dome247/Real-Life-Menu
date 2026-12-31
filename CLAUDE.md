# Real Life Menu

Die App heißt überall sichtbar „Real Life Menu“, wo wenig Platz ist „RL Menu“ (Leiste, App auf dem Handy), abgekürzt RLM. `Questleiste` steht nur noch in internen Namen (Ordner, `Questleiste.ps1`, `Questleiste-Daten`, Paket `org.questleiste.handy`): nie umbenennen, sonst verlieren bestehende Geräte ihre Daten oder die Aktualisierung.
Das Symbol ist das Zauberbuch in Pixelart: `zeichen.ico` und `zeichen.png` am PC, `handy\res\drawable-xxxhdpi\buch.png` am Handy, immer dasselbe Bild.

Desktop-Aufgabenliste im Stil einer Questleiste. Der Nutzer erzählt (oft diktiert, auf Deutsch), was ansteht;
Claude trägt es über `quest.ps1` ein. Das Fenster (`Questleiste.ps1`) zeigt Änderungen nach etwa 2 Sekunden.

## So eintragen

Persönliche Daten liegen in `~\Questleiste-Daten`, nie im Repo. Keine echten Quests, Namen oder Orte des Nutzers in Code, Beispiele oder Commits übernehmen.

`quests.json` nie von Hand bearbeiten, immer den Befehl nutzen (er sperrt und sichert die Datei):

```powershell
& "$HOME\Questleiste\quest.ps1" liste
& "$HOME\Questleiste\quest.ps1" neu -Titel 'Zahnarzt' -Datum 2027-01-04 -Zeit 14:30 -Ort 'Praxis Müller' -Notiz 'Karte mitnehmen'
& "$HOME\Questleiste\quest.ps1" neu -Titel 'Müll raus' -Datum 2027-01-05 -Wiederholung woechentlich
& "$HOME\Questleiste\quest.ps1" aendern -Id abc123 -Datum 2027-01-06 -Zeit 09:00
& "$HOME\Questleiste\quest.ps1" fertig -Id abc123
& "$HOME\Questleiste\quest.ps1" loeschen -Id abc123
& "$HOME\Questleiste\quest.ps1" glossar -Titel 'Lisa' -Kategorie Personen -Notiz 'Verträgt keine Erdnüsse'
```

- Wiederholung: `taeglich`, `werktags`, `woechentlich`, `monatlich`, `jaehrlich` (Geburtstage); Ende mit `-Bis`.
  Mit `-Abstand 3` nur jedes dritte Mal ab `-Datum`: `woechentlich -Abstand 3` heißt alle 3 Wochen.
  `nachErledigung` mit `-Abstand 3`: kommt 3 Tage nach dem Abhaken wieder. `chronik` zeigt alles Erledigte.
- Mehrere Tage am Stück (Urlaub, Ausflug): `-Datum <erster Tag> -Wiederholung taeglich -Bis <letzter Tag> -Termin`. Das gilt als Zeitraum (`Test-Zeitraum`) und steht unter „Geplant“.
- Bonusquests (Freiwilliges, Belohnungen) mit `-Bonus`; sie haben eine eigene Rubrik und zählen nicht im Fortschritt.
- Jährliches mit wanderndem Datum: `-Wiederholung jaehrlich -Regel ostern+39` (Tage ab Ostersonntag), `advent-14` (Tage ab dem ersten Advent), `5.2.0` (zweiter Sonntag im Mai). `-Datum` muss dazu passen. Gerechnet wird mit `Get-Regeltag` in `questlib.ps1` und `regelTag` in `logik.js`, Änderungen immer in beiden.
- `-Feiertag` setzt den goldenen Stern für gesetzliche Feiertage (immer ein Termin).
- Ohne `-Datum` landet die Aufgabe im Notizbuch (langfristig, nicht aktiv). Längere Notizen kommen in `-Notiz`.
- Zeitmessung: `start -Id`, `pause -Id`, `abbruch -Id`, `fertig -Id` beendet und hakt ab, `zeiten` zeigt die Übersicht.
- `glossar` mit Titel legt einen Eintrag an oder ergänzt ihn, ohne Titel zeigt es alle. Wissen gehört ins Glossar, Aufgaben sind Quests.
- `-Ort` füllt die Minimap: nur echte Orte, Adressen, Gebiete oder der Name eines besonderen Orts aus dem Glossar.
- Besonderer Ort: `glossar -Titel 'Zuhause' -Kategorie 'Besondere Orte' -Ort 'Lindenstraße 5, Lüneburg'`.
- Eigene Bewertung: `glossar -Titel 'Café Sonne' -Kategorie 'Orte' -Ort 'Marktplatz 3, Lüneburg' -Sterne 4 -Notiz 'Guter Kuchen'`.
- `-Wer 'Lisa, Jonas'` nennt beteiligte Personen; neue kommen von selbst ins Glossar unter „Besondere Personen“.
- Eigene Kategorie als Feld: `glossar -Kategorie 'Werkzeug' -Frage 'Womit'`, danach bei Quests `-Feld Womit -Wert 'Bohrer, Leiter'`.
- Unterkategorie: `glossar -Kategorie 'Restaurants' -Ober 'Orte'`, mit `-Ober ''` wieder eigenständig. Einträge bekommen einfach die Unterkategorie: `-Kategorie 'Restaurants'`.
- Gourmet-Event: `gegessen -Titel 'Grünkohl'` hakt ein Lebensmittel für diesen Monat ab, ohne Titel zeigt es alles.
- Vor dem Eintragen das heutige Datum prüfen und `liste` ansehen, um Doppeltes zu vermeiden.
- Aus einer Erzählung jede Aufgabe einzeln eintragen, kurze Titel. Uhrzeiten nicht erfinden.
  Ist bei einem Termin Tag oder Uhrzeit unklar, das Klare eintragen und kurz nachfragen.
- Danach knapp auflisten, was eingetragen wurde.

## Verhalten

Quest-Symbole: `symbole\<name>.jpg`, 160 x 160, gleicher Grund, Stichworte in `symbole\stichworte.json`. Logos über ChatGPT laufen über `Start-Zeichnung` in `Questbild.ps1`. Das Fenster zum Ändern mit Vorschlägen steht in `Bildauswahl.ps1`; Namen von Personen gehen dabei nie an ChatGPT (`Get-Bildthema`).

Bilder fürs Gourmet-Event: `saison\bilder\<name>.jpg`, 200 x 200, Grund `#180F0C`. Der Dateiname ist der Name in Kleinbuchstaben ohne Umlaute.

Die App soll veröffentlicht werden: Nichts auf einen Nutzer, Ort oder ein Land festlegen. Was sich unterscheiden kann, wird im Fenster eingestellt.
Noch in Entwicklung: Die sichtbare Version bleibt unter 1 (0.15, 0.16 …), bis der Nutzer die App für fertig erklärt. Verglichen wird nur `versionCode`, der steigt immer weiter. Zur fertigen Version gehört auch ein englisches README.
Lizenz: PolyForm Noncommercial (seit 0.22, davor MIT). Geld verdienen dürfen andere nur nach Absprache mit dem Nutzer. Fremder Code oder fremde Bilder dürfen nur dazu, wenn ihre Lizenz das erlaubt.
Aufteilung: Das Handy kann alles, was man im Alltag schnell nebenbei macht. Was mehr Aufwand oder Nachschlagen braucht, gibt es nur am PC, zum Beispiel eigene Lebensmittel. Das Ergebnis kommt beim Abgleich trotzdem aufs Handy.
Anfragen an die KI laufen alle über `Start-KiLauf` in `Ki.ps1`. Es gibt drei Anbieter (Claude, ChatGPT, DeepSeek), Neues muss mit allen gehen.
Texte im Fenster nennen den gewählten Anbieter (`Get-KiName`). Schlüssel nie anzeigen, protokollieren oder ins Repo legen.

Gesprochene Befehle deutet die gewählte KI ohne Werkzeuge nach `sprachbefehl.txt`; ausgeführt werden sie in `Sprachbefehl.ps1`.
Neue Aktionen müssen in beiden Dateien und im JSON-Schema stehen.

Jeder Text im Fenster läuft über `L 'deutscher Text' werte` (Platzhalter `{0}`) und muss in alle Dateien in `sprachen\`. Danach `sprachen\pruefen.ps1` ausführen.
Gespeichert werden immer die deutschen Kennungen (Kategorien, Lebensmittel, Gruppen), übersetzt wird nur die Anzeige mit `Get-Anzeige`, zurück mit `Get-Kennung`. Datumsformate laufen auch über `L`, die Kultur ist `$script:Kultur`.

Karte: Rohkacheln kommen von OpenFreeMap (nie von `tile.openstreetmap.org`, dort ist Mitnehmen verboten). `Kartenmaler.cs` (nur C# 5) und `handy\web\karte.js` zeichnen nach denselben Regeln aus `kartenstil.txt`, Änderungen immer in beiden. Binäres geht nur mit `adb push` zum Handy, nie über die Eingabe von `adb shell` (bricht unter Windows beim Byte 26 ab). Das Kartenpaket fürs Handy lädt nur auf Knopfdruck, höchstens 3.000 Kacheln und 50 MB, vier Anfragen zugleich. Dabei werden auch Routen vorausberechnet (höchstens 150, eine Anfrage pro Sekunde), gespeichert in `routen.json`; gepackt mit `Weg` in `Kartenmaler.cs`, gelesen mit `Karte.weg` am Handy. Das Ziel (`verfolgt`) kann eine Quest oder ein Glossareintrag sein. Der Hinweis „© OpenMapTiles © OpenStreetMap“ muss auf jeder Karte stehen.

Auf der Karte stehen von den Quests nur aktive: heute dran und offen, dazu die verfolgte. Regel in `Weltkarte.ps1` (`aktiv`) und `handy\web\app.js` (`kartenZiele`), Änderungen immer in beiden. Ausgeblendetes (`Test-KarteAus` am PC, `zeigt` am Handy) merkt sich jedes Gerät für sich. Einträge mit `quelle` = `google` kommen aus `Rezension.ps1`; `lage` hält Koordinaten und die Adresse, zu der sie gehören.

Kategorien sind über `ober` in der Liste `kategorien` verschachtelt (`Get-Ober`, `Get-Teilbaum`, `Get-Kategoriebaum` in `questlib.ps1`, `ober`, `teilbaum`, `kategoriebaum` in `logik.js`, Änderungen immer in beiden). Das Feld in Quests gehört der obersten. Bilder je Kategorie liegen in `bilder.json` unter `kat:<Name>` und gelten für Einträge ohne eigenes Bild (`Get-KategorieBild`). `karteAus` nennt immer einzelne Kategorien, ein Schalter im Kartenmenü setzt den ganzen Teilbaum (`Get-Kartenmenue` am PC, `kartenMenue` am Handy). Namen von Personenkategorien gehen nie an ChatGPT.

Gemessene Zeiten liegen als `zeiten` in `quests.json`, ein Eintrag je Durchgang mit Sekunden je Tag. Gerechnet wird in `questlib.ps1` (`Get-Zeitteile` bis `Get-Zeitstatistik`) und `logik.js` (`zeitTeile` bis `zeitStatistik`), Änderungen immer in beiden. Es läuft immer nur eine Messung. Abhaken oder Löschen beendet sie von selbst (`Close-Zeiten` in `Edit-Quests`, `schliesseZeiten` in `aendern`), Abbrechen verwirft sie. Beim Abgleich gilt je Durchgang die spätere Änderung (`Merge-Zeiten`). Oberfläche: `Zeiten.ps1` und der Teil „Zeitmessung“ in `app.js`; Dauer verbessern gibt es nur am PC.

Wetterregeln stehen in `Wetter.ps1`: Schwellen für heute in `Get-TagesHinweise`, für die nächsten Tage in `Get-AusblickHinweise`.

Fotos im Glossar: Der Eintrag hält nur den Namen in `foto`, die Dateien liegen in `Questleiste-Daten\fotos` und am Handy in der App. `Foto.ps1` und `Fotos.java` machen dasselbe (höchstens 1600 Pixel, ohne Aufnahmeort, Unbenutztes nach 30 Tagen weg), Änderungen immer in beiden. Eine Datei ändert sich nie, ein anderes Foto bekommt einen neuen Namen. Fotos gehen nie an eine KI. Die Kamera am Handy läuft über die Kamera-App (`Kamera.java`), ohne eigene Erlaubnis.

Verknüpfungen zwischen Quests und Glossar: `Test-Bezug` und `Test-Nennung` (auch nur im Titel genannt) in `questlib.ps1`, `bezug` und `nennt` in `logik.js`, ebenso `Get-GlossarRang`/`glossarRang` und `Get-GlossarBild`/`glossarBild`, Änderungen immer in beiden. Am Handy gewählte Bilder stehen in `bildwahl` (Kennung -> Symbol, Fotoname oder leer für zurückgesetzt), `Merge-Bildwahl` übernimmt sie beim Abgleich in `bilder.json`. Gezeichnet wird nur am PC: Das Handy merkt sich Wünsche in `zeichnen`, `Start-Zeichenauftraege` in `Bildauswahl.ps1` zeichnet nach dem Abgleich, `aussehen.zeichnet` bringt Stand und Vorschläge zurück. Gescheiterte Aufträge beginnen nie von selbst neu.

Allgemeine Bilder (für alle Einträge wählbar): `Get-Sammlung` in `Bildauswahl.ps1`, gespeichert in `bildersammlung.json` (`bilder` = eigene, `ohne` = ausgeblendete Symbole). Mitgelieferte Symbole werden nie gelöscht, nur nicht mehr angeboten. Eine eigene Bilddatei geht erst weg, wenn nichts sie mehr braucht (`Remove-UnbenutztesBild`). Das Handy merkt sich Änderungen der Reihe nach in `bildaktionen`, `Merge-Bildaktionen` führt sie am PC aus, `bilderStand` in `app.js` zeigt sie schon vorher.

Rubriken und Reihenfolge der Questliste: `Get-NaechsterTag` bis `Get-Gruppe` in `questlib.ps1`, `naechsterTag` bis `gruppe` in `logik.js`, Änderungen immer in beiden. Oben steht, was gerade dran ist, sortiert nach dem nächsten Tag, nicht nach dem Anfang einer Serie. „Demnächst“ sind 14 Tage wie im Ausblick der Leiste.

Unter Quests und Glossareinträgen stehen keine Knöpfe: Alle Aktionen liegen im Menü mit den drei Punkten, am PC `KMehr` in `Questbuch.ps1`, am Handy `questTaten` und `menue` in `glossarBlatt` (`blattAuf`), Änderungen immer in beiden.

Ob ein Ort gefunden wurde, zeigt das Handy unter „Wo“ und „Adresse“ (`ortZeile`). Dafür schickt `Get-HandyKartendaten` neben `orte` auch `offen` mit (`fehlt` = gesucht und nicht gefunden, `ohne` = braucht keinen Punkt). Neue Orte sucht das Handy selbst (`Ortssuche.java`, `sucheOrt` in `app.js`: erst 10 km, dann weitere Umgebung, dazu die besten aus dem ganzen Land) und merkt sie in `ortwahl` (Suchtext -> Ort), `Merge-Ortwahl` übernimmt sie am PC. Ist die Suche ausgeschaltet (`ortssuche`), sucht der PC und gleicht danach nochmal ab.

Fehlt auf einer Seite plötzlich mehr als die Hälfte, fragt der Abgleich (`*geloescht` in `Merge-Handy`), ob das überall gelöscht werden soll. Eine ganz leere Seite löscht nie etwas.

Zur Kalenderwahl stehen nur Kalender mit mindestens einem Termin (`leer` in `Quellen.java`, `belegt` in `Handy.ps1`).

PowerShell unterscheidet bei Funktionsnamen keine Großbuchstaben. Zwei Dateien dürfen deshalb nie denselben Namen in anderer Schreibweise haben, die zuletzt geladene gewinnt.

Solange das Handy angesteckt ist, hört `Handy.ps1` per `logcat` mit (Lauf `horchen`): Die App schreibt nach jedem Speichern nur Standnummer und Anfang der Kennung ins Protokoll, nie Inhalte, dann wird sofort abgeglichen. Sobald ein anderes adb läuft (Anschluss 5037), wird das Handy losgelassen.

Abonnierte Kalender (Zugriff unter 500, zum Beispiel Feiertage): Einträge werden Termine. Was gelöscht wurde, kommt unter demselben Titel auch im nächsten Jahr nicht wieder, wiederholt sich die frühere Quest schon, auch nicht, sonst erbt der neue Eintrag Titel, Stern (`feiertag`) und Bild (`wie` = Kennung der früheren Quest). `Get-HandyVorgaenger` und `Set-WieFrueher` in `Handy.ps1`, `vorgaenger` und `wieFrueher` in `Umwandler.java`, Änderungen immer in beiden.

Handy-Kalender: `Handy.ps1` liest per adb, am Handy wird nie etwas geändert. Filter laufen auf dem PC, nie in der Shell des Handys. adb wird beim Nutzer geladen und nur mit Unterschrift von Google benutzt; es gehört nicht ins Repo.

Handy-App: `handy\web\logik.js` rechnet Termine und Wiederholungen genauso wie `questlib.ps1` und das Gourmet-Event wie `Gourmet.ps1` und `Gourmetspiel.ps1`, Änderungen immer in beiden Dateien machen. Texte laufen auch dort über `L('…')` und stehen in denselben Sprachdateien. Die App enthält auch das ganze PC-Programm, damit sich ältere PCs vom Handy aktualisieren. Deshalb vor jeder neuen Version, auch wenn sich nur am PC etwas ändert, `versionCode` und `versionName` im `AndroidManifest.xml` erhöhen und als Letztes `handy\bauen.ps1` ausführen. Die App darf nur Kalender und Kontakte lesen (`READ_CALENDAR`, `READ_CONTACTS`), nie schreiben, und soll alles Nötige ohne PC können, das Kabel ist nur zum Abgleichen da. Ins Internet gehen allein `Ortssuche.java` (Nominatim) und `Netz.java` (Wege, Kacheln, Wetter, Adressen fest eingetragen), höchstens eine Anfrage pro Sekunde an Nominatim und den Routendienst; Titel, Notizen und Namen von Personen gehen nie hinaus. Den Standort (`Standort.java`) gibt es nur eingeschaltet und bei sichtbarer Karte, er wird nie gespeichert, protokolliert oder abgeglichen. Wege rechnet `wegZu` in `app.js` (wie `Get-Route`), eine gerade Linie als Ersatz gibt es nie. Das Wetter rechnet `wetter.js` wie `Wetter.ps1`, Änderungen immer in beiden. Startort und Ziel vom Handy übernehmen `Merge-Startwahl` und `Merge-Ziel`. Der Kompass (`Kompass.java`) braucht keine Erlaubnis.
`Umwandler.java` macht daraus Quests und Glossar, mit denselben Kalenderregeln wie `Handy.ps1`, Änderungen immer in beiden. Einträge mit `quelle` = `kontakt` gehen nicht an die KI und nicht an die Ortssuche, außer eine Quest oder ein Befehl nennt sie.

Aufgaben (ohne Uhrzeit) bleiben jeden Tag stehen, bis sie abgehakt sind. Termine gelten nur an ihrem Tag: alles mit `-Zeit`,
alles Jährliche wie Geburtstage, dazu Ereignisse ohne Uhrzeit wie Ausflug oder Feier mit `-Termin`. `-Termin:$false` macht eine Aufgabe daraus. Verpasste Wiederholungen bleiben nicht stehen.
Die `.ps1`-Dateien müssen UTF-8 **mit BOM** sein, sonst zerstört Windows PowerShell 5.1 die Umlaute.
