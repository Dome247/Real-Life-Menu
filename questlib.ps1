# Gemeinsame Funktionen für quest.ps1 (Befehle) und Questleiste.ps1 (Fenster).
# Persönliche Daten liegen bewusst außerhalb des Programmordners, damit sie nie im Git-Repo landen.
# Für Tests über $env:QUEST_DATEI umlenkbar.

$script:QuestDatei = if ($env:QUEST_DATEI) { $env:QUEST_DATEI } else { Join-Path $HOME 'Questleiste-Daten\quests.json' }
[void][IO.Directory]::CreateDirectory((Split-Path $script:QuestDatei))
$script:Utf8 = New-Object System.Text.UTF8Encoding($false)
. (Join-Path $PSScriptRoot 'Sprache.ps1')
$script:Inv = [Globalization.CultureInfo]::InvariantCulture

function ConvertTo-Tag([datetime]$d) { $d.ToString('yyyy-MM-dd', $script:Inv) }
function ConvertFrom-Tag([string]$s) { [datetime]::ParseExact($s, 'yyyy-MM-dd', $script:Inv) }

function Get-DatenText {
    if (-not (Test-Path -LiteralPath $script:QuestDatei)) { return '' }
    $text = [IO.File]::ReadAllText($script:QuestDatei, $script:Utf8)
    if (-not $text.Trim()) { throw (L "quests.json ist leer. Letzter Stand liegt in quests.json.bak") }
    $text
}
function Get-Quests { $t = Get-DatenText; if ($t) { foreach ($q in (ConvertFrom-Json $t).quests) { $q } } }
function Get-Glossar { $t = Get-DatenText; if ($t) { foreach ($g in (ConvertFrom-Json $t).glossar) { if ($g) { $g } } } }
# Selbst festgelegte Kategorien: name, frage (so heißt das Feld in Quests) und ober (die Kategorie darüber)
function Get-Kategorien { $t = Get-DatenText; if ($t) { foreach ($k in (ConvertFrom-Json $t).kategorien) { if ($k) { $k } } } }
# Gourmet-Event: was an welchem Tag gegessen wurde
function Get-Gegessen { $t = Get-DatenText; if ($t) { foreach ($e in (ConvertFrom-Json $t).gegessen) { if ($e) { $e } } } }
function Get-MonatGegessen($liste, [datetime]$monat) { $m = $monat.ToString('yyyy-MM-', $script:Inv); $liste | Where-Object { $_.tag -like "$m*" } | ForEach-Object name | Select-Object -Unique }
# Je Lebensmittel und Monat zählt ein Eintrag, Zurücknehmen entfernt ihn.
function Set-Gegessen($el, [string]$name, [bool]$an, [datetime]$tag, [int]$punkte = 10) {
    $m = $tag.ToString('yyyy-MM-', $script:Inv); $da = @($el | Where-Object { $_.name -eq $name -and $_.tag -like "$m*" })
    if ($an) { if (-not $da.Count) { $el.Add([pscustomobject]@{ name = $name; tag = ConvertTo-Tag $tag; punkte = $punkte }) } }
    else { foreach ($e in $da) { [void]$el.Remove($e) } }
}
# Führt einen Block unter einer Sperre aus, damit Fenster und Befehle sich nicht überschreiben.
function Invoke-Gesperrt([scriptblock]$Block) {
    $sperre = New-Object System.Threading.Mutex($false, 'Local\QuestleisteDaten')
    $frei = $false
    try {
        try { $frei = $sperre.WaitOne(5000) } catch [System.Threading.AbandonedMutexException] { $frei = $true }
        if (-not $frei) { throw (L 'Die Aufgabenliste ist gerade gesperrt. Bitte nochmal versuchen.') }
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

# Lädt, ändert und speichert. Der Block bekommt Quests, Glossar, Kategorien, Gegessenes und gemessene Zeiten als List[object] und ändert sie direkt.
function Edit-Quests([scriptblock]$Aenderung) {
    Invoke-Gesperrt {
        $questListe = New-Object 'System.Collections.Generic.List[object]'
        $glossarListe = New-Object 'System.Collections.Generic.List[object]'
        foreach ($eintrag in @(Get-Quests)) { $questListe.Add($eintrag) }
        $vorher = @{}
        foreach ($eintrag in @(Get-Glossar)) { $glossarListe.Add($eintrag); $vorher[$eintrag.id] = ConvertTo-Json $eintrag -Compress }
        $kategorieListe = New-Object 'System.Collections.Generic.List[object]'
        foreach ($eintrag in @(Get-Kategorien)) { $kategorieListe.Add($eintrag) }
        $essListe = New-Object 'System.Collections.Generic.List[object]'
        foreach ($eintrag in @(Get-Gegessen)) { $essListe.Add($eintrag) }
        $zeitListe = New-Object 'System.Collections.Generic.List[object]'
        foreach ($eintrag in @(Get-Zeiten)) { $zeitListe.Add($eintrag) }
        $zeitWache = Get-Zeitwache $questListe $zeitListe
        & $Aenderung $questListe $glossarListe $kategorieListe $essListe $zeitListe
        Close-Zeiten $questListe $zeitListe $zeitWache
        # Neues und Geändertes merkt sich den Tag, das Glossar zeigt es zuerst.
        foreach ($eintrag in $glossarListe) { if ((ConvertTo-Json $eintrag -Compress) -cne $vorher[$eintrag.id]) { $eintrag | Add-Member stand (ConvertTo-Tag (Get-Date)) -Force } }
        Write-Daten (ConvertTo-Json -InputObject ([pscustomobject]@{ quests = $questListe.ToArray(); glossar = $glossarListe.ToArray(); kategorien = $kategorieListe.ToArray(); gegessen = $essListe.ToArray(); zeiten = $zeitListe.ToArray() }) -Depth 6)
    }
}

# Stellt einen früheren Stand her, aber nur, wenn seitdem nichts anderes geändert wurde.
function Restore-Daten([string]$Vorher, [string]$Nachher) {
    Invoke-Gesperrt {
        if ((Get-DatenText) -cne $Nachher) { throw (L 'Seitdem wurde schon etwas anderes geändert, Zurücknehmen geht nicht mehr.') }
        Write-Daten $(if ($Vorher) { $Vorher } else { '{"quests":[],"glossar":[]}' })
    }
}

function New-GlossarEintrag([string]$Titel, [string]$Kategorie, [string]$Text, [string]$Ort) {
    [pscustomobject]@{ id = [guid]::NewGuid().ToString('N').Substring(0, 6); titel = $Titel; kategorie = $(if ($Kategorie) { $Kategorie } else { 'Allgemein' }); text = $Text; ort = $Ort }
}

# --- Kategorien und Felder ---
# Jede Glossar-Kategorie kann in Quests ein Feld sein, benannt nach ihrer Frage. Kategorien mit gleicher Frage teilen sich eins.
# Wo und Wer stehen in der Quest als ort und wer, alle anderen Felder unter "angaben".
$script:Standardfragen = [ordered]@{ 'Besondere Orte' = 'Wo'; 'Besondere Personen' = 'Wer'; 'Orte' = 'Wo'; 'Personen' = 'Wer'; 'Allgemein' = '' }
# Kategorien lassen sich verschachteln: "ober" nennt die Kategorie darüber. Das Feld in Quests gehört immer der obersten.
function Get-Ober([string]$kategorie, $kl) { foreach ($k in $kl) { if ($k.name -eq $kategorie) { if ($k.ober -and $k.ober -ne $kategorie) { return [string]$k.ober }; return '' } }; '' }
function Get-Oberste([string]$kategorie, $kl) { $da = @($kategorie); while ($o = Get-Ober $kategorie $kl) { if ($o -in $da) { break }; $da += $o; $kategorie = $o }; $kategorie }
# Die Kategorie selbst und alles darunter
function Get-Teilbaum([string]$kategorie, $kl) {
    $da = New-Object 'System.Collections.Generic.List[string]'; $da.Add($kategorie)
    for ($i = 0; $i -lt $da.Count; $i++) { foreach ($k in $kl) { if ($k.ober -eq $da[$i] -and $k.name -notin $da) { $da.Add([string]$k.name) } } }
    $da.ToArray()
}
# Alle Kategorien in der Reihenfolge der Anzeige: name, tiefe, ober
function Get-Kategoriebaum($gl, $kl) {
    $namen = @(Get-KategorieNamen $gl $kl); $unter = @{}
    foreach ($n in $namen) {
        # Ein Kreis, zum Beispiel nach zwei Änderungen an PC und Handy, wird an dieser Stelle aufgelöst.
        $o = Get-Ober $n $kl; if ($o -and $o -in @(Get-Teilbaum $n $kl)) { $o = '' }
        if (-not $unter[$o]) { $unter[$o] = @() }; $unter[$o] += $n
    }
    $stapel = New-Object System.Collections.Stack; $wurzeln = @($unter['']); for ($i = $wurzeln.Count - 1; $i -ge 0; $i--) { $stapel.Push(@($wurzeln[$i], 0, '')) }
    while ($stapel.Count) {
        $x = $stapel.Pop(); [pscustomobject]@{ name = $x[0]; tiefe = $x[1]; ober = $x[2] }
        $kinder = @($unter[$x[0]] | Where-Object { $_ } | Sort-Object { Get-Anzeige $_ } -Descending); foreach ($k in $kinder) { $stapel.Push(@($k, ($x[1] + 1), $x[0])) }
    }
}
# Hängt eine Kategorie unter eine andere, leer macht sie wieder eigenständig.
function Set-Ober($ql, $gl, $kl, [string]$kategorie, [string]$ober) {
    $kategorie = Get-Kennung $kategorie; $ober = Get-Kennung $ober.Trim(); if ((Get-Ober $kategorie $kl) -eq $ober) { return }
    if ($script:Standardfragen.Contains($kategorie)) { throw (L '»{0}« bleibt eigenständig, sie gehört fest zu Real Life Menu.' (Get-Anzeige $kategorie)) }
    $teil = @(Get-Teilbaum $kategorie $kl); if ($ober -in $teil) { throw (L '»{0}« kann nicht unter sich selbst liegen.' (Get-Anzeige $kategorie)) }
    $frage = Get-Frage $kategorie $kl; $von = Get-FeldSchluessel $frage $kl
    $k = $kl | Where-Object { $_.name -eq $kategorie } | Select-Object -First 1
    if (-not $k) { $k = [pscustomobject]@{ name = $kategorie; frage = $frage }; $kl.Add($k) }
    if (-not $ober) { $k.frage = $frage }   # bisher vom Feld darüber geerbt
    $k | Add-Member -NotePropertyName ober -NotePropertyValue $ober -Force
    Move-Feldwerte $ql $von (Get-FeldSchluessel (Get-Frage $kategorie $kl) $kl) @($gl | Where-Object { $_.kategorie -in $teil } | ForEach-Object titel)
}
function Get-Frage([string]$kategorie, $kl) {
    $kategorie = Get-Oberste $kategorie $kl
    $k = $kl | Where-Object { $_.name -eq $kategorie } | Select-Object -First 1
    if ($k) { [string]$k.frage } elseif ($script:Standardfragen.Contains($kategorie)) { $script:Standardfragen[$kategorie] } else { $kategorie }
}
function Get-FeldSchluessel([string]$frage, $kl) {
    if (-not $frage) { '' } elseif ($frage -eq (Get-Frage 'Besondere Orte' $kl)) { 'ort' } elseif ($frage -eq (Get-Frage 'Besondere Personen' $kl)) { 'wer' } else { $frage }
}
function Get-KategorieNamen($gl, $kl) {
    @('Besondere Orte', 'Besondere Personen') + @(@($gl | ForEach-Object { [string]$_.kategorie }) + @($kl | ForEach-Object { [string]$_.name; [string]$_.ober }) | Where-Object { $_ -and $_ -notin 'Besondere Orte', 'Besondere Personen' } | Sort-Object -Unique)
}
# Alle Felder, die eine Quest haben kann: schluessel, frage, kategorien
function Get-Felder($gl, $kl) {
    $felder = [ordered]@{}
    foreach ($n in (Get-KategorieNamen $gl $kl)) {
        $frage = Get-Frage $n $kl
        if (-not $frage) { continue }
        $s = Get-FeldSchluessel $frage $kl
        if (-not $felder.Contains($s)) { $felder[$s] = [pscustomobject]@{ schluessel = $s; frage = $frage; kategorien = @() } }
        $felder[$s].kategorien += $n
    }
    $felder.Values
}
function Find-Feld([string]$text, $gl, $kl) {
    $t = Get-Kennung $text.Trim().TrimEnd('?', ':')
    $f = Get-Felder $gl $kl | Where-Object { $_.frage -eq $t -or $_.schluessel -eq $t -or $_.kategorien -contains $t } | Select-Object -First 1
    if (-not $f) { throw (L "Das Feld »{0}« gibt es noch nicht. Leg erst eine Kategorie dafür an." $t) }
    $f
}
function Get-Feldwert($q, [string]$s) { if ($s -in 'ort', 'wer') { [string]$q.$s } elseif ($q.angaben) { [string]$q.angaben.$s } else { '' } }
function Set-Feldwert($q, [string]$s, [string]$wert) {
    if ($s -in 'ort', 'wer') { $q | Add-Member -NotePropertyName $s.ToLower() -NotePropertyValue $wert -Force; return }
    if (-not $q.angaben) { if (-not $wert) { return }; $q | Add-Member -NotePropertyName angaben -NotePropertyValue ([pscustomobject]@{}) -Force }
    if ($wert) { $q.angaben | Add-Member -NotePropertyName $s -NotePropertyValue $wert -Force } else { $q.angaben.PSObject.Properties.Remove($s) }
}
# "Lisa, Jonas und Tom" -> einzelne Namen
function Get-Namen([string]$wer) { @($wer -split $script:UndMuster | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique) }
# Einzelne Werte eines Felds. Ein Ort ist immer nur einer, Dinge trennt nur das Komma ("Hammer und Meißel" bleibt ganz).
function Get-Werte([string]$s, [string]$text) {
    if ($s -eq 'wer') { Get-Namen $text }
    else { @($(if ($s -eq 'ort') { $text } else { $text -split '[,;]' }) | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique) }
}
function Get-AngabenNamen($q) { if ($q.angaben) { $q.angaben.PSObject.Properties | Where-Object { $_.Value } | ForEach-Object Name } }
# Wo, Wer und weitere Angaben als kurze Texte
function Get-AngabenTexte($q) { $q.ort; $q.wer; foreach ($n in (Get-AngabenNamen $q)) { "${n}: $($q.angaben.$n)" } }
# Felder, die eine Quest zeigt: die für sie gewählten (sonst Wo und Wer) und alle ausgefüllten
function Get-QuestFelder($q, $felder) {
    $wahl = if ($q.PSObject.Properties['zeigen']) { @($q.zeigen) } else { 'ort', 'wer' }
    foreach ($f in $felder) { if ($f.schluessel -in $wahl -or (Get-Feldwert $q $f.schluessel)) { $f } }
    foreach ($n in (Get-AngabenNamen $q)) { if ($n -notin @($felder | ForEach-Object schluessel)) { [pscustomobject]@{ schluessel = $n; frage = $n; kategorien = @() } } }
}
function Set-FeldSichtbar($q, [string]$s, [bool]$an, $felder) {
    $wahl = @(Get-QuestFelder $q $felder | ForEach-Object schluessel | Where-Object { $_ -ne $s })
    if ($an) { $wahl += $s } else { Set-Feldwert $q $s '' }
    $q | Add-Member -NotePropertyName zeigen -NotePropertyValue ([string[]]$wahl) -Force
}
# Verschiebt Werte in ein anderes Feld, wenn sich Kategorie oder Frage ändern. $titel: nur diese Einträge, $null: alles.
function Move-Feldwerte($ql, [string]$von, [string]$nach, $titel) {
    if (-not $von -or -not $nach -or $von -eq $nach) { return }
    foreach ($q in $ql) {
        if ($null -eq $titel -and @($q.zeigen) -contains $von) { $q.zeigen = [string[]]@(@($q.zeigen | Where-Object { $_ -ne $von }) + $nach | Select-Object -Unique) }
        $werte = @(Get-Werte $von (Get-Feldwert $q $von))
        $mit = @($werte | Where-Object { $w = $_; $null -eq $titel -or $w -in $titel -or ($von -eq 'ort' -and ($titel | Where-Object { (Get-Ortskennung $_) -eq (Get-Ortskennung $w) })) })
        if (-not $mit.Count) { continue }
        $ziel = Get-Feldwert $q $nach
        if ($nach -eq 'ort' -and ($ziel -or $mit.Count -gt 1)) { continue }   # Es gibt nur einen Ort, der Wert bleibt dann, wo er ist.
        Set-Feldwert $q $nach (@(@(Get-Werte $nach $ziel) + $mit | Select-Object -Unique) -join ', ')
        Set-Feldwert $q $von (@($werte | Where-Object { $_ -notin $mit }) -join ', ')
    }
}
function Set-EintragKategorie($ql, $gl, $kl, $g, [string]$kategorie) {
    $kategorie = Get-Kennung $kategorie
    if (-not $kategorie -or $g.kategorie -ceq $kategorie) { return }
    $von = Get-FeldSchluessel (Get-Frage $g.kategorie $kl) $kl
    $g.kategorie = $kategorie
    Move-Feldwerte $ql $von (Get-FeldSchluessel (Get-Frage $kategorie $kl) $kl) @($g.titel)
}
# Welche anderen Kategorien stehen im selben Feld?
function Get-Mitnutzer($gl, $kl, [string]$kategorie, [string]$s) { @(Get-KategorieNamen $gl $kl | Where-Object { $_ -ne $kategorie -and (Get-FeldSchluessel (Get-Frage $_ $kl) $kl) -eq $s }) }
function Set-Frage($ql, $gl, $kl, [string]$kategorie, [string]$frage) {
    $frage = $frage.Trim().TrimEnd('?', ':', ' ')
    if ($frage) { $frage = $frage.Substring(0, 1).ToUpper() + $frage.Substring(1) }
    $frage = Get-Kennung $frage; $kategorie = Get-Kennung $kategorie
    if ($frage -in 'Titel', 'Wann', 'Uhrzeit', 'Wiederholung' -or $frage -in (L 'Titel'), (L 'Wann'), (L 'Uhrzeit'), (L 'Wiederholung')) { throw (L "»{0}« gibt es in jeder Quest schon." $frage) }
    $setze = {
        param($name, $wert)
        $k = $kl | Where-Object { $_.name -eq $name } | Select-Object -First 1
        if ($k) { $k.frage = $wert } else { $kl.Add([pscustomobject]@{ name = $name; frage = $wert }) }
    }
    if (Get-Ober $kategorie $kl) { return }   # das Feld bestimmt die Kategorie darüber
    $teil = @(Get-Teilbaum $kategorie $kl); $s = Get-FeldSchluessel (Get-Frage $kategorie $kl) $kl
    $mit = @(if ($s) { Get-Mitnutzer $gl $kl $kategorie $s | Where-Object { $_ -notin $teil } })
    if ($kategorie -in 'Besondere Orte', 'Besondere Personen') {
        if (-not $frage) { $frage = $script:Standardfragen[$kategorie] }
        $belegt = Get-KategorieNamen $gl $kl | Where-Object { $_ -ne $kategorie -and $_ -notin $mit -and (Get-Frage $_ $kl) -eq $frage } | Select-Object -First 1
        if ($belegt) { throw (L "»{0}« heißt schon das Feld von »{1}«." (Get-Anzeige $frage) (Get-Anzeige $belegt)) }
        # Wer sich das Feld teilt, zieht mit um.
        foreach ($n in @($kategorie) + $mit) { if (-not (Get-Ober $n $kl)) { & $setze $n $frage } }
        return
    }
    & $setze $kategorie $frage
    Move-Feldwerte $ql $s (Get-FeldSchluessel $frage $kl) $(if ($mit.Count -or $s -in 'ort', 'wer') { , @($gl | Where-Object { $_.kategorie -in $teil } | ForEach-Object titel) })
}
function Rename-Kategorie($ql, $gl, $kl, [string]$alt, [string]$neu) {
    $neu = Get-Kennung $neu
    if ($script:Standardfragen.Contains($alt)) { throw (L "»{0}« lässt sich nicht umbenennen." (Get-Anzeige $alt)) }
    $s = Get-FeldSchluessel (Get-Frage $alt $kl) $kl
    $teil = @(Get-Teilbaum $alt $kl); $mit = @(if ($s) { Get-Mitnutzer $gl $kl $alt $s | Where-Object { $_ -notin $teil } })
    $titel = @($gl | Where-Object { $_.kategorie -in $teil } | ForEach-Object titel)
    foreach ($g in $gl) { if ($g.kategorie -eq $alt) { $g.kategorie = $neu } }
    $k = $kl | Where-Object { $_.name -eq $alt } | Select-Object -First 1
    if ($k) { if ($neu -ne $alt -and ($kl | Where-Object { $_.name -eq $neu })) { [void]$kl.Remove($k) } else { $k.name = $neu } }
    foreach ($x in $kl) { if ($x.ober -eq $alt) { $x.ober = $neu } }
    Move-Feldwerte $ql $s (Get-FeldSchluessel (Get-Frage $neu $kl) $kl) $(if ($mit.Count) { , $titel })
}
# Was darunter lag, rückt eine Ebene hoch.
function Remove-Kategorie($kl, [string]$name) {
    $ober = Get-Ober $name $kl; foreach ($x in $kl) { if ($x.ober -eq $name) { if (-not $ober) { $x.frage = Get-Frage $name $kl }; $x.ober = $ober } }
    foreach ($k in @($kl | Where-Object { $_.name -eq $name })) { [void]$kl.Remove($k) }
}
# Legt für neue Namen aus den Feldern Glossareinträge an und liefert sie. Orte kommen nicht von selbst dazu, sie sind oft nur eine Adresse.
function Add-FeldEintraege($gl, $kl, $q) {
    foreach ($f in @(Get-Felder $gl $kl)) {
        if ($f.schluessel -eq 'ort') { continue }
        foreach ($n in (Get-Werte $f.schluessel (Get-Feldwert $q $f.schluessel))) {
            if (-not ($gl | Where-Object { $_.titel -eq $n })) { $gl.Add((New-GlossarEintrag $n $f.kategorien[0] '')); $n }
        }
    }
}

# --- Orte ---
# Vergleichsform eines Ortsnamens: "zu Hause", "daheim" und "Zuhause" sind dasselbe, ebenso "bei Lisa" und "Lisa".
function Get-Sterne($g) { $n = 0; [void][int]::TryParse([string]$g.sterne, [ref]$n); if ($n -ge 1 -and $n -le 5) { $n } else { 0 } }
function Get-SterneText($g) { $n = Get-Sterne $g; if ($n) { ([string][char]0x2605) * $n + ([string][char]0x2606) * (5 - $n) } }
function Set-Sterne($g, [int]$n) { if ($n -ge 0 -and $n -le 5) { $g | Add-Member sterne $n -Force } }
function Get-Ortskennung([string]$text) {
    $t = $text.Trim().ToLower() -replace '^(?:nach|zu|zum|zur|bei|beim|im|in|am|an)\s+', '' -replace '^(?:meinem|mein|meiner|meine|der|dem|den)\s+', '' -replace '[^\w]', ''
    if ($t -in 'hause', 'zuhause', 'daheim', 'mir', 'home', 'athome', 'maison', 'àlamaison', 'chezmoi', 'casa', 'encasa', 'acasa', 'dom', 'wdomu', 'дом', 'дома', '家', '在家', '家里') { 'zuhause' } else { $t }
}
function Find-BesondererOrt([string]$text) {
    if (-not $text.Trim()) { return }
    # Wird bei jedem Zeichnen der Karte gebraucht, deshalb nur nach Änderungen neu lesen.
    $stand = [IO.File]::GetLastWriteTimeUtc($script:QuestDatei).Ticks
    if ($script:ortsStand -ne $stand) { $script:besondereOrte = @(Get-Glossar | Where-Object { $_.ort }); $script:ortsStand = $stand }
    $k = Get-Ortskennung $text
    $script:besondereOrte | Where-Object { (Get-Ortskennung $_.titel) -eq $k } | Select-Object -First 1
}
# Wohin die Karte führt: der eingetragene Ort, sonst die erste beteiligte Person mit Adresse.
function Get-Zielort($q) {
    if ($q.ort) { return [string]$q.ort }
    foreach ($n in (Get-Namen $q.wer)) { $b = Find-BesondererOrt $n; if ($b) { return [string]$b.titel } }
}
# Kommt ein Glossareintrag in der Quest vor?
function Test-Bezug($q, [string]$titel) {
    if ($q.ort -and (Get-Ortskennung $q.ort) -eq (Get-Ortskennung $titel)) { return $true }
    if ((Get-Namen $q.wer) -contains $titel) { return $true }
    foreach ($n in (Get-AngabenNamen $q)) { if ((Get-Werte $n $q.angaben.$n) -contains $titel) { return $true } }
    $false
}
# Wie Test-Bezug, dazu Quests, die den Eintrag nur im Titel nennen, zum Beispiel "Geburtstag von Lisa"
function Test-Nennung($q, [string]$titel) {
    if (Test-Bezug $q $titel) { return $true }
    $cjk = Test-Schriftzeichen $titel; if ($titel.Length -le 2 -and -not $cjk) { return $false }   # Chinesisch kennt keine Wortgrenzen
    $q.titel -match $(if ($cjk) { [regex]::Escape($titel) } else { "(?i)(?<!\w)$([regex]::Escape($titel))(?!\w)" })
}
# Wird ein Eintrag umbenannt, ziehen die Quests mit.
function Rename-Bezug($ql, $eintrag, [string]$alt) {
    if ($eintrag.titel -ceq $alt) { return }
    foreach ($q in $ql) {
        if (-not (Test-Bezug $q $alt)) { continue }
        if ($q.ort -and (Get-Ortskennung $q.ort) -eq (Get-Ortskennung $alt)) { $q.ort = $eintrag.titel }
        foreach ($s in @('wer') + @(Get-AngabenNamen $q)) {
            $werte = @(Get-Werte $s (Get-Feldwert $q $s))
            if ($werte -contains $alt) { Set-Feldwert $q $s (@($werte | ForEach-Object { if ($_ -eq $alt) { $eintrag.titel } else { $_ } }) -join ', ') }
        }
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
# Ein Ereignis über mehrere Tage am Stück (Urlaub, Ausflug): gespeichert als täglicher Termin mit letztem Tag, gezeigt als geplant.
# Wie "istZeitraum" bis "gruppe" in logik.js, Änderungen immer in beiden.
function Test-Zeitraum($q) { [bool]($q.wiederholung -eq 'taeglich' -and [int]$q.abstand -le 1 -and $q.bis -and (Test-Termin $q)) }
function Get-WiederholText($q) {
    if (Test-Zeitraum $q) { return (L "bis {0}" $((ConvertFrom-Tag $q.bis).ToString((L 'ddd, d. MMM'), $script:Kultur))) }
    $n = [int]$q.abstand
    if ($n -gt 1) {
        switch ($q.wiederholung) { 'taeglich' { return (L "alle {0} Tage" $n) } 'woechentlich' { return (L "alle {0} Wochen" $n) } 'monatlich' { return (L "alle {0} Monate" $n) } 'jaehrlich' { return (L "alle {0} Jahre" $n) } }
    }
    switch ($q.wiederholung) {
        'taeglich' { (L 'täglich') } 'werktags' { (L 'werktags') } 'woechentlich' { (L 'wöchentlich') } 'monatlich' { (L 'monatlich') } 'jaehrlich' { (L 'jährlich') }
        'nachErledigung' { if ($n -eq 1) { (L 'am Tag nach dem Abhaken wieder') } elseif ($n -eq 7) { (L '1 Woche nach dem Abhaken wieder') } elseif ($n % 7 -eq 0) { (L "{0} Wochen nach dem Abhaken wieder" $($n / 7)) } else { (L "{0} Tage nach dem Abhaken wieder" $n) } }
        default { (L 'einmalig') }
    }
}
# Jährliches, dessen Datum wandert, trägt in "regel", wie es berechnet wird:
#   ostern+39 = Tage ab Ostersonntag, advent-14 = Tage ab dem ersten Advent, 5.2.0 = zweiter Sonntag im Mai (Monat.wievielter.Wochentag, 0 = Sonntag)
# Wie "regelTag" in logik.js, Änderungen immer in beiden.
function Get-Regeltag([string]$regel, [int]$jahr) {
    if ($regel -match '^(0?[1-9]|1[0-2])\.([1-5])\.([0-6])$') {
        $monat = [int]$Matches[1]; $wievielter = [int]$Matches[2]; $wochentag = [int]$Matches[3]; $erster = [datetime]::new($jahr, $monat, 1)
        return $erster.AddDays(($wochentag - [int]$erster.DayOfWeek + 7) % 7 + 7 * ($wievielter - 1))
    }
    if ($regel -notmatch '^(ostern|advent)([+-]\d{1,3})?$') { return }
    $tage = [int]$Matches[2]
    if ($Matches[1] -eq 'advent') { $t = [datetime]::new($jahr, 11, 27); return $t.AddDays((7 - [int]$t.DayOfWeek) % 7 + $tage) }
    # Ostersonntag nach dem gregorianischen Kalender
    $r = { param($x, $y) [int][Math]::Floor($x / $y) }
    $a = $jahr % 19; $b = & $r $jahr 100; $c = $jahr % 100; $h = (19 * $a + $b - (& $r $b 4) - (& $r ($b - (& $r ($b + 8) 25) + 1) 3) + 15) % 30
    $l = (32 + 2 * ($b % 4) + 2 * (& $r $c 4) - $h - $c % 4) % 7; $m = & $r ($a + 11 * $h + 22 * $l) 451; $s = $h + $l - 7 * $m + 114
    [datetime]::new($jahr, (& $r $s 31), $s % 31 + 1).AddDays($tage)
}
# Gilt nur, solange das Startdatum selbst zur Regel passt. Wer den Tag von Hand ändert, bekommt ein festes Datum.
function Test-Regel($q) { [bool]($q.regel -and $q.wiederholung -eq 'jaehrlich' -and (Get-Regeltag $q.regel ([int]$q.datum.Substring(0, 4))) -eq (ConvertFrom-Tag $q.datum)) }
# Erster Tag einer festen Serie ab $ab, oder nichts, wenn sie vorher endet.
function Get-NaechsterTermin($q, [datetime]$ab) {
    $start = ConvertFrom-Tag $q.datum; $n = [Math]::Max(1, [int]$q.abstand); $ab = $ab.Date
    $tag = $start
    if ($start -lt $ab -and (Test-Regel $q)) {
        $jahr = $start.Year + [int][Math]::Floor(($ab.Year - $start.Year) / $n) * $n
        do { $tag = Get-Regeltag $q.regel $jahr; $jahr += $n } while ($tag -lt $ab)
    } elseif ($start -lt $ab) {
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
# Wann ist eine Quest das nächste Mal dran? Heute Abgehaktes zählt erst wieder beim Termin danach. Nichts heißt: vorbei.
function Get-NaechsterTag($q, [datetime]$heute) {
    if (-not $q.datum) { return }
    if (-not (Test-FesteSerie $q)) { return ConvertFrom-Tag $q.datum }
    Get-NaechsterTermin $q $heute.AddDays($(if (@($q.erledigtTage) -contains (ConvertTo-Tag $heute)) { 1 } else { 0 }))
}
# Gehört das unter "Demnächst"? Was sich jeden Tag oder jede Woche wiederholt, wäre dort nur im Weg. Ein Zeitraum zählt an seinem ersten Tag.
function Test-Ausblick($q, [datetime]$tag) {
    if (Test-Zeitraum $q) { return $q.datum -eq (ConvertTo-Tag $tag) }
    -not $q.wiederholung -or $q.wiederholung -eq 'jaehrlich' -or ($q.wiederholung -in 'woechentlich', 'monatlich' -and $q.abstand -gt 1)
}
# Rubrik im Questbuch. Oben steht, was gerade dran ist, Vergangenes ganz unten.
$script:Rubriken = 'Aktive Quests', 'Demnächst', 'Geplant', 'Bonusquests', 'Wiederkehrend', 'Notizbuch', 'Vergangene Termine'
function Get-Gruppe($q, [datetime]$heute) {
    if ($q.erledigtAm -or $q.beendet) { return 'Erledigt' }   # steht in der Chronik
    if (-not $q.datum) { return 'Notizbuch' }
    $tag = Get-NaechsterTag $q $heute
    if (-not $tag -or ($tag -lt $heute -and -not $q.wiederholung -and (Test-Termin $q))) { return 'Vergangene Termine' }
    if ($q.bonus) { return 'Bonusquests' }
    if ($tag -le $heute) { return 'Aktive Quests' }
    if (($tag - $heute).Days -le 14 -and (Test-Ausblick $q $tag)) { return 'Demnächst' }
    if (-not $q.wiederholung -or (Test-Zeitraum $q)) { 'Geplant' } else { 'Wiederkehrend' }
}
# $ab legt den ersten Tag fest. Ohne ihn bleibt der bisherige Rhythmus so weit wie möglich erhalten.
function Set-Wiederholung($q, [string]$art, [int]$abstand, [string]$ab) {
    if ($art -and $art -notin $script:Wiederholungen) { throw (L "Die Wiederholung '{0}' kenne ich nicht." $art) }
    if ($abstand -lt 0 -or $abstand -gt 999) { throw (L 'Der Abstand muss zwischen 1 und 999 liegen.') }
    if ($art -eq 'nachErledigung' -and $abstand -lt 1) { throw (L 'Nach wie vielen Tagen soll die Quest wiederkommen?') }
    if ($art -in '', 'werktags' -or ($abstand -eq 1 -and $art -ne 'nachErledigung')) { $abstand = 0 }
    $heute = (Get-Date).Date; $h = ConvertTo-Tag $heute
    if (-not $q.PSObject.Properties['erledigtTage']) { $q | Add-Member erledigtTage @() }   # Einträge vom Handy haben das Feld manchmal nicht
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
# Von selbst Termin: alles mit Uhrzeit und alles Jährliche wie Geburtstage. Gespeichert wird nur, was davon abweicht.
function Test-TerminAuto($q) { [bool]($q.zeit -or $q.wiederholung -eq 'jaehrlich') }
function Set-Termin($q, [bool]$an) { $q | Add-Member termin $(if ($an -ne (Test-TerminAuto $q)) { $an }) -Force }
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
        'jaehrlich'    { if ($q.regel -and (Test-Regel $q)) { return (($tag.Year - $start.Year) % $n -eq 0 -and $tag.Date -eq (Get-Regeltag $q.regel $tag.Year)) }; return ($monate % (12 * $n) -eq 0 -and $tag.Day -eq [Math]::Min($start.Day, [datetime]::DaysInMonth($tag.Year, $tag.Month))) }
    }
    return $false
}

# Termine gehören zu ihrem Tag, Aufgaben bleiben stehen, bis sie abgehakt sind. Die eigene Wahl geht vor.
function Test-Termin($q) { if ($null -ne $q.termin) { [bool]$q.termin } else { Test-TerminAuto $q } }
# --- Suche und Reihenfolge im Glossar ---
# Alle Wörter müssen vorkommen, Groß- und Kleinschreibung und Akzente zählen nicht. 0 heißt kein Treffer, sonst je höher, desto besser.
function Get-Trefferwert([string]$suche, [string]$titel, [string]$rest) {
    $ci = $script:Kultur.CompareInfo; $o = [Globalization.CompareOptions]'IgnoreCase, IgnoreNonSpace'; $wert = 0
    foreach ($wort in @($suche -split '\s+' | Where-Object { $_ })) {
        $i = $ci.IndexOf($titel, $wort, $o)
        if ($i -eq 0) { $wert += 100 } elseif ($i -gt 0) { $wert += 10 } elseif ($ci.IndexOf($rest, $wort, $o) -ge 0) { $wert += 1 } else { return 0 }
    }
    $wert
}
# Was ist gerade wichtig? Zuerst Einträge, die in den nächsten 14 Tagen in einer Quest vorkommen, dann kürzlich Geändertes.
# Liefert zu jeder ID rang (klein ist wichtig) und grund, Unwichtiges fehlt.
function Get-GlossarRang($gl, $ql, [datetime]$heute) {
    $h = ConvertTo-Tag $heute; $rang = @{}
    $bald = @(foreach ($q in $ql) {
        if ($q.beendet -or $q.erledigtAm -or -not $q.datum) { continue }
        $tag = if (Test-FesteSerie $q) { Get-NaechsterTermin $q $heute.AddDays($(if (@($q.erledigtTage) -contains $h) { 1 } else { 0 })) }
        elseif ([string]::CompareOrdinal($q.datum, $h) -ge 0) { ConvertFrom-Tag $q.datum }
        elseif (-not $q.wiederholung -and (Test-Termin $q)) { $null } else { $heute }
        if ($tag -and ($tag - $heute).Days -le 14) { [pscustomobject]@{ quest = $q; tag = $tag; tage = ($tag - $heute).Days; texte = ''; wo = '' } }
    }) | Sort-Object tage, { $_.quest.zeit }
    # Genau verglichen wird nur, wo der Name überhaupt vorkommt. Sonst dauert das bei hundert Einträgen über eine Sekunde.
    $bald = @($bald | Where-Object { $_ }); foreach ($b in $bald) { $q = $b.quest; $b.texte = "$($q.titel)`n$($q.wer)`n$(@(foreach ($n in (Get-AngabenNamen $q)) { $q.angaben.$n }) -join "`n")"; $b.wo = if ($q.ort) { Get-Ortskennung $q.ort } }
    foreach ($g in $gl) {
        $name = [string]$g.titel; $wo = Get-Ortskennung $name; $e = $null
        foreach ($b in $bald) { if ((($b.wo -and $b.wo -eq $wo) -or $b.texte.IndexOf($name, [StringComparison]::InvariantCultureIgnoreCase) -ge 0) -and (Test-Nennung $b.quest $name)) { $e = $b; break } }
        if ($e) {
            $wann = switch ($e.tage) { 0 { (L 'Heute') } 1 { (L 'Morgen') } default { $e.tag.ToString((L 'ddd, d. MMM'), $script:Kultur) } }
            $rang[$g.id] = [pscustomobject]@{ rang = $e.tage; grund = "$wann · $($e.quest.titel)" }
        } elseif ($g.stand -and $g.quelle -ne 'google') {   # sonst verdrängen hundert Rezensionen alles andere
            $alter = [Math]::Max(0, ($heute - (ConvertFrom-Tag $g.stand)).Days)
            if ($alter -le 14) { $rang[$g.id] = [pscustomobject]@{ rang = 20 + $alter; grund = (L 'Vor Kurzem geändert') } }
        }
    }
    $rang
}
# Die Gruppe "Aktuell": bis zu 6 wichtige Einträge und 2 andere, die jeden Tag wechseln.
function Get-Aktuelle($gl, $rang, [datetime]$heute) {
    $gl = @($gl); if ($gl.Count -lt 8) { return }   # so wenig überblickt man auch so
    $wichtig = @($gl | Where-Object { $rang[$_.id] } | Sort-Object { $rang[$_.id].rang }, titel | Select-Object -First 6)
    foreach ($g in $wichtig) { [pscustomobject]@{ eintrag = $g; grund = $rang[$g.id].grund } }
    $rest = @($gl | Where-Object { -not $rang[$_.id] } | Sort-Object titel); if (-not $rest.Count) { return }
    $start = 2 * [int]($heute - [datetime]'2020-01-01').Days
    foreach ($i in @(($start % $rest.Count), (($start + 1) % $rest.Count) | Select-Object -Unique)) { [pscustomobject]@{ eintrag = $rest[$i]; grund = (L 'Wieder mal ansehen') } }
}

# Was steht an einem Tag in der Leiste? Offene Aufgaben von früher stehen heute, mit -MitOffenen auch an allen Tagen danach.
function Get-TagesQuests($quests, [datetime]$tag, [datetime]$heute, [switch]$MitOffenen) {
    $t = ConvertTo-Tag $tag; $h = ConvertTo-Tag $heute
    $nr = 0
    $treffer = foreach ($q in $quests) {
        $nr++
        if ($q.beendet) { continue }
        $fertig = $false; $bereich = $null; $art = if (Test-Termin $q) { 'Termine' } else { 'Aufgaben' }
        $offenHeute = ($t -eq $h -or ($MitOffenen -and $art -eq 'Aufgaben' -and [string]::CompareOrdinal($t, $h) -gt 0)) -and [string]::CompareOrdinal($q.datum, $h) -le 0
        if ($q.wiederholung -eq 'nachErledigung') {
            if ($offenHeute -or ($q.datum -eq $t -and [string]::CompareOrdinal($t, $h) -gt 0)) { $bereich = $art }
            elseif (@($q.erledigtTage) -contains $t) { $fertig = $true; $bereich = $art }
        } elseif ($q.wiederholung) {
            $fertig = @($q.erledigtTage) -contains $t   # Erledigtes bleibt stehen, auch wenn der Rhythmus später geändert wurde
            if ($fertig -or (Test-SerieAmTag $q $tag)) {
                $bereich = $art
            }
        } elseif ($q.erledigtAm) {
            $zeigen = if ([string]::CompareOrdinal($q.datum, $q.erledigtAm) -gt 0) { $q.datum } else { $q.erledigtAm }
            if ($zeigen -eq $t) { $fertig = $true; $bereich = $art }
        } elseif (-not $q.datum) {
            continue   # ohne Tag: steht im Notizbuch
        } elseif ($art -eq 'Termine') {
            if ($q.datum -eq $t) { $bereich = $art }   # auch vergangene bleiben an ihrem Tag sichtbar
        } elseif ($offenHeute -or ($q.datum -eq $t -and [string]::CompareOrdinal($t, $h) -gt 0) -or
            ($MitOffenen -and [string]::CompareOrdinal($t, $h) -gt 0 -and [string]::CompareOrdinal($q.datum, $t) -lt 0)) {
            $bereich = $art
        }
        if ($q.bonus -and $bereich) { $bereich = 'Bonusquests' }
        if ($bereich) { [pscustomobject]@{ quest = $q; bereich = $bereich; fertig = $fertig; nr = $nr } }
    }
    $treffer | Sort-Object @{ e = { [array]::IndexOf(@('Termine', 'Aufgaben', 'Bonusquests'), $_.bereich) } }, @{ e = { $_.quest.zeit } }, @{ e = { $_.fertig } }, nr
}

function Set-FertigFeld($q, [bool]$Fertig, [datetime]$Tag) {
    $heute = (Get-Date).Date
    if ($q.wiederholung) {
        # Eine längst fällige Aufgabe steht auch unter morgen, abgehakt wird sie trotzdem heute.
        if ($Fertig -and $q.wiederholung -eq 'nachErledigung' -and $Tag -gt $heute -and [string]::CompareOrdinal($q.datum, (ConvertTo-Tag $heute)) -le 0) { $Tag = $heute }
        $t = ConvertTo-Tag $Tag
        $tage = @(@($q.erledigtTage) | Where-Object { $_ -and $_ -ne $t })
        if ($Fertig) { $tage += $t }
        $q | Add-Member erledigtTage $tage -Force
        if ($q.wiederholung -eq 'nachErledigung') { $q.datum = ConvertTo-Tag $(if ($Fertig) { $Tag.AddDays([Math]::Max(1, $q.abstand)) } else { $Tag }) }
    } else {
        # Ein vergangener Termin war an seinem Tag, eine Aufgabe ist heute erledigt.
        $t = ConvertTo-Tag $heute
        $q.erledigtAm = if (-not $Fertig) { '' } elseif ($q.datum -and (Test-Termin $q) -and [string]::CompareOrdinal($q.datum, $t) -lt 0) { $q.datum } else { $t }
    }
}
function Set-QuestFertig([string]$Id, [bool]$Fertig, [datetime]$Tag) {
    Edit-Quests {
        param($liste)
        $q = $liste | Where-Object { $_.id -eq $Id }
        if (-not $q) { throw (L "Keine Quest mit der ID {0} gefunden." $Id) }
        Set-FertigFeld $q $Fertig $Tag
    }
}
# --- Zeitmessung ---
# Ein Eintrag je Durchgang: quest, titel, stand (laeuft, pause, fertig), seit (Beginn des laufenden Abschnitts), teile (Sekunden je Tag), geaendert.
# seit und geaendert sind Sekunden seit 1970, so passen PC und Handy zusammen. Es läuft immer nur eine Messung, eine neue hält die alte an.
# Wie "zeit..." in logik.js, Änderungen immer in beiden.
function Get-Zeiten { $t = Get-DatenText; if ($t) { foreach ($z in (ConvertFrom-Json $t).zeiten) { if ($z) { $z } } } }
function Get-Jetzt { [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() }
function Get-Zeitteile($z, [int64]$bis) {
    $summe = [ordered]@{}; foreach ($t in $z.teile) { if ($t) { $summe[[string]$t.tag] = [int64]$summe[[string]$t.tag] + [int64]$t.sek } }
    if ($z.stand -eq 'laeuft') {
        # Über Mitternacht zählt jeder Tag für sich.
        $von = [int64]$z.seit
        while ($von -lt $bis) {
            $tag = [DateTimeOffset]::FromUnixTimeSeconds($von).LocalDateTime.Date; $ende = [Math]::Min($bis, (New-Object DateTimeOffset $tag.AddDays(1)).ToUnixTimeSeconds())
            $k = ConvertTo-Tag $tag; $summe[$k] = [int64]$summe[$k] + $ende - $von; $von = $ende
        }
    }
    foreach ($k in @($summe.Keys)) { [pscustomobject]@{ tag = $k; sek = [int64]$summe[$k] } }
}
function Get-Zeitsumme($z, [int64]$bis) { $s = [int64]0; foreach ($t in @(Get-Zeitteile $z $bis)) { $s += $t.sek }; $s }
function Get-OffeneZeit($zeiten, [string]$quest) { $zeiten | Where-Object { $_ -and $_.quest -eq $quest -and $_.stand -ne 'fertig' } | Select-Object -First 1 }
function Set-Zeitstand($z, [string]$stand, [int64]$jetzt) { $z.teile = @(Get-Zeitteile $z $jetzt); $z.seit = $(if ($stand -eq 'laeuft') { $jetzt } else { 0 }); $z.stand = $stand; $z.geaendert = $jetzt }
# $was: start (auch weitermachen), pause, ende, abbruch (die Messung zählt nicht)
function Set-Zeit($zl, $q, [string]$was, [int64]$jetzt = (Get-Jetzt)) {
    $z = Get-OffeneZeit $zl $q.id
    if ($was -eq 'start') {
        if ($z -and $z.stand -eq 'laeuft') { return }
        foreach ($x in @($zl | Where-Object { $_.stand -eq 'laeuft' })) { Set-Zeitstand $x 'pause' $jetzt }
        if (-not $z) { $z = [pscustomobject]@{ id = [guid]::NewGuid().ToString('N').Substring(0, 8); quest = [string]$q.id; titel = [string]$q.titel; stand = 'pause'; seit = 0; teile = @(); geaendert = 0 }; $zl.Add($z) }
        Set-Zeitstand $z 'laeuft' $jetzt
    }
    elseif (-not $z) { return }
    elseif ($was -eq 'abbruch') { [void]$zl.Remove($z) }
    elseif ($was -eq 'ende') { $z.titel = [string]$q.titel; Set-Zeitstand $z 'fertig' $jetzt }
    elseif ($z.stand -eq 'laeuft') { Set-Zeitstand $z 'pause' $jetzt }
}
# Der Tag, an dem Beenden abhakt: heute, nur eine Serie von gestern, die über Mitternacht lief, an ihrem eigenen Tag.
function Get-Zeittag($z, $q, [datetime]$heute) {
    if (-not $z -or -not (Test-FesteSerie $q) -or (Test-SerieAmTag $q $heute)) { return $heute }
    $erster = @(Get-Zeitteile $z (Get-Jetzt))[0]; if ($erster -and (Test-SerieAmTag $q (ConvertFrom-Tag $erster.tag))) { ConvertFrom-Tag $erster.tag } else { $heute }
}
function Complete-Zeit($ql, $zl, [string]$id, [datetime]$heute) {
    $q = $ql | Where-Object { $_.id -eq $id }; if (-not $q) { throw (L "Keine Quest mit der ID {0} gefunden." $id) }
    $tagZ = Get-Zeittag (Get-OffeneZeit $zl $id) $q $heute; Set-Zeit $zl $q 'ende'; Set-FertigFeld $q $true $tagZ
}
# Wer eine Quest anderswo abhakt oder löscht, beendet damit auch ihre Messung. Verglichen wird, wie oft sie vorher erledigt war.
function Get-Erledigtzahl($q) { @(@($q.erledigtTage) + $q.erledigtAm | Where-Object { $_ }).Count }
function Get-Zeitwache($ql, $zl) { $w = @{}; foreach ($z in $zl) { if ($z.stand -ne 'fertig') { $w[[string]$z.quest] = Get-Erledigtzahl ($ql | Where-Object { $_.id -eq $z.quest }) } }; $w }
function Close-Zeiten($ql, $zl, $wache) {
    foreach ($z in @($zl | Where-Object { $_.stand -ne 'fertig' })) {
        $q = $ql | Where-Object { $_.id -eq $z.quest } | Select-Object -First 1
        if (-not $q -or $q.beendet -or ($wache.ContainsKey([string]$z.quest) -and (Get-Erledigtzahl $q) -gt $wache[[string]$z.quest])) { Set-Zeitstand $z 'fertig' (Get-Jetzt) }
    }
}
# Von Hand verbesserte Dauer, bei mehreren Tagen im gleichen Verhältnis
function Set-Zeitdauer($z, [int64]$sekunden) {
    $j = Get-Jetzt; $teileZ = @(Get-Zeitteile $z $j); $alt = Get-Zeitsumme $z $j; if (-not $teileZ.Count) { return }
    $rest = $sekunden; for ($i = $teileZ.Count - 1; $i -gt 0; $i--) { $n = [int64]$(if ($alt) { [Math]::Floor($sekunden * $teileZ[$i].sek / $alt) } else { 0 }); $teileZ[$i].sek = $n; $rest -= $n }
    $teileZ[0].sek = $rest; $z.teile = $teileZ; if ($z.stand -eq 'laeuft') { $z.seit = $j }; $z.geaendert = $j
}
# Gleichnamige Quests zählen zusammen, sonst stünde jeder Einkauf einzeln da. Der Schnitt nimmt nur beendete Durchgänge.
function Get-Zeitstatistik($zeiten, $quests, [string]$von, [string]$bis, [int64]$jetzt = (Get-Jetzt)) {
    $namen = @{}; foreach ($q in $quests) { $namen[[string]$q.id] = [string]$q.titel }; $je = [ordered]@{}; $tage = @{}; $summe = [int64]0
    foreach ($z in $zeiten) {
        if (-not $z) { continue }
        $titel = if ($namen[[string]$z.quest]) { $namen[[string]$z.quest] } else { [string]$z.titel }; $alleTeile = @(Get-Zeitteile $z $jetzt); $drin = @($alleTeile | Where-Object { [string]::CompareOrdinal($_.tag, $von) -ge 0 -and [string]::CompareOrdinal($_.tag, $bis) -le 0 })
        if (-not $drin.Count) { continue }
        $k = $titel.Trim().ToLowerInvariant(); if (-not $je.Contains($k)) { $je[$k] = [pscustomobject]@{ titel = $titel.Trim(); quest = ''; sek = [int64]0; anteil = 0.0; male = 0; dauer = [int64]0; schnitt = [int64]0 } }
        $e = $je[$k]; $e.quest = [string]$z.quest; foreach ($t in $drin) { $e.sek += $t.sek; $summe += $t.sek; $tage[$t.tag] = [int64]$tage[$t.tag] + $t.sek }
        if ($z.stand -eq 'fertig') { $e.male++; foreach ($t in $alleTeile) { $e.dauer += $t.sek } }
    }
    foreach ($e in $je.Values) { if ($summe) { $e.anteil = $e.sek / $summe }; if ($e.male) { $e.schnitt = [int64][Math]::Floor($e.dauer / $e.male + 0.5) } }
    [pscustomobject]@{ summe = $summe; tage = $tage; liste = @($je.Values | Sort-Object @{ e = { $_.sek }; Descending = $true }, titel) }
}
function Get-Zeittext([int64]$sek) {
    if ($sek -lt 60) { return (L '{0} Sek.' $sek) }
    $m = [int64][Math]::Floor($sek / 60 + 0.5); if ($m -lt 60) { (L '{0} Min.' $m) } elseif ($m % 60) { (L '{0} Std. {1} Min.' ([Math]::Floor($m / 60)) ($m % 60)) } else { (L '{0} Std.' ([Math]::Floor($m / 60))) }
}
function Get-Uhrtext([int64]$sek) { $h = [Math]::Floor($sek / 3600); $r = '{0:00}:{1:00}' -f [Math]::Floor($sek % 3600 / 60), ($sek % 60); if ($h) { "${h}:$r" } else { $r } }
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

# In anderen Sprachen: der ganze Satz ist der Titel, dazu Uhrzeit und "heute" oder "morgen".
function ConvertFrom-FreitextEinfach([string]$Text, [datetime]$Standardtag) {
    $heute = (Get-Date).Date; $tag = $Standardtag.Date; $zeit = ''; $rest = " $Text "
    if ($tag -lt $heute) { $tag = $heute }
    if ($rest -match '(?i)(?<!\d)([01]?\d|2[0-3])(?:[:：]([0-5]\d))?\s*([ap])\.?m\b\.?' -or $rest -match '(?<!\d)([01]?\d|2[0-3])[:：]([0-5]\d)(?!\d)()') {
        $m = $Matches; $h = [int]$m[1]
        if ($m[3] -eq 'p' -and $h -lt 12) { $h += 12 } elseif ($m[3] -eq 'a' -and $h -eq 12) { $h = 0 }
        $zeit = '{0:00}:{1:00}' -f $h, [int]$m[2]
        $rest = $rest -replace "(?i)(?:\b(?:at|à|a las|a la|alle|ore|o|w|в)\s+)?$([regex]::Escape($m[0]))", ' '
    }
    foreach ($w in @((L 'heute'), 0), @((L 'morgen'), 1)) {
        $muster = if (Test-Schriftzeichen $w[0]) { [regex]::Escape($w[0]) } else { "(?i)(?<!\w)$([regex]::Escape($w[0]))(?!\w)" }
        if ($rest -match $muster) { $tag = $heute.AddDays($w[1]); $rest = $rest -replace $muster, ' '; break }
    }
    $titel = ($rest -replace '\s+', ' ').Trim(' ', ',', '.', ':', '!', '?', '-', '，', '。', '！')
    if (-not $titel) { throw (L 'Da fehlt noch, was zu tun ist.') }
    New-Quest -Titel ($titel.Substring(0, 1).ToUpper() + $titel.Substring(1)) -Datum (ConvertTo-Tag $tag) -Zeit $zeit
}

function ConvertFrom-Freitext([string]$Text, [datetime]$Standardtag) {
    if ($script:sprache -ne 'de') { return ConvertFrom-FreitextEinfach $Text $Standardtag }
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
                $notiz = $script:Kultur.TextInfo.ToTitleCase($Matches[1].ToLower()); $rest = $rest.Remove($i, $Matches[0].Length)
            }
        } elseif ($rest -match "(?i)(?:\sam|^)\s+(?:nächsten\s+)?($wt)(?=[\s,])") {
            $diff = ([array]::IndexOf($script:Wochentage, $Matches[1].ToLower()) - [int]$heute.DayOfWeek + 7) % 7
            if ($diff -eq 0) { $diff = 7 }
            $tag = $heute.AddDays($diff); $rest = $rest.Replace($Matches[0], ' ')
        } elseif ($rest -match '(?i)\s(?:am\s+)?(\d{1,2})\.\s?(\d{1,2})\.(\d{4})?(?=[\s,])') {
            $treffer = $Matches[0]; $mitJahr = [bool]$Matches[3]
            $jahr = if ($mitJahr) { [int]$Matches[3] } else { $heute.Year }
            try { $d = New-Object datetime $jahr, ([int]$Matches[2]), ([int]$Matches[1]) } catch { throw (L 'Dieses Datum gibt es nicht.') }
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
    if (-not $ergebnis) { throw (L 'Da fehlt noch, was zu tun ist.') }
    $ergebnis
}
