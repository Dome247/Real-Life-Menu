# Questleiste

Desktop-Aufgabenliste im Stil einer Questleiste. Der Nutzer erzählt (oft diktiert, auf Deutsch), was ansteht;
Claude trägt es über `quest.ps1` ein. Das Fenster (`Questleiste.ps1`) zeigt Änderungen nach etwa 2 Sekunden.

## So eintragen

`quests.json` nie von Hand bearbeiten, immer den Befehl nutzen (er sperrt und sichert die Datei):

```powershell
& "$HOME\Questleiste\quest.ps1" liste
& "$HOME\Questleiste\quest.ps1" neu -Titel 'Zahnarzt' -Datum 2027-01-04 -Zeit 14:30 -Ort 'Praxis Müller' -Notiz 'Karte mitnehmen'
& "$HOME\Questleiste\quest.ps1" neu -Titel 'Müll raus' -Datum 2027-01-05 -Wiederholung woechentlich
& "$HOME\Questleiste\quest.ps1" aendern -Id abc123 -Datum 2027-01-06 -Zeit 09:00
& "$HOME\Questleiste\quest.ps1" fertig -Id abc123
& "$HOME\Questleiste\quest.ps1" loeschen -Id abc123
```

- Wiederholung: `taeglich`, `werktags`, `woechentlich`, `monatlich`; Ende mit `-Bis`.
- Bonusquests (Freiwilliges, Belohnungen) mit `-Bonus`; sie haben eine eigene Rubrik und zählen nicht im Fortschritt.
- Ohne `-Datum` landet die Aufgabe im Notizbuch (langfristig, nicht aktiv). Längere Notizen kommen in `-Notiz`.
- Vor dem Eintragen das heutige Datum prüfen und `liste` ansehen, um Doppeltes zu vermeiden.
- Aus einer Erzählung jede Aufgabe einzeln eintragen, kurze Titel. Uhrzeiten nicht erfinden.
  Ist bei einem Termin Tag oder Uhrzeit unklar, das Klare eintragen und kurz nachfragen.
- Danach knapp auflisten, was eingetragen wurde.

## Verhalten

Nicht Abgehaktes wandert automatisch auf den nächsten Tag („Noch offen“). Verpasste Wiederholungen nicht.
Die `.ps1`-Dateien müssen UTF-8 **mit BOM** sein, sonst zerstört Windows PowerShell 5.1 die Umlaute.
