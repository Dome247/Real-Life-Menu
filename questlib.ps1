# Gemeinsame Funktionen für quest.ps1 (Befehle) und Questleiste.ps1 (Fenster).
# Persönliche Daten liegen bewusst außerhalb des Programmordners, damit sie nie im Git-Repo landen.
# Für Tests über $env:QUEST_DATEI umlenkbar.

$script:QuestDatei = if ($env:QUEST_DATEI) { $env:QUEST_DATEI } else { Join-Path $HOME 'Questleiste-Daten\quests.json' }
[void][IO.Directory]::CreateDirectory((Split-Path $script:QuestDatei))
$script:Utf8 = New-Object System.Text.UTF8Encoding($false)
$script:De = [Globalization.CultureInfo]::GetCultureInfo('de-DE')
$script:Inv = [Globalization.CultureInfo]::InvariantCulture

function ConvertTo-Tag([datetime]$d) { $d.ToString('yyyy-MM-dd', $script:Inv) }
function ConvertFrom-Tag([string]$s) { [datetime]::ParseExact($s, 'yyyy-MM-dd', $script:Inv) }

function Get-DatenText {
    if (-not (Test-Path -LiteralPath $script:QuestDatei)) { return '' }
    $text = [IO.File]::ReadAllText($script:QuestDatei, $script:Utf8)
    if (-not $text.Trim()) { throw "quests.json ist leer. Letzter Stand liegt in quests.json.bak" }
    $text
}
function Get-Quests { $t = Get-DatenText; if ($t) { foreach ($q in (ConvertFrom-Json $t).quests) { $q } } }
function Get-Glossar { $t = Get-DatenText; if ($t) { foreach ($g in (ConvertFrom-Json $t).glossar) { if ($g) { $g } } } }
# Führt einen Block unter einer Sperre aus, damit Fenster und Befehle sich nicht überschreiben.
function Invoke-Gesperrt([scriptblock]$Block) {
    $sperre = New-Object System.Threading.Mutex($false, 'Local\QuestleisteDaten')
    $frei = $false
    try {
        try { $frei = $sperre.WaitOne(5000) } catch [System.Threading.AbandonedMutexException] { $frei = $true }
        if (-not $frei) { throw 'Die Aufgabenliste ist gerade gesperrt. Bitte nochmal versuchen.' }
        & $Block
    } finally {
        if ($frei) { $sperre.ReleaseMutex() }
        $sperre.Dispose()
    }
}
function Write-Daten([string]$json) {
    $tmp = "$($script:QuestDatei).tmp"
    [IO.File]::WriteAllText($tmp, $json, $script:Utf8)
    if (Test-Path -LiteralPath $script:QuestDatei) { [IO.File]::Replace($tmp, $script:QuestDatei, "$($script:QuestDatei).bak") }
    else { [IO.File]::Move($tmp, $script:QuestDatei) }
}

# Lädt, ändert und speichert. Der Block bekommt Quests und Glossar als List[object] und ändert sie direkt.
function Edit-Quests([scriptblock]$Aenderung) {
    Invoke-Gesperrt {
        $questListe = New-Object 'System.Collections.Generic.List[object]'
        $glossarListe = New-Object 'System.Collections.Generic.List[object]'
        foreach ($eintrag in @(Get-Quests)) { $questListe.Add($eintrag) }
        foreach ($eintrag in @(Get-Glossar)) { $glossarListe.Add($eintrag) }
        & $Aenderung $questListe $glossarListe
        Write-Daten (ConvertTo-Json -InputObject ([pscustomobject]@{ quests = $questListe.ToArray(); glossar = $glossarListe.ToArray() }) -Depth 6)
    }
}

# Stellt einen früheren Stand her, aber nur, wenn seitdem nichts anderes geändert wurde.
function Restore-Daten([string]$Vorher, [string]$Nachher) {
    Invoke-Gesperrt {
        if ((Get-DatenText) -cne $Nachher) { throw 'Seitdem wurde schon etwas anderes geändert, Zurücknehmen geht nicht mehr.' }
        Write-Daten $(if ($Vorher) { $Vorher } else { '{"quests":[],"glossar":[]}' })
    }
}

function New-GlossarEintrag([string]$Titel, [string]$Kategorie, [string]$Text, [string]$Ort) {
    [pscustomobject]@{ id = [guid]::NewGuid().ToString('N').Substring(0, 6); titel = $Titel; kategorie = $(if ($Kategorie) { $Kategorie } else { 'Allgemein' }); text = $Text; ort = $Ort }
}

# --- Personen und Orte aus dem Glossar ---
# "Lisa, Jonas und Tom" -> einzelne Namen
function Get-Namen([string]$wer) { @($wer -split '\s*[,;&]\s*|\s+und\s+' | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique) }
# Legt fehlende Personen an und liefert die neuen Namen. Gibt es den Namen schon, egal in welcher Kategorie, bleibt er.
function Add-Personen($gl, [string]$wer) {
    foreach ($n in (Get-Namen $wer)) {
        if (-not ($gl | Where-Object { $_.titel -eq $n })) { $gl.Add((New-GlossarEintrag $n 'Besondere Personen' '')); $n }
    }
}
# Vergleichsform eines Ortsnamens: "zu Hause", "daheim" und "Zuhause" sind dasselbe, ebenso "bei Lisa" und "Lisa".
function Get-Ortskennung([string]$text) {
    $t = $text.Trim().ToLower() -replace '^(?:nach|zu|zum|zur|bei|beim|im|in|am|an)\s+', '' -replace '^(?:meinem|mein|meiner|meine|der|dem|den)\s+', '' -replace '[^\w]', ''
    if ($t -in 'hause', 'zuhause', 'daheim', 'mir') { 'zuhause' } else { $t }
}
function Find-BesondererOrt([string]$text) {
    if (-not $text.Trim()) { return }
    # Wird bei jedem Zeichnen der Karte gebraucht, deshalb nur nach Änderungen neu lesen.
    $stand = [IO.File]::GetLastWriteTimeUtc($script:QuestDatei).Ticks
    if ($script:ortsStand -ne $stand) { $script:besondereOrte = @(Get-Glossar | Where-Object { $_.ort }); $script:ortsStand = $stand }
    $k = Get-Ortskennung $text
    $script:besondereOrte | Where-Object { (Get-Ortskennung $_.titel) -eq $k } | Select-Object -First 1
}
# Wird ein Eintrag umbenannt, ziehen die Quests mit.
function Rename-Bezug($ql, $eintrag, [string]$alt) {
    if ($eintrag.titel -ceq $alt) { return }
    foreach ($q in $ql) {
        if ($q.wer -and (Get-Namen $q.wer) -contains $alt) { $q.wer = (@(Get-Namen $q.wer | ForEach-Object { if ($_ -eq $alt) { $eintrag.titel } else { $_ } }) -join ', ') }
        if ($eintrag.ort -and $q.ort -and (Get-Ortskennung $q.ort) -eq (Get-Ortskennung $alt)) { $q.ort = $eintrag.titel }
    }
}
function New-Quest {
    param([string]$Titel, [string]$Datum, [string]$Zeit, [string]$Ort, [string]$Notiz, [string]$Wiederholung, [string]$Bis, [bool]$Bonus, [int]$Abstand, [string]$Wer)
    [pscustomobject]@{
        id = [guid]::NewGuid().ToString('N').Substring(0, 6)
        titel = $Titel; datum = $Datum; zeit = $Zeit; ort = $Ort; wer = $Wer; notiz = $Notiz
        wiederholung = $Wiederholung; bis = $Bis; bonus = $Bonus; abstand = $Abstand
        erledigtAm = ''; erledigtTage = @()
    }
}

# Zwei Arten von Wiederholung:
# - feste Serien (taeglich ... jaehrlich) stehen an ihren Kalendertagen, Verpasstes wandert nicht mit.
#   "abstand" 3 heißt jede dritte Woche (Monat, ...) ab datum, 0 oder 1 jedes Mal.
# - nachErledigung: datum ist die nächste Fälligkeit. Nach dem Abhaken kommt die Quest nach "abstand" Tagen wieder.
$script:Wiederholungen = 'taeglich', 'werktags', 'woechentlich', 'monatlich', 'jaehrlich', 'nachErledigung'
function Test-FesteSerie($q) { [bool]($q.wiederholung -and $q.wiederholung -ne 'nachErledigung') }
function Get-WiederholText($q) {
    $n = [int]$q.abstand
    if ($n -gt 1) {
        switch ($q.wiederholung) { 'taeglich' { return "alle $n Tage" } 'woechentlich' { return "alle $n Wochen" } 'monatlich' { return "alle $n Monate" } 'jaehrlich' { return "alle $n Jahre" } }
    }
    switch ($q.wiederholung) {
        'taeglich' { 'täglich' } 'werktags' { 'werktags' } 'woechentlich' { 'wöchentlich' } 'monatlich' { 'monatlich' } 'jaehrlich' { 'jährlich' }
        'nachErledigung' { if ($n -eq 1) { 'am Tag nach dem Abhaken wieder' } elseif ($n -eq 7) { '1 Woche nach dem Abhaken wieder' } elseif ($n % 7 -eq 0) { "$($n / 7) Wochen nach dem Abhaken wieder" } else { "$n Tage nach dem Abhaken wieder" } }
        default { 'einmalig' }
    }
}
# Erster Tag einer festen Serie ab $ab, oder nichts, wenn sie vorher endet.
function Get-NaechsterTermin($q, [datetime]$ab) {
    $start = ConvertFrom-Tag $q.datum; $n = [Math]::Max(1, [int]$q.abstand); $ab = $ab.Date
    $tag = $start
    if ($start -lt $ab) {
        switch ($q.wiederholung) {
            { $_ -in 'taeglich', 'woechentlich' } { $s = $n * $(if ($_ -eq 'taeglich') { 1 } else { 7 }); $tag = $start.AddDays([Math]::Ceiling(($ab - $start).Days / $s) * $s) }
            { $_ -in 'monatlich', 'jaehrlich' } {
                $s = $n * $(if ($_ -eq 'monatlich') { 1 } else { 12 })
                $i = [Math]::Floor((($ab.Year - $start.Year) * 12 + $ab.Month - $start.Month) / $s)
                do { $tag = $start.AddMonths($i * $s); $i++ } while ($tag -lt $ab)
            }
        }
    }
    if ($q.wiederholung -eq 'werktags') { if ($tag -lt $ab) { $tag = $ab }; while ($tag.DayOfWeek -in 'Saturday', 'Sunday') { $tag = $tag.AddDays(1) } }
    if (-not $q.bis -or $tag -le (ConvertFrom-Tag $q.bis)) { $tag }
}
# $ab legt den ersten Tag fest. Ohne ihn bleibt der bisherige Rhythmus so weit wie möglich erhalten.
function Set-Wiederholung($q, [string]$art, [int]$abstand, [string]$ab) {
    if ($art -and $art -notin $script:Wiederholungen) { throw "Die Wiederholung '$art' kenne ich nicht." }
    if ($abstand -lt 0 -or $abstand -gt 999) { throw 'Der Abstand muss zwischen 1 und 999 liegen.' }
    if ($art -eq 'nachErledigung' -and $abstand -lt 1) { throw 'Nach wie vielen Tagen soll die Quest wiederkommen?' }
    if ($art -in '', 'werktags' -or ($abstand -eq 1 -and $art -ne 'nachErledigung')) { $abstand = 0 }
    $heute = (Get-Date).Date; $h = ConvertTo-Tag $heute
    if ($q.erledigtAm) { $q.erledigtTage = @(@($q.erledigtTage) | Where-Object { $_ -and $_ -ne $q.erledigtAm }) + $q.erledigtAm; $q.erledigtAm = '' }
    if ($ab) { $q.datum = $ab }
    elseif (-not $q.datum) { $q.datum = $h }
    elseif ((Test-FesteSerie $q) -and [string]::CompareOrdinal($q.datum, $h) -lt 0) {
        # Vom Serienanfang auf heute springen, sonst gälte eine lange laufende Serie danach als überfällig.
        if ($art -in '', 'nachErledigung') { $q.datum = $h }
        # Neuer Abstand zählt ab dem nächsten Termin, nicht ab einem längst vergangenen.
        elseif ($abstand -ne [int]$q.abstand) { $n = Get-NaechsterTermin $q $heute; if ($n) { $q.datum = ConvertTo-Tag $n } }
    }
    $q.wiederholung = $art; $q | Add-Member abstand $abstand -Force
    if (-not $art) { $q.bis = '' }
}
# Löschen. Wurde eine Quest schon öfter erledigt, verschwindet sie überall, bleibt aber in der Chronik. Nochmal löschen entfernt sie auch dort.
function Remove-Quest($liste, $q) {
    if (-not $q.beendet -and @($q.erledigtTage | Where-Object { $_ }).Count) { $q | Add-Member beendet $true -Force } else { [void]$liste.Remove($q) }
}

# Alles Erledigte, neueste Tage zuerst: ein Eintrag je Quest und Tag.
function Get-Chronik($quests) {
    $(foreach ($q in $quests) {
        foreach ($t in (@($q.erledigtTage) + $q.erledigtAm | Where-Object { $_ } | Sort-Object -Unique)) { [pscustomobject]@{ tag = $t; quest = $q } }
    }) | Sort-Object @{ e = { $_.tag }; Descending = $true }, @{ e = { $_.quest.zeit } }, @{ e = { $_.quest.titel } }
}

function Test-SerieAmTag($q, [datetime]$tag) {
    $start = ConvertFrom-Tag $q.datum
    if ($tag -lt $start) { return $false }
    if ($q.bis -and $tag -gt (ConvertFrom-Tag $q.bis)) { return $false }
    $n = [Math]::Max(1, [int]$q.abstand); $monate = ($tag.Year - $start.Year) * 12 + $tag.Month - $start.Month
    switch ($q.wiederholung) {
        'taeglich'     { return ($tag - $start).Days % $n -eq 0 }
        'werktags'     { return ($tag.DayOfWeek -notin 'Saturday', 'Sunday') }
        'woechentlich' { return ($tag - $start).Days % (7 * $n) -eq 0 }
        'monatlich'    { return ($monate % $n -eq 0 -and $tag.Day -eq [Math]::Min($start.Day, [datetime]::DaysInMonth($tag.Year, $tag.Month))) }
        'jaehrlich'    { return ($monate % (12 * $n) -eq 0 -and $tag.Day -eq [Math]::Min($start.Day, [datetime]::DaysInMonth($tag.Year, $tag.Month))) }
    }
    return $false
}

# Was steht an einem Tag in der Leiste? Offenes von früher wandert automatisch auf heute.
function Get-TagesQuests($quests, [datetime]$tag, [datetime]$heute) {
    $t = ConvertTo-Tag $tag; $h = ConvertTo-Tag $heute
    $nr = 0
    $treffer = foreach ($q in $quests) {
        $nr++
        if ($q.beendet) { continue }
        $fertig = $false; $bereich = $null
        $offenHeute = $t -eq $h -and [string]::CompareOrdinal($q.datum, $h) -le 0
        if ($q.wiederholung -eq 'nachErledigung') {
            if ($offenHeute -or ($q.datum -eq $t -and [string]::CompareOrdinal($t, $h) -gt 0)) { $bereich = if ($q.zeit) { 'Termine' } else { 'Aufgaben' } }
            elseif (@($q.erledigtTage) -contains $t) { $fertig = $true; $bereich = if ($q.zeit) { 'Termine' } else { 'Aufgaben' } }
        } elseif ($q.wiederholung) {
            $fertig = @($q.erledigtTage) -contains $t   # Erledigtes bleibt stehen, auch wenn der Rhythmus später geändert wurde
            if ($fertig -or (Test-SerieAmTag $q $tag)) {
                $bereich = if ($q.zeit) { 'Termine' } else { 'Aufgaben' }
            }
        } elseif ($q.erledigtAm) {
            $zeigen = if ([string]::CompareOrdinal($q.datum, $q.erledigtAm) -gt 0) { $q.datum } else { $q.erledigtAm }
            if ($zeigen -eq $t) { $fertig = $true; $bereich = if ($q.zeit) { 'Termine' } else { 'Aufgaben' } }
        } elseif (-not $q.datum) {
            continue   # ohne Tag: steht im Notizbuch
        } elseif ($q.datum -eq $t -and [string]::CompareOrdinal($t, $h) -ge 0) {
            $bereich = if ($q.zeit) { 'Termine' } else { 'Aufgaben' }
        } elseif ($t -eq $h -and [string]::CompareOrdinal($q.datum, $h) -lt 0) {
            $bereich = 'Noch offen'
        }
        if ($q.bonus -and $bereich) { $bereich = 'Bonusquests' }
        if ($bereich) { [pscustomobject]@{ quest = $q; bereich = $bereich; fertig = $fertig; nr = $nr } }
    }
    $treffer | Sort-Object @{ e = { [array]::IndexOf(@('Noch offen', 'Termine', 'Aufgaben', 'Bonusquests'), $_.bereich) } },
        @{ e = { if ($_.bereich -eq 'Noch offen') { $_.quest.datum } else { '' } } }, @{ e = { $_.quest.zeit } }, @{ e = { $_.fertig } }, nr
}

function Set-FertigFeld($q, [bool]$Fertig, [datetime]$Tag) {
    if ($q.wiederholung) {
        $t = ConvertTo-Tag $Tag
        $tage = @(@($q.erledigtTage) | Where-Object { $_ -and $_ -ne $t })
        if ($Fertig) { $tage += $t }
        $q.erledigtTage = $tage
        if ($q.wiederholung -eq 'nachErledigung') { $q.datum = ConvertTo-Tag $(if ($Fertig) { $Tag.AddDays([Math]::Max(1, $q.abstand)) } else { $Tag }) }
    } else { $q.erledigtAm = if ($Fertig) { ConvertTo-Tag (Get-Date) } else { '' } }
}
function Set-QuestFertig([string]$Id, [bool]$Fertig, [datetime]$Tag) {
    Edit-Quests {
        param($liste)
        $q = $liste | Where-Object { $_.id -eq $Id }
        if (-not $q) { throw "Keine Quest mit der ID $Id gefunden." }
        Set-FertigFeld $q $Fertig $Tag
    }
}
# --- Freitext (getippt oder diktiert) in Quests zerlegen -------------------------------------------
# "Heute Quest Fahrrad putzen und Pflanzen umtopfen, dann Bonusquest Eis essen"
$script:Wochentage = 'sonntag', 'montag', 'dienstag', 'mittwoch', 'donnerstag', 'freitag', 'samstag'
$script:Zahlwort = @{ eins = 1; ein = 1; zwei = 2; drei = 3; vier = 4; 'fünf' = 5; sechs = 6; sieben = 7; acht = 8; neun = 9; zehn = 10; elf = 11; 'zwölf' = 12 }

function Split-Freitext([string]$Text) {
    $wt = $script:Wochentage -join '|'
    $t = " $Text "
    # "Quest" beginnt immer etwas Neues. B/N/L = Bonus/normal/langfristig, Mehrzahl gilt bis zur nächsten Ansage.
    $t = [regex]::Replace($t, '(?i)\b(?:(bonus|normale|neue|haupt|langfristige)[\s-]*)?quest(s)?\b\s*[:.,]?', {
        param($m)
        $art = switch ($m.Groups[1].Value) { 'bonus' { 'B' } 'langfristige' { 'L' } default { 'N' } }
        if ($m.Groups[2].Success) { $art += '+' }
        "`n[$art] "
    })
    $t = $t -replace '(?i)(?<=[a-zäöüß])(?<!\b(?:dr|prof|st|nr|str|ca|bzw))[.!?;]+(?=\s)', "`n"
    $t = $t -replace '(?i)[,\s]\s*(?:und\s+)?(?:dann|danach|außerdem|ausserdem)\s', "`n"
    # "und"/Komma trennt nur nach einem Verb, einer Uhrzeit oder einem Tag, damit "Milch und Brot kaufen" ganz bleibt.
    $t = $t -creplace "(?<=\b[a-zäöüß]+(?:en|ern|eln|un)|[Uu]hr|\d:\d\d|\b[Aa]m (?i:$wt))(?:\s*,\s*(?:und\s+)?|\s+und\s+)", "`n"
    $t = $t -replace "(?i),\s*(?:und\s+)?(?=(?:heute|morgen|übermorgen|am\s+(?:$wt|\d{1,2}\.\s?\d{1,2}\.)|$wt|jeden|jedes|alle)\s)", "`n"
    $t -split "`n"
}

function ConvertFrom-Freitext([string]$Text, [datetime]$Standardtag) {
    $wt = $script:Wochentage -join '|'
    $zahl = '\d{1,2}|' + ($script:Zahlwort.Keys -join '|')
    $heute = (Get-Date).Date; $tag = $Standardtag.Date
    if ($tag -lt $heute) { $tag = $heute }
    $art = 'N'
    $ergebnis = foreach ($teil in (Split-Freitext $Text)) {
        $rest = " $($teil.Trim()) "; $zeit = ''; $ort = ''; $notiz = ''; $serie = ''; $abstand = 0; $eigenerTag = $null
        if ($rest -match '^ \[([BNL]\+?)\]') { $art = $Matches[1]; $rest = $rest.Substring($Matches[0].Length) }
        if ($rest -match '^(.*\S)\s+@\s*(.+?)\s*$') { $rest = "$($Matches[1]) "; $ort = $Matches[2] }

        if ($rest -match "(?i)\s(?:alle\s+($zahl)\s+tage)(?=[\s,])") {
            $serie = 'nachErledigung'
            $abstand = if ($Matches[1] -match '^\d') { [int]$Matches[1] } else { $script:Zahlwort[$Matches[1].ToLower()] }
            $rest = $rest -replace "(?i)\salle\s+($zahl)\s+tage(?=[\s,])", ' '
        } elseif ($rest -match "(?i)\salle\s+($zahl)\s+(wochen|monate|jahre)(?=[\s,])") {
            $m = $Matches; $serie = @{ wochen = 'woechentlich'; monate = 'monatlich'; jahre = 'jaehrlich' }[$m[2].ToLower()]
            $abstand = if ($m[1] -match '^\d') { [int]$m[1] } else { $script:Zahlwort[$m[1].ToLower()] }
            $rest = $rest.Replace($m[0], ' ')
        } elseif ($rest -match '(?i)\s(?:jedes\s+jahr|jährlich)(?=[\s,])') { $serie = 'jaehrlich'; $rest = $rest.Replace($Matches[0], ' ') }
        $ohneTag = $art -like 'L*'
        if ($rest -match '(?i)\s(?:irgendwann(?:\s+mal)?|langfristig|(?:ins|fürs|für\s+das)\s+notizbuch)(?=[\s,.:])') { $ohneTag = $true; $rest = $rest.Replace($Matches[0], ' ') }

        # Tag
        if ($rest -match "(?i)\s(?:(jeden\s+tag|täglich)|(?:jeden\s+($wt)))(?=[\s,])") {
            $rest = $rest.Replace($Matches[0], ' '); $eigenerTag = $heute
            if ($Matches[2]) {
                $serie = 'woechentlich'
                $eigenerTag = $heute.AddDays(([array]::IndexOf($script:Wochentage, $Matches[2].ToLower()) - [int]$heute.DayOfWeek + 7) % 7)
            } else { $serie = 'taeglich' }
        } elseif ($rest -match '(?i)(?<!\bam|\bjeden)\s(übermorgen|heute|morgen)(?=[\s,])') {
            $tag = $heute.AddDays(@{ heute = 0; morgen = 1; 'übermorgen' = 2 }[$Matches[1].ToLower()])
            $i = $rest.IndexOf($Matches[0]); $rest = $rest.Remove($i, $Matches[0].Length)
            if ($rest.Substring($i) -match '(?i)^\s(früh|morgen|vormittag|mittag|nachmittag|abend)(?=\s)') {
                $notiz = $script:De.TextInfo.ToTitleCase($Matches[1].ToLower()); $rest = $rest.Remove($i, $Matches[0].Length)
            }
        } elseif ($rest -match "(?i)(?:\sam|^)\s+(?:nächsten\s+)?($wt)(?=[\s,])") {
            $diff = ([array]::IndexOf($script:Wochentage, $Matches[1].ToLower()) - [int]$heute.DayOfWeek + 7) % 7
            if ($diff -eq 0) { $diff = 7 }
            $tag = $heute.AddDays($diff); $rest = $rest.Replace($Matches[0], ' ')
        } elseif ($rest -match '(?i)\s(?:am\s+)?(\d{1,2})\.\s?(\d{1,2})\.(\d{4})?(?=[\s,])') {
            $treffer = $Matches[0]; $mitJahr = [bool]$Matches[3]
            $jahr = if ($mitJahr) { [int]$Matches[3] } else { $heute.Year }
            try { $d = New-Object datetime $jahr, ([int]$Matches[2]), ([int]$Matches[1]) } catch { throw 'Dieses Datum gibt es nicht.' }
            if (-not $mitJahr -and $d -lt $heute) { $d = $d.AddYears(1) }
            $tag = $d; $rest = $rest.Replace($treffer, ' ')
        }

        # Uhrzeit
        $h = -1; $min = 0
        if ($rest -match '(?i)\s(?:um\s+)?([01]?\d|2[0-3]):([0-5]\d)(?:\s*uhr)?(?=[\s,])' -or
            $rest -match '(?i)\s(?:um\s+)?([01]?\d|2[0-3])\.([0-5]\d)\s*uhr(?=[\s,])' -or
            $rest -match '(?i)\s(?:um\s+)?([01]?\d|2[0-3])\s*uhr\s+([0-5]\d)(?=[\s,])') {
            $m = $Matches; $h = [int]$m[1]; $min = [int]$m[2]
        } elseif ($rest -match "(?i)\s(?:um\s+)?(halb|viertel\s+vor|viertel\s+nach)\s+($zahl)(?:\s*uhr)?(?=[\s,])" -or
            $rest -match "(?i)\s(?:um\s+)?()($zahl)\s*uhr(?=[\s,])") {
            $m = $Matches
            $h = if ($m[2] -match '^\d') { [int]$m[2] } else { $script:Zahlwort[$m[2].ToLower()] }
            # "halb drei" und "um 3 Uhr" meinen tagsüber den Nachmittag
            if ($h -ge 1 -and $h -le 4) { $h += 12 }
            if ($m[1] -match 'nach') { $min = 15 }
            elseif ($m[1]) { $h--; $min = if ($m[1] -match 'vor') { 45 } else { 30 } }
        }
        if ($h -ge 0 -and $h -le 23) {
            $rest = $rest.Replace($m[0], ' ')
            if ($notiz -in 'Nachmittag', 'Abend' -and $h -lt 12) { $h += 12 }
            $zeit = '{0:00}:{1:00}' -f $h, $min; $notiz = ''
        }

        # Füllwörter am Anfang weg, dann ersten Buchstaben groß
        $titel = ($rest -replace '\s+', ' ').Trim(' ', ',', '.', ':', '!', '?', '-')
        do {
            $vorher = $titel
            $titel = $titel -replace '(?i)^(?:also|und|dann|danach|auch|noch|dazu|außerdem|bitte|okay|äh|ähm|ich\s+(?:muss|möchte|will|soll|werde|habe)|(?:muss|möchte|will|soll)\s+ich|habe\s+ich)(?=[\s,.]|$)[\s,.]*', ''
        } while ($titel -ne $vorher)
        if (-not $titel) { continue }
        $titel = $titel.Substring(0, 1).ToUpper() + $titel.Substring(1)

        $datum = if ($null -ne $eigenerTag) { $eigenerTag } else { $tag }
        New-Quest -Titel $titel -Datum $(if (-not $ohneTag) { ConvertTo-Tag $datum }) -Zeit $(if (-not $ohneTag) { $zeit }) -Ort $ort -Notiz $notiz -Wiederholung $serie -Abstand $abstand -Bonus ($art -like 'B*')
        if ($art -notlike '*+') { $art = 'N' }
    }
    if (-not $ergebnis) { throw 'Da fehlt noch, was zu tun ist.' }
    $ergebnis
}
