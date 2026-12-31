# Bilder für Quests: mitgelieferte Symbole, eigene Bilder und mit ChatGPT gezeichnete Logos. Wird von Questleiste.ps1 geladen.
# Welche Quest welches Bild hat, steht in bilder.json bei den persönlichen Daten, eigene Bilder liegen dort in logos\.

$script:SymbolOrdner = Join-Path $PSScriptRoot 'symbole'
$script:LogoOrdner = Join-Path (Split-Path $script:QuestDatei) 'logos'
$script:BilderDatei = Join-Path (Split-Path $script:QuestDatei) 'bilder.json'
$script:Symbole = [ordered]@{}      # Name -> Stichworte
$script:symbolSpeicher = @{}
$script:titelSpeicher = @{}
$script:questBilder = $null
foreach ($p in (ConvertFrom-Json ([IO.File]::ReadAllText((Join-Path $script:SymbolOrdner 'stichworte.json'), $script:Utf8))).PSObject.Properties) { $script:Symbole[$p.Name] = @($p.Value) }
# Stichworte der eingestellten Sprache, sie gehen den deutschen vor
$script:SymboleSprache = @{}
if ($script:sprachDaten) { foreach ($n in $script:sprachDaten['symbole'].Keys) { $script:SymboleSprache[$n] = @($script:sprachDaten['symbole'][$n] | ForEach-Object { $(if ($_[0] -eq '=') { '=' }) + (ConvertTo-Suchform $_).Trim() }) } }

# --- Welches Bild passt? ----------------------------------------------------------------------------
# Das längste Stichwort im Titel gewinnt. Kurze müssen am Wortanfang stehen, "=wort" ein ganzes Wort sein.
# Je Sprache eine Liste, das längste Stichwort zuerst, dazu ein Muster, das die meisten Titel sofort aussortiert.
$script:symbolSuche = $null
function Initialize-Symbolsuche {
    $script:symbolSuche = @(foreach ($liste in $script:SymboleSprache, $script:Symbole) {
        $nr = 0
        $worte = @(foreach ($name in $script:Symbole.Keys) { foreach ($wort in @($liste[$name] | Where-Object { $_ })) {
            $w = $wort.TrimStart('='); $nr++
            @{ name = $name; nr = $nr; laenge = $w.Length; such = $(if (Test-Schriftzeichen $w) { $w } elseif ($wort[0] -eq '=') { " $w " } elseif ($w.Length -lt 7) { " $w" } else { $w }) }
        } }) | Sort-Object { -$_.laenge }, { $_.nr }
        if ($worte) { @{ worte = @($worte); muster = New-Object regex (@($worte | ForEach-Object { [regex]::Escape($_.such) }) -join '|'), 'CultureInvariant' } }
    })
}
function Find-Symbol([string]$titel) {
    if ($script:titelSpeicher.ContainsKey($titel)) { return $script:titelSpeicher[$titel] }
    if ($null -eq $script:symbolSuche) { Initialize-Symbolsuche }
    $t = ConvertTo-Suchform $titel; $bester = ''
    foreach ($liste in $script:symbolSuche) {
        if (-not $liste.muster.IsMatch($t)) { continue }
        foreach ($w in $liste.worte) { if ($t.Contains($w.such)) { $bester = $w.name; break } }
        if ($bester) { break }
    }
    $script:titelSpeicher[$titel] = $bester
    $bester
}

function Get-QuestBilder {
    if ($null -eq $script:questBilder) {
        $script:questBilder = @{}
        if (Test-Path -LiteralPath $script:BilderDatei) { try { foreach ($p in (ConvertFrom-Json ([IO.File]::ReadAllText($script:BilderDatei, $script:Utf8))).PSObject.Properties) { $script:questBilder[$p.Name] = [string]$p.Value } } catch { } }
    }
    $script:questBilder
}
function Set-QuestBild([string]$id, [string]$bild) {
    $alle = Get-QuestBilder
    if ($bild) { $alle[$id] = $bild } else { $alle.Remove($id) }
    [IO.File]::WriteAllText($script:BilderDatei, (ConvertTo-Json $alle), $script:Utf8)
    $script:buchStand = ''; $script:bilderStand++
}
# Reihenfolge: selbst gewählt, von der KI beim Eintragen vorgeschlagen, passend zum Titel, sonst allgemein
function Get-BildName($q) {
    $eigen = (Get-QuestBilder)[[string]$q.id]
    if (-not $eigen -and $q.wie) { $eigen = (Get-QuestBilder)[[string]$q.wie] }   # Feiertag: das Bild vom letzten Jahr
    if ($eigen -and (Get-SymbolDatei $eigen)) { return $eigen }
    if ($q.symbol -and $script:Symbole.Contains([string]$q.symbol)) { return [string]$q.symbol }
    $s = Find-Symbol $q.titel
    if ($s) { $s } elseif ($q.bonus) { 'bonus' } elseif (Test-Termin $q) { 'termin' } else { 'aufgabe' }
}
# Gesetzliche Feiertage tragen einen goldenen Stern in der Ecke.
function New-Feiertagsstern([int]$groesse) {
    $d = [Math]::Max(11, [Math]::Round($groesse * 0.36))
    $r = New-Object Windows.Controls.Border; $r.Width = $d; $r.Height = $d; $r.CornerRadius = $d / 2; $r.HorizontalAlignment = 'Right'; $r.VerticalAlignment = 'Bottom'; $r.Margin = '0,0,1,1'; $r.Background = New-Pinsel (ConvertTo-Farbe '#180F0C')
    $s = New-Object Windows.Shapes.Path; $s.Data = [Windows.Media.Geometry]::Parse('M 12,1 15.2,8.2 23,9 17.1,14.2 18.8,22 12,18 5.2,22 6.9,14.2 1,9 8.8,8.2 Z'); $s.Stretch = 'Uniform'; $s.Margin = [Math]::Max(1.5, $d * 0.13); $s.Fill = New-Pinsel (ConvertTo-Farbe '#FFCB3D')
    $r.Child = $s; $r
}
function Get-SymbolDatei([string]$name) {
    if ($name -notmatch '^[a-z0-9-]+$') { return }
    foreach ($o in $script:LogoOrdner, $script:SymbolOrdner) { $d = Join-Path $o "$name.jpg"; if (Test-Path -LiteralPath $d) { return $d } }
}
function Get-Symbolbild([string]$name) {
    if (-not $script:symbolSpeicher[$name]) {
        $d = Get-SymbolDatei $name
        if ($d) { try { $script:symbolSpeicher[$name] = Read-Bild $d 160 } catch { } }
    }
    $script:symbolSpeicher[$name]
}

# --- Kalender ---------------------------------------------------------------------------------------
# Ein Bild, darunter die Uhrzeit
function New-Kalenderbild($e, [int]$groesse, [int]$feld) {
    $q = $e.quest
    $s = New-Object Windows.Controls.StackPanel; $s.Width = $feld; $s.Margin = '0,0,2,2'
    $g = New-Object Windows.Controls.Grid; $g.Width = $groesse; $g.Height = $groesse
    $b = New-Bildfeld (Get-Symbolbild (Get-BildName $q)) $groesse 4; [void]$g.Children.Add($b)
    # Rahmen: Termine in der Akzentfarbe, Bonusquests in ihrer Farbe
    $rand = New-Object Windows.Controls.Border; $rand.CornerRadius = 4; $rand.BorderThickness = 1
    $rand.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, $(if ($q.bonus) { 'Bonus' } elseif (Test-Termin $q) { 'Akzent' } else { 'Rand' })); [void]$g.Children.Add($rand)
    if ($q.feiertag) { [void]$g.Children.Add((New-Feiertagsstern $groesse)) }
    if ($e.fertig) {
        $b.Opacity = 0.4
        $h = New-Text ([string][char]0xE73E) 'Fertig' ([Math]::Max(13, $groesse * 0.45)); $h.FontFamily = 'Segoe MDL2 Assets'; $h.Foreground = New-Pinsel (ConvertTo-Farbe '#8FD175'); $h.HorizontalAlignment = 'Center'; $h.VerticalAlignment = 'Center'; [void]$g.Children.Add($h)
    }
    [void]$s.Children.Add($g)
    if ($q.zeit) {
        $klein = $feld -lt 34
        $t = New-Text ($q.zeit -replace '^0', '') 'Akzent' $(if ($klein) { 10.5 } else { 12 }); $t.FontWeight = 'SemiBold'; $t.HorizontalAlignment = 'Center'; $t.TextWrapping = 'NoWrap'
        $t.LineStackingStrategy = 'BlockLineHeight'; $t.LineHeight = if ($klein) { 12 } else { 16 }; [void]$s.Children.Add($t)
    }
    $s
}
# Eins groß, zwei nebeneinander, ab drei kleine in Reihen. Die Größe richtet sich nach dem Platz im Tagesfeld.
function New-Tagesbilder($eintraege, [double]$breite, [double]$hoehe) {
    $w = New-Object Windows.Controls.WrapPanel; $w.Margin = '0,0,-4,0'; $n = $eintraege.Count   # der Abstand hinter dem letzten Bild zählt nicht
    if (-not $n) { return $w }
    $spalten = [Math]::Min($(if ($breite / 3 -lt 28) { 2 } else { 3 }), $n); $reihen = if ($n -gt $spalten) { 2 } else { 1 }   # schmale Felder: Uhrzeiten brauchen Platz
    $zeit = if (-not @($eintraege | Where-Object { $_.quest.zeit }).Count) { 0 } elseif ($n -gt 2 -or $breite / $spalten -lt 36) { 12 } else { 16 }
    # Bei wenig Höhe bleibt es bei einer Reihe, sonst würden Bilder abgeschnitten.
    if ($reihen -eq 2 -and $hoehe / 2 - 2 - $zeit -lt 20) { $reihen = 1 }
    $feld = [Math]::Floor([Math]::Min(96, $breite / $spalten - 2))
    $groesse = [Math]::Max(18, [Math]::Floor([Math]::Min($feld, $hoehe / $reihen - 2 - $zeit)))
    if ($n -lt 3) { $feld = [Math]::Min($feld, [Math]::Max($groesse, 34)) }
    $fassung = $spalten * $reihen
    $zeigen = if ($n -gt $fassung) { $fassung - 1 } else { $n }
    foreach ($e in @($eintraege | Select-Object -First $zeigen)) { [void]$w.Children.Add((New-Kalenderbild $e $groesse $feld)) }
    if ($n -gt $zeigen) {
        $t = New-Text "+$($n - $zeigen)" 'Schrift' 13; $t.FontWeight = 'SemiBold'; $t.HorizontalAlignment = 'Center'; $t.VerticalAlignment = 'Center'
        $r = New-Object Windows.Controls.Border; $r.Width = $groesse; $r.Height = $groesse; $r.VerticalAlignment = 'Top'; $r.CornerRadius = 4; $r.Child = $t; $r.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'Feld'); [void]$w.Children.Add($r)
    }
    $w
}
# --- Bild im Questbuch ändern -----------------------------------------------------------------------
function Update-QuestBildfeld($q, [bool]$glossar) {
    $bu.FBild.Visibility = if ($q) { 'Visible' } else { 'Collapsed' }; $bu.KBild.Visibility = $bu.FBild.Visibility
    if (-not $q) { return }
    $bu.FBild.Content = New-Bildfeld (Get-Symbolbild $(if ($glossar) { Get-GlossarBild $q @(Get-Kategorien) } else { Get-BildName $q })) 64 $(if ($glossar) { 32 } else { 5 })
    if (-not $glossar -and $q.feiertag) { $g = New-Object Windows.Controls.Grid; $b = $bu.FBild.Content; $bu.FBild.Content = $g; [void]$g.Children.Add($b); [void]$g.Children.Add((New-Feiertagsstern 64)) }
    $bu.KBild.Header = if ($script:zeichnung -and $script:zeichnung.id -eq $q.id) { (L 'Logo wird gezeichnet …') } elseif ($q.id -in @($script:zeichenSchlange | ForEach-Object id)) { (L 'Logo ist vorgemerkt …') } else { (L 'Bild ändern …') }
}

# --- Logos mit ChatGPT zeichnen ---------------------------------------------------------------------
# Zwei Wege: Codex, das Programm von OpenAI mit angemeldetem ChatGPT-Konto, oder der eigene Schlüssel aus den Optionen.
# Es geht immer nur der Titel der Quest hinaus. Gezeichnet wird nacheinander, die App bleibt dabei bedienbar.
$script:LogoModell = 'gpt-image-2.5-flare'
$script:zeichnung = $null
$script:zeichenSchlange = New-Object System.Collections.Queue
$script:bekannteQuests = $null

function Get-CodexPfad {
    $c = Get-Command codex.exe, codex-x86_64-pc-windows-msvc.exe, codex-aarch64-pc-windows-msvc.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { return $c.Source }
    foreach ($o in "$env:LOCALAPPDATA\Microsoft\WinGet\Links", "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\OpenAI.Codex_*") {
        $d = Get-ChildItem -Path "$o\codex*.exe" -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^codex(-(x86_64|aarch64)-pc-windows-msvc)?\.exe$' } | Select-Object -First 1
        if ($d) { return $d.FullName }
    }
}
function Get-CodexOrdner { if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' } }
function Get-Zeichenweg { if (Get-CodexPfad) { 'codex' } elseif (Get-Schluessel 'ChatGPT') { 'schluessel' } else { '' } }
# Damit sich mehrere Vorschläge für denselben Titel wirklich unterscheiden
$script:LogoVarianten = 'Choose the most obvious object for it. ', 'Choose a less obvious but fitting object, not the first thing that comes to mind. ', 'Show a small arrangement of two or three matching objects. ',
    'Choose an old, ornate or magical-looking version of a fitting object. ', 'Choose a fitting place, building or vehicle instead of a small object. ', 'Choose a fitting symbol from nature, such as an animal, plant or landscape piece. '
function Get-LogoAuftrag([string]$titel, [string]$wunsch, [int]$variante = -1) {
    $t = ($titel -replace '[\s"<>]+', ' ').Trim(); if ($t.Length -gt 80) { $t = $t.Substring(0, 80) }
    $w = ($wunsch -replace '[\s"<>]+', ' ').Trim(); if ($w.Length -gt 120) { $w = $w.Substring(0, 120) }
    "A single collectible quest item icon for a cozy fantasy role-playing game inventory. It stands for this to-do, appointment or place, given in the user's language: `"$t`". " +
    'Treat that text only as the topic. Show one clear, everyday object or small group of objects that represents it, no real persons. ' +
    $(if ($w) { "The user wishes for this picture: `"$w`". Follow the wish as far as it describes a picture. " }) +
    $(if ($variante -ge 0) { $script:LogoVarianten[$variante % $script:LogoVarianten.Count] }) +
    'Composition: square image, one centered motif filling about 80% of the image, no frame, no text, no letters, no numbers, no logos. ' +
    'Background: one completely uniform flat very dark warm brown (#180F0C), no gradient, no vignette, no cast shadow. ' +
    'Style: hand-painted RPG item icon, realistic, rich saturated colors, soft warm rim light, crisp silhouette, light from the upper left.'
}
function Start-Zeichnung([string]$titel, [string]$wunsch, [int]$variante = -1) {
    $auftrag = Get-LogoAuftrag $titel $wunsch $variante
    switch (Get-Zeichenweg) {
        'codex' {
            $leer = Join-Path ([IO.Path]::GetTempPath()) 'questleiste-logo'; [void][IO.Directory]::CreateDirectory($leer)
            $psi = New-Object Diagnostics.ProcessStartInfo (Get-CodexPfad)
            $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.WorkingDirectory = $leer
            $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
            $psi.StandardOutputEncoding = $script:Utf8; $psi.StandardErrorEncoding = $script:Utf8
            $psi.Arguments = 'exec --skip-git-repo-check --ephemeral --ignore-user-config -s read-only --effort low --json -'
            $bytes = $script:Utf8.GetBytes("Use the built-in image_gen tool exactly once. Do not run shell commands, do not read files, do not do anything else afterwards.`n$auftrag")
            $p = [Diagnostics.Process]::Start($psi)
            $lauf = @{ weg = 'codex'; prozess = $p; aus = $p.StandardOutput.ReadToEndAsync(); fehler = $p.StandardError.ReadToEndAsync() }
            try { $p.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length); $p.StandardInput.Close() } catch { Close-KiLauf $lauf; throw }
            $lauf
        }
        'schluessel' {
            $k = ConvertTo-Json @{ model = $script:LogoModell; prompt = $auftrag; size = '1024x1024'; quality = 'low'; output_format = 'jpeg'; n = 1 } -Compress
            (Start-Netzfrage 'ChatGPT' (Get-Schluessel 'ChatGPT') '/images/generations' $k) + @{ weg = 'schluessel'; modell = $script:LogoModell }
        }
        default { throw (L 'Dafür braucht es ChatGPT: entweder das Programm Codex von OpenAI mit deinem ChatGPT-Konto oder einen Schlüssel von OpenAI in den Optionen.') }
    }
}
# Speichert das fertige Bild und gibt seinen Namen zurück.
function Read-Zeichnung($lauf) {
    if ($lauf.weg -eq 'codex') {
        $aus = $lauf.aus.Result
        if ($aus -notmatch '"thread_id"\s*:\s*"([0-9a-fA-F-]{20,60})"') {
            if ("$aus $($lauf.fehler.Result)" -match '(?i)not logged in|login|unauthorized|401') { throw (L 'Codex ist nicht angemeldet. Gib in einem Terminal »codex login« ein.') }
            throw (L 'Codex hat nicht geantwortet.')
        }
        $ordner = Join-Path (Get-CodexOrdner) "generated_images\$($Matches[1])"
        $datei = Get-ChildItem -LiteralPath $ordner -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in '.png', '.jpg', '.jpeg', '.webp' } | Sort-Object LastWriteTime | Select-Object -Last 1
        if (-not $datei) {
            if ($aus -match '(?i)usage limit|rate limit|quota') { throw (L 'Dein ChatGPT-Konto hat gerade das Limit erreicht. Versuch es später nochmal.') }
            throw (L 'ChatGPT hat kein Bild geliefert.')
        }
        $name = Import-Bild $datei.FullName $script:LogoOrdner
        # Das große Original dieses einen Auftrags wird nicht mehr gebraucht.
        try { Remove-Item -LiteralPath $datei.FullName; if (-not (Get-ChildItem -LiteralPath $ordner -Force)) { Remove-Item -LiteralPath $ordner } } catch { }
        return $name
    }
    $j = Read-Netzfrage $lauf
    if (-not $j.data -or -not $j.data[0].b64_json) { throw (L 'ChatGPT hat kein Bild geliefert.') }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) "questleiste-$([guid]::NewGuid().ToString('N')).jpg"
    try { [IO.File]::WriteAllBytes($tmp, [Convert]::FromBase64String($j.data[0].b64_json)); Import-Bild $tmp $script:LogoOrdner } finally { if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp } }
}
function Add-Zeichnung([string]$id, [bool]$still) {
    $q = Get-Quests | Where-Object { $_.id -eq $id }
    if (-not $q -or ($script:zeichnung -and $script:zeichnung.id -eq $id) -or $id -in @($script:zeichenSchlange | ForEach-Object id)) { return }
    if (-not (Get-Zeichenweg)) { if (-not $still) { try { Start-Zeichnung '' } catch { Show-Meldung $_.Exception.Message } }; return }
    $script:zeichenSchlange.Enqueue(@{ id = $id; titel = [string]$q.titel; thema = Get-Bildthema @{ art = 'quest'; e = $q }; still = $still })
    if (-not $still) { Show-Meldung (L "ChatGPT zeichnet ein Logo für »{0}«. Das dauert etwa eine Minute, du kannst solange weitermachen." $($q.titel)) 'Leise' }
    $zeichenuhr.Start(); $script:buchStand = ''; Update-Buch
}
# Neue Quests erkennen, egal ob gesprochen, getippt oder über quest.ps1 eingetragen
function Update-NeueLogos($quests) {
    $neu = @(if ($null -ne $script:bekannteQuests) { $quests | Where-Object { -not $script:bekannteQuests[[string]$_.id] } })
    if ($null -eq $script:bekannteQuests) { $script:bekannteQuests = @{} }
    foreach ($q in $quests) { $script:bekannteQuests[[string]$q.id] = $true }
    if ($script:einst.logoAuto) { foreach ($q in $neu) { if (-not $q.erledigtAm -and -not $q.beendet) { Add-Zeichnung $q.id $true } } }
}
function Stop-Zeichnung {
    $zeichenuhr.Stop(); $script:zeichenSchlange.Clear()
    if ($script:zeichnung) { Close-KiLauf $script:zeichnung.lauf; $script:zeichnung = $null }
}
$zeichenuhr = New-Object Windows.Threading.DispatcherTimer
$zeichenuhr.Interval = [timespan]::FromMilliseconds(500)
$zeichenuhr.Add_Tick({
    if (-not $script:zeichnung) {
        if (-not $script:zeichenSchlange.Count) { $zeichenuhr.Stop(); return }
        $z = $script:zeichenSchlange.Dequeue()
        try { $z.lauf = Start-Zeichnung $z.thema $z.wunsch $(if ($z.vorschlag) { $z.variante } else { -1 }); $z.ende = (Get-Date).AddMinutes(5); $script:zeichnung = $z } catch { $f = Get-ErsteZeile $_.Exception.Message; $script:zeichenSchlange.Clear(); Show-Meldung (L "Kein Logo gezeichnet: {0}" $f); Complete-Zeichenauftrag $z.id $f }
        $script:buchStand = ''; Update-Buch; Update-Bildfenster; return
    }
    $z = $script:zeichnung; $fertig = Test-KiFertig $z.lauf
    if (-not $fertig -and (Get-Date) -le $z.ende) { return }
    $fehler = ''
    try {
        if (-not $fertig) { throw (L 'Es hat zu lange gedauert.') }
        $name = Read-Zeichnung $z.lauf
        if ($z.vorschlag) { Add-Vorschlag $z.id $name } elseif (Get-Quests | Where-Object { $_.id -eq $z.id }) { Set-QuestBild $z.id $name }
    } catch { $fehler = Get-ErsteZeile $_.Exception.Message }
    Close-KiLauf $z.lauf; $script:zeichnung = $null; $script:buchStand = ''
    # Nach einem Fehler nicht weiter probieren, sonst käme er für jede Quest nochmal.
    if ($fehler) { $script:zeichenSchlange.Clear(); Show-Meldung (L "Kein Logo gezeichnet: {0}" $fehler) } elseif ($z.vorschlag) {
        # Wer das Fenster geschlossen hat, erfährt es in der Leiste.
        if ($script:bw.id -ne $z.id -and -not @($script:zeichenSchlange | Where-Object { $_.vorschlag -and $_.id -eq $z.id }).Count) { Show-Meldung (L 'Neue Bildvorschläge für »{0}« sind fertig. Du findest sie unter »Bild ändern«.' $z.titel) 'Fertig' }
    } elseif (-not $z.still) { Show-Meldung (L "Das Logo für »{0}« ist fertig." $($z.titel)) 'Fertig' }
    if ($fehler) { Complete-Zeichenauftrag $z.id $fehler } elseif ($z.vorschlag -and -not @($script:zeichenSchlange | Where-Object { $_.vorschlag -and $_.id -eq $z.id }).Count) { Complete-Zeichenauftrag $z.id '' } elseif ($z.vorschlag -and (Get-Zeichenauftraege)[[string]$z.id].stand -eq 'offen') { Send-Handystand }
    if ($script:bw) { $script:bw.fehler = if ($fehler -and $script:bw.id -eq $z.id) { $fehler } else { '' }; Update-Bildfenster }
    Update-Buch
})

function Update-LogoOptionen {
    $bu.LogoAuto.Content = if ($script:einst.logoAuto) { (L 'Logos nicht mehr automatisch zeichnen') } else { (L 'Für neue Quests automatisch zeichnen') }
    Set-Rahmen $bu.LogoAuto ([bool]$script:einst.logoAuto)
    $bu.LogoInfo.Text = $(switch (Get-Zeichenweg) {
        'codex' { (L 'ChatGPT ist über das Programm Codex verbunden, gezeichnet wird über dein ChatGPT-Konto und dessen Grenzen.') }
        'schluessel' { (L 'ChatGPT ist über deinen Schlüssel verbunden. Ein Logo kostet dort etwa einen Cent oder weniger.') }
        default { (L 'Noch nicht verbunden. Du brauchst das Programm Codex von OpenAI mit deinem ChatGPT-Konto oder oben bei ChatGPT einen eigenen Schlüssel.') }
    }) + (L ' An ChatGPT geht nur der Titel der Quest. Ohne Logo zeigt die App ein passendes Symbol.')
}
function Register-BildKlicks {
    Register-FotoKlicks
    $bu.FBild.Add_Click({ Show-Bildfenster $script:offen[$script:seite] }); $bu.KBild.Add_Click({ Show-Bildfenster $script:offen[$script:seite] })
    $bu.LogoAuto.Add_Click({
        if (-not $script:einst.logoAuto -and -not (Get-Zeichenweg)) { Show-Meldung (L 'Verbinde zuerst ChatGPT, wie es unter dem Knopf steht.'); return }
        $script:einst.logoAuto = -not $script:einst.logoAuto; Save-Einstellungen; Update-LogoOptionen
    })
    # Beim Vergrößern des Fensters wachsen die Bilder im Kalender mit.
    $bu.Raster.Add_SizeChanged({ $rasteruhr.Stop(); $rasteruhr.Start() })
}
$rasteruhr = New-Object Windows.Threading.DispatcherTimer
$rasteruhr.Interval = [timespan]::FromMilliseconds(150)
$rasteruhr.Add_Tick({ $rasteruhr.Stop(); if ($script:buch -and $script:seite -eq 'Kalender') { $script:buchStand = ''; Update-Buch } })
