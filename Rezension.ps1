# Eigene Bewertungen: Sterne an Glossareinträgen und Übernahme der eigenen Google-Rezensionen aus einer Datei von Google Takeout.
# Gelesen wird nur die Datei auf diesem PC, online geht dabei nichts.

$script:rezText = ''; $script:rezFarbe = 'Leise'

# --- Datei lesen ---
function Read-RezensionsTexte([string]$datei) {
    if ([IO.Path]::GetExtension($datei) -ne '.zip') { return [IO.File]::ReadAllText($datei, $script:Utf8) }
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    $z = [IO.Compression.ZipFile]::OpenRead($datei)
    try {
        # Dateinamen hängen von der Sprache des Google-Kontos ab, deshalb zählt der Inhalt. Nur kleine JSON-Dateien, nie auspacken.
        foreach ($e in $z.Entries) {
            if ($e.FullName -notlike '*.json' -or $e.Length -gt 50MB) { continue }
            $l = New-Object IO.StreamReader $e.Open(), $script:Utf8; try { $t = $l.ReadToEnd() } finally { $l.Dispose() }
            if ($t -match '"(five_star_rating_|review_text_|Star Rating|Review Comment)') { $t }
        }
    } finally { $z.Dispose() }
}
# Liefert name, adresse, lat, lon, sterne, text je Rezension. Kennt das heutige und das frühere Format, auch unveröffentlichte Entwürfe.
function Get-Rezensionen([string]$json) {
    $j = ConvertFrom-Json $json
    $erste = { param($o, $namen) foreach ($n in $namen) { if ($o -and $null -ne $o.$n -and "$($o.$n)".Trim()) { return $o.$n } } }
    foreach ($f in @(if ($j.features) { $j.features } else { $j })) {
        $p = if ($f.properties) { $f.properties } else { $f }; $o = @(& $erste $p 'location')[0]
        $sterne = [int](& $erste $p 'five_star_rating_published', 'five_star_rating_draft', 'Star Rating')
        $text = ("$(& $erste $p 'review_text_published', 'review_text_draft', 'Review Comment')").Trim()
        if (-not $sterne -and -not $text) { continue }
        $adresse = (("$(& $erste $o 'address')") -replace '\s*[\r\n]+\s*', ', ').Trim()
        $name = ("$(& $erste $o 'name', 'Business Name')").Trim(); if (-not $name) { $name = ("$(& $erste $p 'Title', 'name')").Trim() }; if (-not $name) { $name = $adresse.Split(',')[0].Trim() }
        $lon = 0.0; $lat = 0.0
        if (@($f.geometry.coordinates).Count -ge 2) { $lon = [double]$f.geometry.coordinates[0]; $lat = [double]$f.geometry.coordinates[1] }
        if (-not $lat -and -not $lon) { $k = $o.'Geo Coordinates'; if ($k) { $lat = [double]$k.Latitude; $lon = [double]$k.Longitude } }
        if ([Math]::Abs($lat) -gt 90 -or [Math]::Abs($lon) -gt 180) { $lat = 0.0; $lon = 0.0 }
        [pscustomobject]@{ name = $name; adresse = $adresse; lat = $lat; lon = $lon; sterne = [Math]::Max(0, [Math]::Min(5, $sterne)); text = $text }
    }
}

# --- Ins Glossar ---
# Was schon da ist, wird nur ergänzt: Eigene Sterne und Texte bleiben, wie sie sind.
function Merge-Rezensionen($rezensionen, $gl, $kl) {
    $erg = @{ neu = 0; ergaenzt = 0; gleich = 0; ohneName = 0 }
    $nach = @{}; foreach ($g in $gl) { $nach[$g.titel.Trim().ToLower()] = $g }
    foreach ($r in $rezensionen) {
        if (-not $r.name) { $erg.ohneName++; continue }
        $hat = $r.lat -or $r.lon
        $ort = if ($r.adresse) { $r.adresse } elseif ($hat) { [string]::Format($script:Inv, '{0:0.00000}, {1:0.00000}', $r.lat, $r.lon) } else { '' }
        $lage = if ($hat) { [string]::Format($script:Inv, '{0:0.00000}, {1:0.00000}|{2}', $r.lat, $r.lon, $ort) } else { '' }
        # Zwei Filialen mit gleichem Namen sind zwei Orte, die zweite heißt nach ihrer Straße.
        $passt = {
            param($g) if ($g.quelle -eq 'kontakt' -or (Get-FeldSchluessel (Get-Frage $g.kategorie $kl) $kl) -eq 'wer') { return $false }   # eine Person, die nur so heißt
            if (-not $g.ort -or $g.ort -ceq $ort -or -not $ort) { return $true }
            $l = Get-GlossarLage $g; if (-not $l -or -not $hat) { return $g.quelle -ne 'google' }
            $t = $l.Split(','); (Get-Entfernung ([double]::Parse($t[0], $script:Inv)) ([double]::Parse($t[1], $script:Inv)) $r.lat $r.lon) -lt 80
        }
        $name = $r.name; $g = $nach[$name.ToLower()]
        if ($g -and -not (& $passt $g)) {
            $name = "$($r.name) ($($ort.Split(',')[0].Trim()))"; $g = $nach[$name.ToLower()]
            for ($i = 2; $g -and -not (& $passt $g); $i++) { $name = "$($r.name) ($($ort.Split(',')[0].Trim()) $i)"; $g = $nach[$name.ToLower()] }
        }
        if (-not $g) {
            $g = New-GlossarEintrag $name 'Orte' $r.text $ort; $g | Add-Member quelle 'google'; if ($lage) { $g | Add-Member lage $lage }
            Set-Sterne $g $r.sterne; $gl.Add($g); $nach[$name.ToLower()] = $g; $erg.neu++; continue
        }
        $anders = $false
        if (-not $g.ort -and $ort) { $g | Add-Member ort $ort -Force; if ($lage) { $g | Add-Member lage $lage -Force }; $anders = $true }
        if (-not (Get-Sterne $g) -and $r.sterne) { Set-Sterne $g $r.sterne; $anders = $true }
        if (-not ([string]$g.text).Trim() -and $r.text) { $g.text = $r.text; $anders = $true }
        elseif ($g.quelle -ne 'google' -and $r.text -and -not ([string]$g.text).Contains($r.text)) { $g.text = "$($g.text)`r`n$($r.text)".Trim(); $anders = $true }
        if ($anders) { $erg.ergaenzt++ } else { $erg.gleich++ }
    }
    $erg
}
function Import-Rezensionen([string[]]$dateien) {
    try {
        $alle = @(foreach ($d in $dateien) { foreach ($t in @(Read-RezensionsTexte $d)) { Get-Rezensionen $t } })
        if (-not $alle.Count) { $script:rezText = (L 'In dieser Datei stehen keine Rezensionen. Wähl die Datei von Google Takeout aus, so wie du sie geladen hast.'); $script:rezFarbe = 'Fehler'; return }
        $script:rezErgebnis = $null; $vorher = Get-DatenText
        Edit-Quests { param($ql, $gl, $kl) $script:rezErgebnis = Merge-Rezensionen $alle $gl $kl }
        $e = $script:rezErgebnis; if ($e.neu + $e.ergaenzt) { $script:rueck = @{ vorher = $vorher; nachher = Get-DatenText } }
        $script:rezText = (L 'Übernommen: {0} neue Orte, {1} ergänzt, {2} schon da.' $e.neu $e.ergaenzt $e.gleich) + $(if ($e.ohneName) { (L ' {0} ohne Namen ausgelassen.' $e.ohneName) }); $script:rezFarbe = 'Fertig'
    } catch { $script:rezText = (L 'Die Datei ließ sich nicht lesen: {0}' $_.Exception.Message); $script:rezFarbe = 'Fehler' }
}

# --- Bedienung ---
function Update-RezOptionen { $bu.RezStatus.Text = $script:rezText; Set-Farbe $bu.RezStatus $script:rezFarbe }
# Fünf Sterne neben der Adresse. Ein Klick auf den gesetzten Stern nimmt die Bewertung zurück.
function Update-Sternfeld($g) {
    $n = Get-Sterne $g; $ort = (Get-FeldSchluessel (Get-Frage $g.kategorie @(Get-Kategorien)) @(Get-Kategorien)) -ne 'wer'
    $bu.GSterneFeld.Visibility = if ($n -or $ort) { 'Visible' } else { 'Collapsed' }; $bu.GSterne.Children.Clear()
    foreach ($i in 1..5) {
        $k = New-FlachKnopf ([string][char]$(if ($i -le $n) { 0xE735 } else { 0xE734 })) @{ id = [string]$g.id; n = $(if ($i -eq $n) { 0 } else { $i }) } {
            $t = $this.Tag; Save-Eintrag; Edit-Quests { param($ql, $gl, $kl) $x = $gl | Where-Object { $_.id -eq $t.id } | Select-Object -First 1; if ($x) { Set-Sterne $x $t.n } }; $script:buchStand = ''; Update-Buch
        }
        $k.FontFamily = 'Segoe MDL2 Assets'; $k.FontSize = 15; $k.Padding = '4'; $k.Margin = '0'; $k.BorderThickness = 0; $k.Background = [Windows.Media.Brushes]::Transparent
        $k.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, $(if ($i -le $n) { 'Akzent' } else { 'Leise' }))
        [Windows.Automation.AutomationProperties]::SetName($k, (L '{0} von 5 Sternen' $i) + $(if ($i -eq $n) { (L ', gewählt') })); [void]$bu.GSterne.Children.Add($k)
    }
}
function Register-RezKlicks {
    $bu.RezGoogle.Add_Click({ Start-Process 'https://takeout.google.com/' })
    $bu.RezDatei.Add_Click({
        $d = New-Object Microsoft.Win32.OpenFileDialog; $d.Filter = 'Google Takeout|*.zip;*.json'; $d.Multiselect = $true
        if ($d.ShowDialog($script:buch)) { Import-Rezensionen $d.FileNames; $script:buchStand = ''; Update-Buch; Update-RezOptionen }
    })
}
