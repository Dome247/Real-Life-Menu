# Befehle zum Eintragen und Ändern. Beispiele stehen in CLAUDE.md.
param(
    [Parameter(Position = 0)][ValidateSet('liste', 'neu', 'aendern', 'fertig', 'offen', 'loeschen', 'glossar', 'chronik', 'gegessen', 'start', 'pause', 'abbruch', 'zeiten')][string]$Befehl = 'liste',
    [string]$Id, [string]$Titel,
    [string]$Datum,   # yyyy-MM-dd, leer = Notizbuch
    [string]$Zeit,    # HH:mm
    [string]$Ort,     # bei glossar: Adresse oder Koordinaten eines besonderen Orts
    [string]$Wer,     # Personen, durch Komma getrennt
    [string]$Notiz,
    [string]$Feld,    # weiteres Feld einer Quest, z. B. Womit, zusammen mit -Wert
    [string]$Wert,
    [string]$Kategorie, # nur für glossar
    [string]$Ober,    # nur für glossar mit -Kategorie: die Kategorie darüber, leer = eigenständig
    [string]$Frage,   # nur für glossar mit -Kategorie: so heißt das Feld in Quests, leer = kein Feld
    [ValidateSet('', 'taeglich', 'werktags', 'woechentlich', 'monatlich', 'jaehrlich', 'nachErledigung')][string]$Wiederholung,
    [int]$Abstand,    # nachErledigung: Tage bis zum nächsten Mal. Sonst: jede wievielte Woche, jeder wievielte Monat, ...
    [switch]$Bonus,   # bei aendern auch -Bonus:$false
    [switch]$Termin,  # gilt nur an diesem Tag, auch ohne Uhrzeit. Bei aendern auch -Termin:$false
    [string]$Regel,   # jährlich mit wanderndem Datum: ostern+39, advent-14, 5.2.0 = zweiter Sonntag im Mai. -Datum muss dazu passen
    [switch]$Feiertag, # goldener Stern am Bild, für gesetzliche Feiertage. Bei aendern auch -Feiertag:$false
    [ValidateRange(0, 5)][int]$Sterne, # nur für glossar: eigene Bewertung, 0 = keine
    [string]$Bis      # letzter Tag einer Serie, yyyy-MM-dd
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'questlib.ps1')

foreach ($d in $Datum, $Bis) { if ($d) { [void](ConvertFrom-Tag $d) } }
if ($Zeit -and $Zeit -notmatch '^([01]\d|2[0-3]):[0-5]\d$') { throw "Zeit bitte als HH:mm, nicht '$Zeit'." }

if ($Regel -and -not (Get-Regeltag $Regel 2027)) { throw "Die Regel '$Regel' kenne ich nicht." }

switch ($Befehl) {
    'liste' {
        Get-Quests | Where-Object { -not $_.erledigtAm -and -not $_.beendet } | Sort-Object datum, zeit |
            Format-Table id, datum, zeit, titel, ort, wer, @{ n = 'weitere'; e = { @(Get-AngabenTexte $_ | Select-Object -Skip 2) -join '; ' } }, notiz, wiederholung, abstand, bis, bonus, termin -AutoSize | Out-String -Width 250
    }
    'neu' {
        if (-not $Titel) { throw 'Titel fehlt.' }
        if ($Wiederholung -and -not $Datum) { throw 'Eine Wiederholung braucht ein Startdatum.' }
        if ($Wiederholung -eq 'nachErledigung' -and $Abstand -lt 1) { throw 'nachErledigung braucht -Abstand in Tagen.' }
        $q = New-Quest -Titel $Titel -Datum $Datum -Zeit $Zeit -Ort $Ort -Notiz $Notiz -Wiederholung $Wiederholung -Bis $Bis -Bonus $Bonus -Abstand $Abstand -Wer $Wer
        if ($Termin -or $Feiertag) { Set-Termin $q $true }
        if ($Regel) { $q | Add-Member regel $Regel }
        if ($Feiertag) { $q | Add-Member feiertag $true }
        Edit-Quests { param($liste, $gl, $kl) if ($Feld) { Set-Feldwert $q (Find-Feld $Feld $gl $kl).schluessel $Wert }; $liste.Add($q); [void]@(Add-FeldEintraege $gl $kl $q) }
        "Eingetragen: $($q.id)  $Datum $Zeit $Titel"
    }
    'aendern' {
        $neu = $PSBoundParameters
        Edit-Quests {
            param($liste, $gl, $kl)
            $q = $liste | Where-Object { $_.id -eq $Id }
            if (-not $q) { throw "Keine Quest mit der ID $Id gefunden." }
            if ($neu.ContainsKey('Wer')) { Set-Feldwert $q 'wer' $Wer }
            if ($Feld) { Set-Feldwert $q (Find-Feld $Feld $gl $kl).schluessel $Wert }
            if ($Feld -or $Wer) { [void]@(Add-FeldEintraege $gl $kl $q) }
            foreach ($f in 'Titel', 'Datum', 'Zeit', 'Ort', 'Notiz', 'Bis') {
                if ($neu.ContainsKey($f)) { $q.($f.ToLower()) = $neu[$f] }
            }
            if ($neu.ContainsKey('Wiederholung') -or $neu.ContainsKey('Abstand')) { Set-Wiederholung $q $(if ($neu.ContainsKey('Wiederholung')) { $Wiederholung } else { $q.wiederholung }) $Abstand $Datum }
            if ($neu.ContainsKey('Termin')) { Set-Termin $q ([bool]$neu['Termin']) }
            if ($neu.ContainsKey('Regel')) { $q | Add-Member regel $Regel -Force }
            if ($neu.ContainsKey('Feiertag')) { $q | Add-Member feiertag ([bool]$neu['Feiertag']) -Force }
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
    { $_ -in 'start', 'pause', 'abbruch' } {
        # Zeitmessung einer Quest. »fertig« beendet sie und hakt ab.
        Edit-Quests { param($ql, $gl, $kl, $el, $zl) $q = $ql | Where-Object { $_.id -eq $Id }; if (-not $q) { throw "Keine Quest mit der ID $Id gefunden." }; Set-Zeit $zl $q $Befehl }
        "${Befehl}: $Id"
    }
    'zeiten' { (Get-Zeitstatistik @(Get-Zeiten) @(Get-Quests) '0000' '9999').liste | ForEach-Object { "$(Get-Zeittext $_.sek)  $([int](100 * $_.anteil)) %  $($_.titel)$(if ($_.male) { "  ($($_.male)-mal, im Schnitt $(Get-Zeittext $_.schnitt))" })" } }
    'gegessen' {
        # Ohne Titel: alles Gegessene. Mit Titel: im Gourmet-Event abhaken.
        if (-not $Titel) { Get-Gegessen | Sort-Object tag | ForEach-Object { "$($_.tag)  $($_.name)" }; break }
        $tag = if ($Datum) { ConvertFrom-Tag $Datum } else { (Get-Date).Date }
        Edit-Quests { param($ql, $gl, $kl, $el) Set-Gegessen $el $Titel $true $tag }
        "Gegessen: $Titel"
    }
    'glossar' {
        $neu = $PSBoundParameters
        if ($Kategorie -and $PSBoundParameters.ContainsKey('Ober')) {
            Edit-Quests { param($ql, $gl, $kl) Set-Ober $ql $gl $kl $Kategorie $Ober }
            "Kategorie ${Kategorie}: $(if ($Ober) { "unter »$Ober«" } else { 'eigenständig' })"
            if (-not $Titel -and -not $PSBoundParameters.ContainsKey('Frage')) { break }
        }
        if ($Kategorie -and $PSBoundParameters.ContainsKey('Frage')) {
            Edit-Quests { param($ql, $gl, $kl) Set-Frage $ql $gl $kl $Kategorie $Frage }
            "Kategorie ${Kategorie}: Feld »$Frage«"
            if (-not $Titel) { break }
        }
        # Ohne Titel: anzeigen. Mit Titel: anlegen oder vorhandenen Eintrag ergänzen.
        if (-not $Titel) { Get-Glossar | Sort-Object kategorie, titel | Format-Table id, kategorie, titel, sterne, ort, text -AutoSize -Wrap | Out-String -Width 200; break }
        Edit-Quests {
            param($ql, $gl, $kl)
            $g = $gl | Where-Object { $_.titel -eq $Titel } | Select-Object -First 1
            if ($g) { $g.text = "$($g.text)`r`n$Notiz".Trim(); Set-EintragKategorie $ql $gl $kl $g $Kategorie; if ($Ort) { $g | Add-Member ort $Ort -Force } }
            else { $g = New-GlossarEintrag $Titel $(if ($Kategorie) { $Kategorie } elseif ($Ort) { 'Besondere Orte' }) $Notiz $Ort; $gl.Add($g) }
            if ($neu.ContainsKey('Sterne')) { Set-Sterne $g $Sterne }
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
