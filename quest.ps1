# Befehle zum Eintragen und Ändern. Beispiele stehen in CLAUDE.md.
param(
    [Parameter(Position = 0)][ValidateSet('liste', 'neu', 'aendern', 'fertig', 'offen', 'loeschen', 'glossar')][string]$Befehl = 'liste',
    [string]$Id, [string]$Titel,
    [string]$Datum,   # yyyy-MM-dd, leer = Notizbuch
    [string]$Zeit,    # HH:mm
    [string]$Ort, [string]$Notiz,
    [string]$Kategorie, # nur für glossar
    [ValidateSet('', 'taeglich', 'werktags', 'woechentlich', 'monatlich')][string]$Wiederholung,
    [switch]$Bonus,   # bei aendern auch -Bonus:$false
    [string]$Bis      # letzter Tag einer Serie, yyyy-MM-dd
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'questlib.ps1')

foreach ($d in $Datum, $Bis) { if ($d) { [void](ConvertFrom-Tag $d) } }
if ($Zeit -and $Zeit -notmatch '^([01]\d|2[0-3]):[0-5]\d$') { throw "Zeit bitte als HH:mm, nicht '$Zeit'." }

switch ($Befehl) {
    'liste' {
        Get-Quests | Where-Object { -not $_.erledigtAm } | Sort-Object datum, zeit |
            Format-Table id, datum, zeit, titel, ort, notiz, wiederholung, bis, bonus -AutoSize | Out-String -Width 250
    }
    'neu' {
        if (-not $Titel) { throw 'Titel fehlt.' }
        if ($Wiederholung -and -not $Datum) { throw 'Eine Wiederholung braucht ein Startdatum.' }
        $q = New-Quest -Titel $Titel -Datum $Datum -Zeit $Zeit -Ort $Ort -Notiz $Notiz -Wiederholung $Wiederholung -Bis $Bis -Bonus $Bonus
        Edit-Quests { param($liste) $liste.Add($q) }
        "Eingetragen: $($q.id)  $Datum $Zeit $Titel"
    }
    'aendern' {
        $neu = $PSBoundParameters
        Edit-Quests {
            param($liste)
            $q = $liste | Where-Object { $_.id -eq $Id }
            if (-not $q) { throw "Keine Quest mit der ID $Id gefunden." }
            foreach ($f in 'Titel', 'Datum', 'Zeit', 'Ort', 'Notiz', 'Wiederholung', 'Bis') {
                if ($neu.ContainsKey($f)) { $q.($f.ToLower()) = $neu[$f] }
            }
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
    'glossar' {
        # Ohne Titel: anzeigen. Mit Titel: anlegen oder vorhandenen Eintrag ergänzen.
        if (-not $Titel) { Get-Glossar | Sort-Object kategorie, titel | Format-Table id, kategorie, titel, text -AutoSize -Wrap | Out-String -Width 200; break }
        Edit-Quests {
            param($ql, $gl)
            $g = $gl | Where-Object { $_.titel -eq $Titel } | Select-Object -First 1
            if ($g) { $g.text = "$($g.text)`r`n$Notiz".Trim(); if ($Kategorie) { $g.kategorie = $Kategorie } }
            else { $gl.Add((New-GlossarEintrag $Titel $Kategorie $Notiz)) }
        }
        "Im Glossar: $Titel"
    }
    'loeschen' {
        Edit-Quests {
            param($liste)
            if ($liste.RemoveAll([Predicate[object]] { param($x) $x.id -eq $Id }) -eq 0) { throw "Keine Quest mit der ID $Id gefunden." }
        }
        "Gelöscht: $Id"
    }
}
