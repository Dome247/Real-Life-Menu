# Gourmet-Event: jeden Monat regionale Lebensmittel der Saison zum Abhaken. Wird von Questleiste.ps1 geladen.
# Mitgelieferte Kalender liegen in saison\, selbst erstellte und Angepasstes bei den persönlichen Daten.

$script:SaisonOrdner = Join-Path $PSScriptRoot 'saison'
$script:EigenerSaisonOrdner = Join-Path (Split-Path $script:QuestDatei) 'saison'
$script:GourmetDatei = Join-Path (Split-Path $script:QuestDatei) 'gourmet.json'
$script:Gruppen = 'Gemüse', 'Salate', 'Obst', 'Kräuter', 'Weiteres'
$script:Monatsnamen = 1..12 | ForEach-Object { $script:Kultur.DateTimeFormat.GetMonthName($_) }
$script:gourmetMonat = $null       # Erster des gezeigten Monats
$script:gourmetStand = 0           # zählt hoch, wenn sich Kalender oder Region ändern
$script:kalenderSpeicher = @{}
$script:kalenderLauf = $null

# --- Kalender ---------------------------------------------------------------------------------------
# "10-3" -> 10, 11, 12, 1, 2, 3. Auch "4-6,9" und Zahlenlisten.
function ConvertFrom-Monate($wert) {
    @(foreach ($teil in @($wert | ForEach-Object { [string]$_ -split ',' })) {
        if ($teil -match '^\s*(\d{1,2})\s*(?:-\s*(\d{1,2}))?\s*$') {
            $von = [int]$Matches[1]; $bis = if ($Matches[2]) { [int]$Matches[2] } else { $von }
            if ($von -lt 1 -or $von -gt 12 -or $bis -lt 1 -or $bis -gt 12) { continue }
            $m = $von; $m; while ($m -ne $bis) { $m = $m % 12 + 1; $m }
        }
    }) | Select-Object -Unique
}

# Eingestellte Region, sonst das Land des Startorts, sonst das Land aus den Windows-Einstellungen
function Get-Region {
    if ($script:einst.gourmetRegion) { return [string]$script:einst.gourmetRegion }
    if ($script:einst.startort -and ($script:einst.karte -or $script:einst.wetter)) {
        $o = Get-Ort $script:einst.startort $null
        if ($o -and -not $o.fehlt -and $o.name -match ',' -and $o.name -notmatch '^-?\d+\.\d+, ') { return Get-Kennung ($o.name -split ',')[-1].Trim() }
    }
    [Globalization.RegionInfo]::CurrentRegion.NativeName
}
function Get-RegionDatei([string]$region) { ($region.Trim() -replace '[\\/:*?"<>|]', '_') + '.json' }
function Get-Regionen {
    @(foreach ($o in $script:SaisonOrdner, $script:EigenerSaisonOrdner) { if (Test-Path -LiteralPath $o) { Get-ChildItem -LiteralPath $o -Filter *.json | ForEach-Object BaseName } }) | Sort-Object -Unique
}

# Eigene Ergänzungen je Region: eigene (Lebensmittel) und weg (ausgeblendete Namen)
function Get-Anpassung([string]$region) {
    $a = $null
    if (Test-Path -LiteralPath $script:GourmetDatei) { try { $a = (ConvertFrom-Json ([IO.File]::ReadAllText($script:GourmetDatei, $script:Utf8))).$region } catch { } }
    @{ eigene = @($a.eigene | Where-Object { $_ }); weg = @($a.weg | Where-Object { $_ }) }
}
function Save-Anpassung([string]$region, $a) {
    $alles = [pscustomobject]@{}
    if (Test-Path -LiteralPath $script:GourmetDatei) { $alles = ConvertFrom-Json ([IO.File]::ReadAllText($script:GourmetDatei, $script:Utf8)) }
    $alles | Add-Member -NotePropertyName $region -NotePropertyValue ([pscustomobject]@{ eigene = @($a.eigene); weg = @($a.weg) }) -Force
    [IO.File]::WriteAllText($script:GourmetDatei, (ConvertTo-Json $alles -Depth 6), $script:Utf8)
    Reset-Kalender
}
function Reset-Kalender { $script:kalenderSpeicher = @{}; $script:gourmetStand++; $script:buchStand = '' }

function Get-Kalender([string]$region) {
    if ($script:kalenderSpeicher[$region]) { return $script:kalenderSpeicher[$region] }
    $k = [pscustomobject]@{ region = $region; vorhanden = $false; quelle = ''; ki = $false; lebensmittel = @(); weg = @() }
    foreach ($o in $script:EigenerSaisonOrdner, $script:SaisonOrdner) {
        $datei = Join-Path $o (Get-RegionDatei $region)
        if (-not (Test-Path -LiteralPath $datei)) { continue }
        try { $j = ConvertFrom-Json ([IO.File]::ReadAllText($datei, $script:Utf8)) } catch { continue }
        $k.vorhanden = $true; $k.quelle = [string]$j.quelle; $k.ki = [bool]$j.ki
        $k.lebensmittel = @($j.lebensmittel)
        break
    }
    $a = Get-Anpassung $region; $k.weg = $a.weg
    $namen = @($a.eigene | ForEach-Object name)
    $k.lebensmittel = @(@($k.lebensmittel | Where-Object { $_.name -notin $a.weg -and $_.name -notin $namen } | ForEach-Object { [pscustomobject]@{ name = [string]$_.name; gruppe = [string]$_.gruppe; frisch = @(ConvertFrom-Monate $_.frisch); lager = @(ConvertFrom-Monate $_.lager); bild = [string]$_.bild; eigen = $false } }) +
        @($a.eigene | ForEach-Object { [pscustomobject]@{ name = [string]$_.name; gruppe = [string]$_.gruppe; frisch = @(ConvertFrom-Monate $_.frisch); lager = @(ConvertFrom-Monate $_.lager); bild = [string]$_.bild; eigen = $true } }))
    foreach ($l in $k.lebensmittel) { if ($l.gruppe -notin $script:Gruppen) { $l.gruppe = 'Weiteres' } }
    $script:kalenderSpeicher[$region] = $k
    $k
}
# Was gibt es in diesem Monat? art ist frisch oder lager, neu und letzter gelten nur für Frisches.
function Get-Saison($kalender, [int]$monat) {
    foreach ($l in $kalender.lebensmittel) {
        $art = if ($monat -in $l.frisch) { 'frisch' } elseif ($monat -in $l.lager) { 'lager' } else { continue }
        [pscustomobject]@{ name = $l.name; gruppe = $l.gruppe; art = $art; bild = $l.bild; eigen = $l.eigen
            neu = $art -eq 'frisch' -and (($monat + 10) % 12 + 1) -notin $l.frisch; letzter = $art -eq 'frisch' -and ($monat % 12 + 1) -notin $l.frisch }
    }
}

# --- Seite im Questbuch -----------------------------------------------------------------------------
function New-Kachel($l, [bool]$gegessen, [bool]$offen, [int]$punkte) {
    $k = New-FlachKnopf '' @($l, $gegessen) {
        $l = $this.Tag[0]; $an = -not $this.Tag[1]; $monat = $script:gourmetMonat
        # Nachgetragenes zählt für den gezeigten Monat
        $tag = if ($monat.Month -eq $script:heute.Month -and $monat.Year -eq $script:heute.Year) { $script:heute } else { $monat.AddMonths(1).AddDays(-1) }
        $vorher = @(Get-Gegessen); $altMonat = Get-MonatStand $monat
        Invoke-Aktion { Edit-Quests { param($ql, $gl, $kl, $el) Set-Gegessen $el $l.name $an $tag (Get-Punkte $l $el) } }
        $text = Get-Belohnungstext $vorher @(Get-Gegessen) $altMonat (Get-MonatStand $monat)
        if ($text) { Show-Meldung "$(Get-LebensmittelName $l.name): $text" 'Fertig' }
    }
    $k.Content = New-Karte $l $gegessen $punkte; $k.Margin = '0,0,10,10'; $k.Padding = '0'; $k.IsEnabled = $offen
    if ($gegessen) { $k.SetResourceReference([Windows.Controls.Control]::BorderBrushProperty, 'Fertig') } elseif ($l.letzter) { Set-Rahmen $k $true }
    if (-not $offen) { $k.Opacity = 0.6 }
    [Windows.Automation.AutomationProperties]::SetName($k, "$(Get-LebensmittelName $l.name)$(if ($gegessen) { (L ', gegessen') })")
    $menue = New-Object Windows.Controls.ContextMenu
    if ($l.eigen) {
        New-Menuepunkt $menue (L 'Bearbeiten …') $l.name { Show-Lebensmittel $this.Tag }
        New-Menuepunkt $menue (L 'Löschen') $l.name { $r = Get-Region; $a = Get-Anpassung $r; $n = $this.Tag; $a.eigene = @($a.eigene | Where-Object { $_.name -ne $n }); Save-Anpassung $r $a; Update-Leiste }
    } else {
        New-Menuepunkt $menue (L 'Bild und Monate ändern …') $l.name { Show-Lebensmittel $this.Tag }
        New-Menuepunkt $menue (L 'Esse ich nicht, ausblenden') $l.name { $r = Get-Region; $a = Get-Anpassung $r; $a.weg = @($a.weg) + $this.Tag; Save-Anpassung $r $a; Update-Leiste }
    }
    $k.ContextMenu = $menue
    $k
}

function Update-Gourmet {
    if (-not $script:gourmetMonat) { $script:gourmetMonat = $script:heute.AddDays(1 - $script:heute.Day) }
    $monat = $script:gourmetMonat; $dieser = $script:heute.AddDays(1 - $script:heute.Day)
    $region = Get-Region; $kalender = Get-Kalender $region
    $liste = @(Get-Saison $kalender $monat.Month); $alle = @(Get-Gegessen)
    $gegessen = @(Get-MonatGegessen $alle $monat)
    $bu.GTitel.Text = (L "Gourmet-Event im {0}" $($monat.ToString($(if ($monat.Year -eq $script:heute.Year) { 'MMMM' } else { (L 'MMMM yyyy') }), $script:Kultur)))
    $frisch = @($liste | Where-Object art -eq 'frisch'); $fertig = @($frisch | Where-Object { $_.name -in $gegessen }).Count
    $bonus = @($liste | Where-Object { $_.art -eq 'lager' -and $_.name -in $gegessen }).Count
    $jahr = @($alle | Where-Object { $_.tag -like "$($monat.Year)-*" } | ForEach-Object name | Sort-Object -Unique).Count
    Update-Spielstand $frisch $fertig $alle $monat.ToString('yyyy-MM')
    $bu.GStand.Text = $(if ($frisch.Count -and $fertig -eq $frisch.Count) { (L 'Geschafft! Alles Frische dieses Monats probiert') } elseif (-not $frisch.Count) { (L 'Hier ist noch nichts Frisches eingetragen') } else { (L "{0} von {1} frischen Lebensmitteln gegessen" $fertig $($frisch.Count)) }) +
        $(if ($bonus) { (L " · +{0} Bonus" $bonus) }) + $(if ($jahr) { (L " · {0} verschiedene im Jahr {1}" $jahr $($monat.Year)) })
    if (-not $bu.GRegion.IsKeyboardFocused) { $bu.GRegion.Text = Get-Anzeige $region }
    $bu.GRegionInfo.Text = $(if ($script:einst.gourmetRegion) { (L 'Von dir festgelegt') } else { (L 'Richtet sich nach deinem Startort') }) +
        $(if ($kalender.ki) { (L ' · Kalender von einer KI erstellt, kann Fehler enthalten') } elseif ($kalender.quelle) { (L " · Quelle: {0}" $($kalender.quelle)) })
    $bu.GLeiste.Content = if ($script:einst.gourmet) { (L 'In der Leiste ausblenden') } else { (L 'In der Leiste anzeigen') }
    $bu.GNeuErstellen.Visibility = if ($kalender.ki -and -not $script:kalenderLauf) { 'Visible' } else { 'Collapsed' }

    $feld = $bu.GInhalt.Children; $feld.Clear()
    if ($script:kalenderLauf) { $t = New-Text (L "{0} stellt gerade den Kalender für »{1}« zusammen. Das dauert meist unter einer Minute, du kannst solange weitermachen." $($script:kalenderLauf.name) $($script:kalenderLauf.region)) 'Akzent'; $t.Margin = '0,0,0,16'; [void]$feld.Add($t) }
    elseif (-not $kalender.vorhanden) {
        $t = New-Text (L "Für »{0}« gibt es noch keinen Kalender. {1} kann ihn zusammenstellen: Was wird dort angebaut, und wann ist es reif? Dafür geht nur der Name der Region dorthin. Du kannst auch einfach eigene Lebensmittel eintragen." (Get-Anzeige $region) $(Get-KiName)) 'Schrift'; $t.Margin = '0,0,0,10'; [void]$feld.Add($t)
        $k = New-FlachKnopf (L 'Kalender erstellen') $region { Start-Kalender $this.Tag }; $k.HorizontalAlignment = 'Left'; $k.Margin = '0,0,0,16'; [void]$feld.Add($k)
    }
    foreach ($art in 'frisch', 'lager') {
        $teil = @($liste | Where-Object art -eq $art)
        if (-not $teil.Count) { continue }
        $u = New-Text $(if ($art -eq 'frisch') { (L 'Frisch geerntet') } else { (L 'Bonus: aus dem Lager') }) $(if ($art -eq 'frisch') { 'Akzent' } else { 'Bonus' }) 17
        $u.FontWeight = 'SemiBold'; $u.Margin = '0,4,0,6'; $u.SetResourceReference([Windows.Documents.TextElement]::FontFamilyProperty, 'Zier'); [void]$feld.Add($u)
        foreach ($g in $script:Gruppen) {
            $inGruppe = @($teil | Where-Object gruppe -eq $g | Sort-Object @{ e = { -not $_.letzter } }, { Get-LebensmittelName $_.name })
            if (-not $inGruppe.Count) { continue }
            $t = New-Text (L $g) 'Leise' 12.5; $t.Margin = '0,2,0,5'; [void]$feld.Add($t)
            $w = New-Object Windows.Controls.WrapPanel; $w.Margin = '0,0,0,6'
            foreach ($l in $inGruppe) { [void]$w.Children.Add((New-Kachel $l ($l.name -in $gegessen) ($monat -le $dieser) (Get-Punkte $l $alle))) }
            [void]$feld.Add($w)
        }
    }
    # Gegessenes, das nicht (mehr) in der Liste steht, bleibt sichtbar
    $rest = @($gegessen | Where-Object { $_ -notin @($liste | ForEach-Object name) })
    if ($rest) { $t = New-Text (L "Außerdem gegessen: {0}" $(($rest | ForEach-Object { Get-LebensmittelName $_ }) -join ', ')) 'Leise' 12.5; $t.Margin = '0,4,0,8'; [void]$feld.Add($t) }
    if ($kalender.lebensmittel.Count) { [void]$feld.Add((New-Sammlung $kalender $alle $monat.Year)) }
    $naechster = $monat.AddMonths(1)
    $kommt = @(Get-Saison $kalender $naechster.Month | Where-Object neu | ForEach-Object { Get-LebensmittelName $_.name } | Sort-Object)
    if ($kommt) { $t = New-Text (L "Frisch dazu im {0}: {1}" $($naechster.ToString('MMMM', $script:Kultur)) $($kommt -join ', ')) 'Leise'; $t.Margin = '0,8,0,8'; [void]$feld.Add($t) }
    if ($kalender.weg.Count) {
        $k = New-FlachKnopf (L "{0} ausgeblendet, wieder zeigen …" $($kalender.weg.Count)) $null {
            $m = New-Object Windows.Controls.ContextMenu
            foreach ($n in @((Get-Anpassung (Get-Region)).weg | Sort-Object)) { New-Menuepunkt $m (Get-LebensmittelName $n) $n { $r = Get-Region; $a = Get-Anpassung $r; $n = $this.Tag; $a.weg = @($a.weg | Where-Object { $_ -ne $n }); Save-Anpassung $r $a; Update-Leiste } }
            $m.PlacementTarget = $this; $m.Placement = 'Bottom'; $m.IsOpen = $true
        }
        $k.HorizontalAlignment = 'Left'; $k.FontSize = 12.5; $k.Margin = '0,4,0,0'; [void]$feld.Add($k)
    }
}

function Set-Region([string]$region) {
    $script:einst.gourmetRegion = Get-Kennung $region.Trim(); Save-Einstellungen; Reset-Kalender; Update-Leiste
}
function Register-GourmetKlicks {
    $bu.GFrueher.Add_Click({ $script:gourmetMonat = $script:gourmetMonat.AddMonths(-1); Update-Buch })
    $bu.GSpaeter.Add_Click({ $script:gourmetMonat = $script:gourmetMonat.AddMonths(1); Update-Buch })
    $bu.GJetzt.Add_Click({ $script:gourmetMonat = $null; $script:buchStand = ''; Update-Buch })
    # Nur eine echte Änderung legt die Region fest, sonst folgt sie weiter dem Startort.
    $script:regionFertig = { if ($script:buch -and (Get-Kennung $bu.GRegion.Text.Trim()) -ne (Get-Region)) { Set-Region $bu.GRegion.Text } }
    $bu.GRegion.Add_LostFocus($script:regionFertig)
    $bu.GRegion.Add_KeyDown({ if ($_.Key -eq 'Return') { & $script:regionFertig } })
    $bu.GRegionWahl.Add_Click({
        $m = New-Object Windows.Controls.ContextMenu
        New-Menuepunkt $m (L 'Nach meinem Startort') '' { $bu.GRegion.Text = ''; Set-Region '' }
        foreach ($r in (Get-Regionen)) { New-Menuepunkt $m (Get-Anzeige $r) $r { Set-Region $this.Tag } }
        $m.PlacementTarget = $bu.GRegionWahl; $m.Placement = 'Bottom'; $m.IsOpen = $true
    })
    $bu.GEigen.Add_Click({ Show-Lebensmittel '' })
    $bu.GNeuErstellen.Add_Click({ Start-Kalender (Get-Region) })
    $bu.GLeiste.Add_Click({ $script:einst.gourmet = -not $script:einst.gourmet; Save-Einstellungen; $script:buchStand = ''; Update-Leiste })
}

# Kurzer Stand in der Leiste, ein Klick öffnet die Seite
function Add-GourmetZeile($ziel) {
    if (-not $script:einst.gourmet) { return }
    $kalender = Get-Kalender (Get-Region); $liste = @(Get-Saison $kalender $script:heute.Month | Where-Object art -eq 'frisch')
    $gegessen = @(Get-MonatGegessen @(Get-Gegessen) $script:heute)
    $offen = @($liste | Where-Object { $_.name -notin $gegessen } | Sort-Object @{ e = { -not $_.letzter } }, @{ e = { -not $_.neu } }, name)
    $u = New-Text (L 'Gourmet-Event') 'Leise' 12.5; $u.FontWeight = 'SemiBold'; $u.Margin = '6,12,0,2'; [void]$ziel.Children.Add($u)
    $s = New-Object Windows.Controls.StackPanel
    $stufe = Get-Stufe (Get-Punktestand @(Get-Gegessen))
    [void]$s.Children.Add((New-Text $(if ($liste) { (L "{0}: {1} von {2} · Stufe {3}" $($script:heute.ToString('MMMM', $script:Kultur)) $($liste.Count - $offen.Count) $($liste.Count) $($stufe.nr)) } else { (L 'Region einrichten') }) 'Schrift'))
    if ($liste) {
        $p = New-Object Windows.Controls.ProgressBar; $p.SetResourceReference([Windows.FrameworkElement]::StyleProperty, 'Balken'); $p.Height = 6; $p.Margin = '0,5,0,6'; $p.Maximum = $liste.Count; $p.Value = $liste.Count - $offen.Count
        [Windows.Automation.AutomationProperties]::SetName($p, (L 'Fortschritt im Gourmet-Event')); [void]$s.Children.Add($p)
        $w = New-Object Windows.Controls.StackPanel; $w.Orientation = 'Horizontal'; $w.Margin = '0,0,0,4'
        foreach ($l in @($offen | Select-Object -First 6)) { $b = New-Bildfeld (Get-Bild $l.bild $l.name $l.gruppe) 42; $b.Margin = '0,0,6,0'; [void]$w.Children.Add($b) }
        [void]$s.Children.Add($w)
    }
    $unten = if ($offen) { (L 'Jetzt frisch: ') + (($offen | Select-Object -First 3 | ForEach-Object { Get-LebensmittelName $_.name }) -join ', ') + $(if ($offen.Count -gt 3) { ' …' }) } elseif ($liste) { (L 'Alles Frische probiert') } else { (L "Für {0} fehlt noch der Kalender" (Get-Anzeige $kalender.region)) }
    [void]$s.Children.Add((New-Text $unten 'Leise' 12.5))
    $k = New-Object Windows.Controls.Button; $k.Style = $fenster.FindResource('QuestText'); $k.Content = $s
    [Windows.Automation.AutomationProperties]::SetName($k, (L 'Gourmet-Event öffnen'))
    $k.Add_Click({ $script:gourmetMonat = $null; Show-Buch 'Gourmet' })
    [void]$ziel.Children.Add($k)
}

# --- Kalender für andere Regionen von der KI --------------------------------------------------------
$script:KalenderSchema = '{"type":"object","properties":{"bekannt":{"type":"boolean"},"lebensmittel":{"type":"array","items":{"type":"object","properties":{"name":{"type":"string"},"gruppe":{"type":"string","enum":["Gemüse","Salate","Obst","Kräuter","Weiteres"]},"frisch":{"type":"array","items":{"type":"integer"}},"lager":{"type":"array","items":{"type":"integer"}},"bild":{"type":"string","enum":["",BILDER]}},"required":["name","gruppe","frisch","lager"]}}},"required":["bekannt","lebensmittel"]}'
function ConvertTo-Kalender([string]$region, $antwort) {
    if (-not $antwort.bekannt) { throw (L "Die Region »{0}« ist nicht bekannt. Versuch es mit einem Land oder einer größeren Region." $region) }
    $namen = @{}
    $gut = @(foreach ($l in $antwort.lebensmittel) {
        $name = ([string]$l.name).Trim(); $frisch = @(ConvertFrom-Monate $l.frisch); $lager = @(ConvertFrom-Monate $l.lager | Where-Object { $_ -notin $frisch })
        if (-not $name -or $name.Length -gt 40 -or $namen[$name] -or -not ($frisch.Count + $lager.Count)) { continue }
        $namen[$name] = $true
        [pscustomobject]@{ name = $name; gruppe = $(if ($l.gruppe -in $script:Gruppen) { $l.gruppe } else { 'Weiteres' }); frisch = $frisch -join ','; lager = $lager -join ','; bild = $(if ($l.bild -in $script:Motive) { [string]$l.bild } else { '' }) }
    })
    if ($gut.Count -lt 10) { throw (L 'Der Kalender kam unvollständig zurück. Bitte nochmal versuchen.') }
    [pscustomobject]@{ region = $region; quelle = ''; ki = $true; lebensmittel = $gut }
}
function Start-Kalender([string]$region) {
    if ($script:kalenderLauf) { return }
    try {
        $lauf = Start-KiLauf (Join-Path $script:SaisonOrdner 'kalender.txt') $script:KalenderSchema.Replace('BILDER', (($script:Motive | ForEach-Object { "`"$_`"" }) -join ',')) "REGION: $region`nSPRACHE: $(Get-SprachName)"
        $script:kalenderLauf = $lauf + @{ region = $region; ende = (Get-Date).AddMinutes(5) }
        $kalenderuhr.Start(); Show-Meldung ''
    } catch { Show-Meldung (L "Kalender nicht erstellt: {0}" $($_.Exception.Message)) }
    $script:buchStand = ''; Update-Buch
}
function Stop-Kalender {
    $kalenderuhr.Stop()
    if ($script:kalenderLauf) { Close-KiLauf $script:kalenderLauf; $script:kalenderLauf = $null }
}
$kalenderuhr = New-Object Windows.Threading.DispatcherTimer
$kalenderuhr.Interval = [timespan]::FromMilliseconds(500)
$kalenderuhr.Add_Tick({
    $lauf = $script:kalenderLauf
    if (-not $lauf) { $kalenderuhr.Stop(); return }
    $fehler = ''; $k = $null
    if (Test-KiFertig $lauf) {
        try {
            $k = ConvertTo-Kalender $lauf.region (Read-KiAntwort $lauf)
            [void][IO.Directory]::CreateDirectory($script:EigenerSaisonOrdner)
            [IO.File]::WriteAllText((Join-Path $script:EigenerSaisonOrdner (Get-RegionDatei $lauf.region)), (ConvertTo-Json $k -Depth 5), $script:Utf8)
        } catch { $k = $null; $fehler = Get-ErsteZeile $_.Exception.Message }
    } elseif ((Get-Date) -gt $lauf.ende) { $fehler = (L 'Es hat zu lange gedauert.') } else { return }
    Stop-Kalender; Reset-Kalender; Update-Leiste
    if ($fehler) { Show-Meldung (L "Kalender nicht erstellt: {0}" $fehler) } else { Show-Meldung (L "Kalender für {0}: {1} Lebensmittel" $($k.region) $($k.lebensmittel.Count)) 'Fertig' }
})

# --- Eigene Lebensmittel ----------------------------------------------------------------------------
$script:LebensmittelXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Lebensmittel" Width="470" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True" ShowInTaskbar="False"
        Background="Transparent" ResizeMode="NoResize" WindowStartupLocation="CenterScreen" FontFamily="Segoe UI" FontSize="14"
        Foreground="{DynamicResource Schrift}" UseLayoutRounding="True">
  RESSOURCEN
  </Window.Resources>
  <Border Background="{DynamicResource HinterFest}" BorderBrush="{DynamicResource Akzent}" BorderThickness="1" CornerRadius="8">
    <StackPanel Margin="22,18,22,20">
      <TextBlock x:Name="Titel" FontFamily="{DynamicResource Zier}" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}"/>
      <DockPanel Margin="0,14,0,0">
        <Border x:Name="Bild" DockPanel.Dock="Left" Width="92" Height="92" CornerRadius="5" Margin="0,0,14,0"/>
        <StackPanel>
          <TextBlock Text="Name" FontSize="12.5" Foreground="{DynamicResource Leise}" Margin="0,0,0,4"/>
          <TextBox x:Name="Name" MaxLength="40" AutomationProperties.Name="Name des Lebensmittels"/>
          <StackPanel Orientation="Horizontal" Margin="0,8,0,0">
            <Button x:Name="BildWahl" Style="{StaticResource Flach}" Content="Bild wählen"/>
            <Button x:Name="BildEigen" Style="{StaticResource Flach}" Content="Eigenes Bild …"/>
            <Button x:Name="BildAuto" Style="{StaticResource Flach}" Content="Zurücksetzen" Margin="0" AutomationProperties.Name="Bild zurücksetzen"/>
          </StackPanel>
        </StackPanel>
      </DockPanel>
      <ScrollViewer x:Name="BildFeld" Height="190" Visibility="Collapsed" VerticalScrollBarVisibility="Auto" Margin="0,10,0,0"><WrapPanel x:Name="BildListe"/></ScrollViewer>
      <TextBlock Text="Gruppe" FontSize="12.5" Foreground="{DynamicResource Leise}" Margin="0,14,0,4"/>
      <WrapPanel x:Name="Gruppe"/>
      <TextBlock Text="Monate: einmal klicken heißt frisch, zweimal aus dem Lager" FontSize="12.5" Foreground="{DynamicResource Leise}" Margin="0,10,0,4"/>
      <UniformGrid x:Name="Monate" Columns="4"/>
      <TextBlock x:Name="Fehler" Foreground="{DynamicResource Fehler}" FontSize="12.5" TextWrapping="Wrap" Margin="0,8,0,0" MinHeight="18"/>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,8,0,0">
        <Button x:Name="Abbrechen" Style="{StaticResource Flach}" Content="Abbrechen" IsCancel="True"/>
        <Button x:Name="Speichern" Style="{StaticResource Flach}" Content="Speichern" IsDefault="True" Margin="0"/>
      </StackPanel>
    </StackPanel>
  </Border>
</Window>
'@
function Update-Monatsknopf($k) {
    $art = $ld.monate[[int]$k.Tag]; $name = $script:Monatsnamen[$k.Tag - 1]
    $k.Content = $name.Substring(0, [Math]::Min(3, $name.Length)) + $(switch ($art) { 1 { (L ' frisch') } 2 { (L ' Lager') } })
    $k.SetResourceReference([Windows.Controls.Control]::BorderBrushProperty, $(switch ($art) { 1 { 'Akzent' } 2 { 'Bonus' } default { 'Rand' } }))
    [Windows.Automation.AutomationProperties]::SetName($k, "$name$(switch ($art) { 1 { (L ', frisch') } 2 { (L ', Lager') } })")
}
function Save-Lebensmittel {
    $name = Get-LebensmittelKennung $ld.Name.Text.Trim()
    if (-not $name) { throw (L 'Der Name fehlt noch.') }
    $frisch = @(1..12 | Where-Object { $ld.monate[$_] -eq 1 }); $lager = @(1..12 | Where-Object { $ld.monate[$_] -eq 2 })
    if (-not ($frisch.Count + $lager.Count)) { throw (L 'Wähl mindestens einen Monat aus.') }
    if ($name -ne $ld.alt -and ((Get-Kalender $ld.region).lebensmittel | Where-Object { $_.name -eq $name })) { throw (L "»{0}« gibt es schon." $name) }
    $a = Get-Anpassung $ld.region
    # Ein umbenannter Eintrag aus dem Kalender soll nicht zusätzlich unter dem alten Namen stehen bleiben.
    if ($ld.alt -and $name -ne $ld.alt -and -not ($a.eigene | Where-Object { $_.name -eq $ld.alt })) { $a.weg = @($a.weg) + $ld.alt }
    $a.weg = @($a.weg | Where-Object { $_ -ne $name })
    $a.eigene = @($a.eigene | Where-Object { $_.name -notin $name, $ld.alt }) + [pscustomobject]@{ name = $name; gruppe = $ld.gruppe; frisch = $frisch -join ','; lager = $lager -join ','; bild = $ld.bild }
    Save-Anpassung $ld.region $a
}
# Ohne eigene Wahl richtet sich das Bild nach Name und Gruppe.
function Update-Dialogbild {
    $p = New-Object Windows.Media.ImageBrush (Get-Bild $ld.bild $ld.Name.Text $ld.gruppe); $ld.Bildrahmen.Background = $p
    $ld.BildAuto.Visibility = if ($ld.bild) { 'Visible' } else { 'Collapsed' }
}
function Show-Bildauswahl {
    if ($ld.BildFeld.Visibility -eq 'Visible') { $ld.BildFeld.Visibility = 'Collapsed'; return }
    if (-not $ld.BildListe.Children.Count) {
        foreach ($b in $script:Bildnamen) {
            $k = New-FlachKnopf '' $b { $ld.bild = $this.Tag; $ld.BildFeld.Visibility = 'Collapsed'; Update-Dialogbild }
            $k.Content = New-Bildfeld (Get-Bild $b '' '') 58; $k.Padding = '0'; $k.Margin = '0,0,5,5'; [Windows.Automation.AutomationProperties]::SetName($k, (L "Bild {0}" $b)); [void]$ld.BildListe.Children.Add($k)
        }
    }
    $ld.BildFeld.Visibility = 'Visible'
}
function Select-EigenesBild {
    $d = New-Object Microsoft.Win32.OpenFileDialog; $d.Filter = 'Bilder|*.jpg;*.jpeg;*.png;*.bmp;*.gif;*.tif;*.tiff'
    if (-not $d.ShowDialog($ld.fenster)) { return }
    try { $ld.bild = Import-Bild $d.FileName; Update-Dialogbild } catch { $ld.Fehler.Text = $_.Exception.Message }
}
function Show-Lebensmittel([string]$name) {
    $stile = [regex]::Match($script:BuchXaml, '(?s)<Window\.Resources>.*?(?=</Window\.Resources>)').Value
    $dialog = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml](Convert-Xaml $script:LebensmittelXaml).Replace('RESSOURCEN', $stile))))
    $dialog.Resources.MergedDictionaries.Add($script:farben)
    $region = Get-Region; $l = (Get-Kalender $region).lebensmittel | Where-Object { $name -and $_.name -eq $name } | Select-Object -First 1
    $script:ld = @{ fenster = $dialog; region = $region; alt = $name; gruppe = $(if ($l) { $l.gruppe } else { 'Gemüse' }); monate = @{} }
    foreach ($n in 'Titel', 'Name', 'Fehler', 'BildAuto', 'BildFeld', 'BildListe') { $script:ld[$n] = $dialog.FindName($n) }
    $ld.GruppenFeld = $dialog.FindName('Gruppe')
    $ld.bild = [string]$l.bild; $ld.Bildrahmen = $dialog.FindName('Bild')
    $ld.Titel.Text = if ($l) { Get-LebensmittelName $l.name } else { (L 'Eigenes Lebensmittel') }; $ld.Name.Text = Get-LebensmittelName $name
    foreach ($m in 1..12) { $ld.monate[$m] = if ($m -in $l.frisch) { 1 } elseif ($m -in $l.lager) { 2 } else { 0 } }
    foreach ($g in $script:Gruppen) {
        $k = New-FlachKnopf (L $g) $g { $ld.gruppe = $this.Tag; foreach ($x in $ld.GruppenFeld.Children) { Set-Rahmen $x ($x.Tag -eq $ld.gruppe) }; Update-Dialogbild }
        Set-Rahmen $k ($g -eq $ld.gruppe); $k.Margin = '0,0,6,6'; [void]$ld.GruppenFeld.Children.Add($k)
    }
    foreach ($m in 1..12) {
        $k = New-FlachKnopf '' $m { $ld.monate[[int]$this.Tag] = ($ld.monate[[int]$this.Tag] + 1) % 3; $ld.Fehler.Text = ''; Update-Monatsknopf $this }
        $k.Margin = '0,0,6,6'; $k.Padding = '4,6'; Update-Monatsknopf $k; [void]$dialog.FindName('Monate').Children.Add($k)
    }
    Update-Dialogbild
    $ld.Name.Add_TextChanged({ Update-Dialogbild })
    $dialog.FindName('BildWahl').Add_Click({ Show-Bildauswahl })
    $dialog.FindName('BildEigen').Add_Click({ Select-EigenesBild })
    $ld.BildAuto.Add_Click({ $ld.bild = ''; Update-Dialogbild })
    $dialog.FindName('Speichern').Add_Click({ try { Save-Lebensmittel } catch { $ld.Fehler.Text = $_.Exception.Message; return }; $ld.fenster.Close(); Update-Leiste })
    $dialog.Add_MouseLeftButtonDown({ $ld.fenster.DragMove() })
    $dialog.Add_ContentRendered({ [void]$ld.Name.Focus() })
    $dialog.Owner = if ($script:buch) { $script:buch } else { $fenster }
    [void]$dialog.ShowDialog()
}
