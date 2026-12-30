# Befehle zum Eintragen und Ändern. Beispiele stehen in CLAUDE.md.
param(
    [Parameter(Position = 0)][ValidateSet('liste', 'neu', 'aendern', 'fertig', 'offen', 'loeschen')][string]$Befehl = 'liste',
    [string]$Id, [string]$Titel,
    [string]$Datum,   # yyyy-MM-dd, leer = irgendwann
    [string]$Zeit,    # HH:mm
    [string]$Ort, [string]$Notiz,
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
    'loeschen' {
        Edit-Quests {
            param($liste)
            if ($liste.RemoveAll([Predicate[object]] { param($x) $x.id -eq $Id }) -eq 0) { throw "Keine Quest mit der ID $Id gefunden." }
        }
        "Gelöscht: $Id"
    }
}
