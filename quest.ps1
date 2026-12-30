# Befehle zum Eintragen und Ändern. Beispiele stehen in CLAUDE.md.
param(
    [Parameter(Position = 0)][ValidateSet('liste', 'neu', 'aendern', 'fertig', 'offen', 'loeschen', 'glossar', 'chronik')][string]$Befehl = 'liste',
    [string]$Id, [string]$Titel,
    [string]$Datum,   # yyyy-MM-dd, leer = Notizbuch
    [string]$Zeit,    # HH:mm
    [string]$Ort,     # bei glossar: Adresse oder Koordinaten eines besonderen Orts
    [string]$Wer,     # Personen, durch Komma getrennt
    [string]$Notiz,
    [string]$Kategorie, # nur für glossar
    [ValidateSet('', 'taeglich', 'werktags', 'woechentlich', 'monatlich', 'jaehrlich', 'nachErledigung')][string]$Wiederholung,
    [int]$Abstand,    # nachErledigung: Tage bis zum nächsten Mal. Sonst: jede wievielte Woche, jeder wievielte Monat, ...
    [switch]$Bonus,   # bei aendern auch -Bonus:$false
    [string]$Bis      # letzter Tag einer Serie, yyyy-MM-dd
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'questlib.ps1')

foreach ($d in $Datum, $Bis) { if ($d) { [void](ConvertFrom-Tag $d) } }
if ($Zeit -and $Zeit -notmatch '^([01]\d|2[0-3]):[0-5]\d$') { throw "Zeit bitte als HH:mm, nicht '$Zeit'." }

switch ($Befehl) {
    'liste' {
        Get-Quests | Where-Object { -not $_.erledigtAm -and -not $_.beendet } | Sort-Object datum, zeit |
            Format-Table id, datum, zeit, titel, ort, wer, notiz, wiederholung, abstand, bis, bonus -AutoSize | Out-String -Width 250
    }
    'neu' {
        if (-not $Titel) { throw 'Titel fehlt.' }
        if ($Wiederholung -and -not $Datum) { throw 'Eine Wiederholung braucht ein Startdatum.' }
        if ($Wiederholung -eq 'nachErledigung' -and $Abstand -lt 1) { throw 'nachErledigung braucht -Abstand in Tagen.' }
        $q = New-Quest -Titel $Titel -Datum $Datum -Zeit $Zeit -Ort $Ort -Notiz $Notiz -Wiederholung $Wiederholung -Bis $Bis -Bonus $Bonus -Abstand $Abstand -Wer $Wer
        Edit-Quests { param($liste, $gl) $liste.Add($q); [void]@(Add-Personen $gl $Wer) }
        "Eingetragen: $($q.id)  $Datum $Zeit $Titel"
    }
    'aendern' {
        $neu = $PSBoundParameters
        Edit-Quests {
            param($liste, $gl)
            $q = $liste | Where-Object { $_.id -eq $Id }
            if (-not $q) { throw "Keine Quest mit der ID $Id gefunden." }
            if ($neu.ContainsKey('Wer')) { $q | Add-Member wer $Wer -Force; [void]@(Add-Personen $gl $Wer) }
            foreach ($f in 'Titel', 'Datum', 'Zeit', 'Ort', 'Notiz', 'Bis') {
                if ($neu.ContainsKey($f)) { $q.($f.ToLower()) = $neu[$f] }
            }
            if ($neu.ContainsKey('Wiederholung') -or $neu.ContainsKey('Abstand')) { Set-Wiederholung $q $(if ($neu.ContainsKey('Wiederholung')) { $Wiederholung } else { $q.wiederholung }) $Abstand $Datum }
            if ($neu.ContainsKey('Bonus')) { $q | Add-Member bonus ([bool]$neu['Bonus']) -Force }
            if ($q.wiederholung -and -not $q.datum) { throw 'Eine Wiederholung braucht ein Startdatum.' }
        }
        "Geändert: $Id"
    }
    { $_ -in 'fertig', 'offen' } {
        $tag = if ($Datum) { ConvertFrom-Tag $Datum } else { (Get-Date).Date }
        Set-QuestFertig $Id ($Befehl -eq 'fertig') $tag
        "${Befehl}: $Id"
    }
    'chronik' { Get-Chronik @(Get-Quests) | ForEach-Object { "$($_.tag)  $($_.quest.titel)" } }
    'glossar' {
        # Ohne Titel: anzeigen. Mit Titel: anlegen oder vorhandenen Eintrag ergänzen.
        if (-not $Titel) { Get-Glossar | Sort-Object kategorie, titel | Format-Table id, kategorie, titel, ort, text -AutoSize -Wrap | Out-String -Width 200; break }
        Edit-Quests {
            param($ql, $gl)
            $g = $gl | Where-Object { $_.titel -eq $Titel } | Select-Object -First 1
            if ($g) { $g.text = "$($g.text)`r`n$Notiz".Trim(); if ($Kategorie) { $g.kategorie = $Kategorie }; if ($Ort) { $g | Add-Member ort $Ort -Force } }
            else { $gl.Add((New-GlossarEintrag $Titel $(if ($Kategorie) { $Kategorie } elseif ($Ort) { 'Besondere Orte' }) $Notiz $Ort)) }
        }
        "Im Glossar: $Titel"
    }
    'loeschen' {
        Edit-Quests {
            param($liste)
            $q = $liste | Where-Object { $_.id -eq $Id }
            if (-not $q) { throw "Keine Quest mit der ID $Id gefunden." }
            Remove-Quest $liste $q
        }
        "Gelöscht: $Id"
    }
}
