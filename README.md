# Questleiste

Eine Aufgabenliste für den Windows-Desktop im Stil einer Questleiste aus Spielen: Termine und Aufgaben des Tages,
zum Abhaken, mit Spracheingabe. Läuft mit dem in Windows enthaltenen PowerShell, ohne weitere Installation.

## Funktionen

- Heutige Termine nach Uhrzeit, Aufgaben, Bonusquests und ein Ausblick auf die nächsten Tage
- Nicht Erledigtes wandert automatisch auf den nächsten Tag
- Spracheingabe über das Windows-Diktat: Mikrofon anklicken, sprechen, nach 3 Sekunden Pause wird eingetragen
- Versteht freie Sätze: „Morgen um halb drei Zahnarzt, Freitag Müll raus, und jeden Montag um 18 Uhr Training.“
- Kalender mit sechs Wochen Übersicht: Tag anklicken, Quests ansehen, abhaken und eintragen
- Notizbuch für langfristige Quests ohne Termin, mit Platz für Notizen („Irgendwann Keller aufräumen“)
- Sechs Designs, Hintergrundmuster, eigene Farben und einstellbare Deckkraft
- Anpinnen hält die Leiste im Vordergrund und sperrt sie gegen Verschieben
- Verschieben, löschen und zur Bonusquest machen per Rechtsklick

## Einrichten

Benötigt Windows 10 oder 11. Ordner an einen festen Platz legen und darin ausführen:

```powershell
powershell -ExecutionPolicy Bypass -File .\Einrichten.ps1
```

Das legt eine Verknüpfung auf dem Desktop an. Mit `-Autostart` startet die Leiste zusätzlich bei jeder Anmeldung.

Für die Spracheingabe muss die Online-Spracherkennung von Windows eingeschaltet sein; Windows fragt beim ersten Mal danach.
Das Gesprochene wird dabei von Microsoft verarbeitet.

## Befehle

```powershell
.\quest.ps1 liste
.\quest.ps1 neu -Titel 'Zahnarzt' -Datum 2027-01-04 -Zeit 14:30 -Ort 'Praxis'
.\quest.ps1 neu -Titel 'Kino' -Datum 2027-01-04 -Bonus
```

## Dateien

| Datei | Zweck |
|---|---|
| `Questleiste.ps1` | Die Leiste |
| `Questbuch.ps1` | Fenster mit Kalender, Notizbuch und Design |
| `Design.ps1` | Farben, Designs, Muster und Einstellungen |
| `quest.ps1` | Befehle zum Eintragen und Ändern |
| `questlib.ps1` | Speicher, Tageslogik und Satzerkennung |
| `Einrichten.ps1` | Legt die Verknüpfungen an |
| `CLAUDE.md` | Anleitung für Claude Code zum Eintragen |

Die Aufgaben liegen in `quests.json` und bleiben auf dem eigenen PC (`.gitignore`).
