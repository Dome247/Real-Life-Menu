# Bilder, Punkte, Stufen und Medaillen im Gourmet-Event. Wird von Questleiste.ps1 geladen.

# --- Bilder -----------------------------------------------------------------------------------------
# Mitgelieferte Bilder heißen wie das Lebensmittel (saison\bilder\gruenkohl.jpg), eigene liegen bei den persönlichen Daten.
$script:BilderOrdner = Join-Path $PSScriptRoot 'saison\bilder'
$script:EigeneBilder = Join-Path (Split-Path $script:QuestDatei) 'saison\bilder'
$script:bildSpeicher = @{}
$script:Gruppenbilder = 'gemuese', 'salate', 'obst', 'kraeuter', 'weiteres'

function ConvertTo-Bildname([string]$text) {
    ($text.ToLower().Replace('ä', 'ae').Replace('ö', 'oe').Replace('ü', 'ue').Replace('ß', 'ss') -replace '[^a-z0-9]+', '-').Trim('-')
}
$script:Bildnamen = @(if (Test-Path -LiteralPath $script:BilderOrdner) { Get-ChildItem -LiteralPath $script:BilderOrdner -Filter *.jpg | ForEach-Object BaseName })
$script:Motive = @($script:Bildnamen | Where-Object { $_ -notin $script:Gruppenbilder })
# Andere Namen und Einzahl. Links steht, was im Namen vorkommt.
$script:AndereNamen = [ordered]@{
    apfel = 'aepfel'; karotte = 'moehren'; ruebli = 'moehren'; porree = 'lauch'; marille = 'aprikosen'; paradeiser = 'tomaten'; erdaepfel = 'kartoffeln'; karfiol = 'blumenkohl'
    kohlsprosse = 'rosenkohl'; kohlkoepf = 'weisskohl'; blaukraut = 'rotkohl'; weisskraut = 'weisskohl'; kuerbis = 'kuerbisse'; zwetschge = 'pflaumen-und-zwetschgen'; pflaume = 'pflaumen-und-zwetschgen'
    mais = 'zuckermais'; bohne = 'gruene-bohnen'; kirsche = 'suesskirschen'; traube = 'weintrauben'; nektarine = 'pfirsiche'; melone = 'honigmelonen'; gurke = 'salatgurken'; sellerie = 'knollensellerie'
    ruebe = 'mai-und-herbstrueben'; walnuss = 'walnuesse'; haselnuss = 'haselnuesse'; marone = 'esskastanien'; kastanie = 'esskastanien'; kokosnuss = 'kokosnuesse'; granatapfel = 'granataepfel'
    boysenbeere = 'brombeeren'; cranberr = 'preiselbeeren'; chili = 'chilischoten'; okra = 'okraschoten'; clementine = 'mandarinen'; maracuja = 'passionsfruechte'; passionsfrucht = 'passionsfruechte'
    pilz = 'champignons'; forelle = 'fisch'; lachs = 'fisch'; karpfen = 'fisch'; hering = 'fisch'; zander = 'fisch'; makrele = 'fisch'; dorsch = 'fisch'; scholle = 'fisch'; auster = 'muscheln'; krabbe = 'garnelen'
    reh = 'wildfleisch'; rehrueck = 'wildfleisch'; rehkeule = 'wildfleisch'; rehfleisch = 'wildfleisch'; hirsch = 'wildfleisch'; wildschwein = 'wildfleisch'; lamm = 'wildfleisch'; endivie = 'endivien'; chicoree = 'chinakohl'; ei = 'eier'
}
# Das passende mitgelieferte Bild zum Namen, sonst leer.
function Find-Bild([string]$name) {
    $n = ConvertTo-Bildname (Get-LebensmittelKennung $name)
    if ($n -in $script:Motive) { return $n }
    # Längster Treffer zuerst: "schwarze Johannisbeeren" vor "Johannisbeeren"
    $treffer = @(foreach ($b in $script:Motive) { $stamm = $b -replace '(en|n|e|s)$', ''; if ($stamm.Length -ge 4 -and $n.Contains($stamm)) { [pscustomobject]@{ bild = $b; laenge = $stamm.Length } } }
        foreach ($k in $script:AndereNamen.Keys) { if ($(if ($k.Length -lt 4) { $k -in ($n -split '-') } else { $n.Contains($k) })) { [pscustomobject]@{ bild = $script:AndereNamen[$k]; laenge = $k.Length } } }) |
        Sort-Object laenge -Descending | Select-Object -First 1
    [string]$treffer.bild
}
# Name des Bilds, das gezeigt wird: selbst gewählt, sonst nach Name, sonst nach Gruppe
function Get-Bilddatei([string]$bild) { foreach ($o in $script:EigeneBilder, $script:BilderOrdner) { $d = Join-Path $o "$bild.jpg"; if (Test-Path -LiteralPath $d) { return $d } } }
# PowerShell unterscheidet keine Großbuchstaben: Get-BildName in Questbild.ps1 ist eine andere Funktion.
function Get-EssBildname([string]$bild, [string]$name, [string]$gruppe) {
    foreach ($b in { $bild }, { Find-Bild $name }, { ConvertTo-Bildname $gruppe }) { $n = & $b; if ($n -match '^[a-z0-9-]+$' -and (Get-Bilddatei $n)) { return $n } }
    'weiteres'
}
function Get-Bild([string]$bild, [string]$name, [string]$gruppe) {
    foreach ($b in $bild, (Find-Bild $name), (ConvertTo-Bildname $gruppe), 'weiteres') {
        if ($b -notmatch '^[a-z0-9-]+$') { continue }
        if ($script:bildSpeicher[$b]) { return $script:bildSpeicher[$b] }
        foreach ($o in $script:EigeneBilder, $script:BilderOrdner) {
            $datei = Join-Path $o "$b.jpg"
            if (-not (Test-Path -LiteralPath $datei)) { continue }
            try { $script:bildSpeicher[$b] = Read-Bild $datei 200; return $script:bildSpeicher[$b] } catch { }
        }
    }
}
function Read-Bild([string]$datei, [int]$breite) {
    $i = New-Object Windows.Media.Imaging.BitmapImage
    $i.BeginInit(); $i.CacheOption = 'OnLoad'; if ($breite) { $i.DecodePixelWidth = $breite }; $i.UriSource = [uri]$datei; $i.EndInit(); $i.Freeze()
    $i
}
# Schneidet ein eigenes Bild quadratisch zu, verkleinert es und gibt seinen Namen zurück.
function Import-Bild([string]$datei, [string]$ordner = $script:EigeneBilder) {
    try { $q = Read-Bild $datei 600 } catch { throw (L 'Diese Datei lässt sich nicht als Bild öffnen.') }
    $s = [Math]::Min($q.PixelWidth, $q.PixelHeight)
    $c = New-Object Windows.Media.Imaging.CroppedBitmap $q, (New-Object Windows.Int32Rect ([int](($q.PixelWidth - $s) / 2)), ([int](($q.PixelHeight - $s) / 2)), $s, $s)
    $k = New-Object Windows.Media.Imaging.TransformedBitmap $c, (New-Object Windows.Media.ScaleTransform (200 / $s), (200 / $s))
    $enc = New-Object Windows.Media.Imaging.JpegBitmapEncoder; $enc.QualityLevel = 90; $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($k))
    [void][IO.Directory]::CreateDirectory($ordner)
    $name = 'eigen-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
    $d = [IO.File]::Create((Join-Path $ordner "$name.jpg")); try { $enc.Save($d) } finally { $d.Close() }
    $name
}
# Bild mit runden Ecken auf dunklem Grund, wie ein Platz im Inventar. Die Bilder haben denselben Grund.
function New-Bildfeld($bild, [int]$groesse, [int]$ecke = 5) {
    $r = New-Object Windows.Controls.Border; $r.Width = $groesse; $r.Height = $groesse; $r.CornerRadius = $ecke
    if ($bild) { $p = New-Object Windows.Media.ImageBrush $bild; $p.Stretch = 'UniformToFill'; [Windows.Media.RenderOptions]::SetBitmapScalingMode($r, 'HighQuality'); $r.Background = $p }
    else { $r.Background = New-Pinsel (ConvertTo-Farbe '#180F0C') }
    $r
}

# --- Punkte und Stufen ------------------------------------------------------------------------------
# Frisch 10, letzte Gelegenheit 15, aus dem Lager 5. Zum allerersten Mal gegessen gibt 5 dazu.
$script:Stufentitel = (L 'Krümelsucher'), (L 'Naschkatze'), (L 'Marktgänger'), (L 'Topfgucker'), (L 'Kräuterkenner'), (L 'Küchenheld'), (L 'Feinschmecker'), (L 'Gaumenmeister'), (L 'Saisonmeister'), (L 'Gourmet-Legende')
function Get-Punkte($l, $gegessen) {
    $p = if ($l.art -eq 'lager') { 5 } elseif ($l.letzter) { 15 } else { 10 }
    if (-not @($gegessen | Where-Object { $_.name -eq $l.name }).Count) { $p += 5 }
    $p
}
# Einträge ohne gespeicherte Punkte (ältere, oder über quest.ps1) zählen 10.
function Get-Eintragspunkte($e) { if ($null -ne $e.punkte) { [int]$e.punkte } else { 10 } }
function Get-Punktestand($gegessen) { $s = 0; foreach ($e in $gegessen) { $s += Get-Eintragspunkte $e }; $s }
# Stufe n beginnt bei 25 * n * (n - 1) Punkten: 0, 50, 150, 300, 500 ...
function Get-Stufe([int]$punkte) {
    $n = 1; while ($punkte -ge 25 * ($n + 1) * $n) { $n++ }
    [pscustomobject]@{ nr = $n; titel = $script:Stufentitel[[Math]::Min($n, $script:Stufentitel.Count) - 1]; von = 25 * $n * ($n - 1); bis = 25 * ($n + 1) * $n }
}
# Medaillen des Monats: ab so vielen frischen Lebensmitteln
$script:Medaillen = @(@{ name = (L 'Bronze'); anteil = 0.25; farbe = '#C07F45' }, @{ name = (L 'Silber'); anteil = 0.6; farbe = '#BCC3CC' }, @{ name = (L 'Gold'); anteil = 1.0; farbe = '#E8B93C' })
function Get-Medaillenziel($medaille, [int]$anzahl) { [int][Math]::Ceiling([Math]::Round($medaille.anteil * $anzahl, 6)) }
function Get-Medaille([int]$fertig, [int]$anzahl) {
    $beste = ''
    if ($anzahl) { foreach ($m in $script:Medaillen) { if ($fertig -ge (Get-Medaillenziel $m $anzahl)) { $beste = $m.name } } }
    $beste
}
function Get-MonatStand([datetime]$monat) {
    $frisch = @(Get-Saison (Get-Kalender (Get-Region)) $monat.Month | Where-Object art -eq 'frisch'); $g = @(Get-MonatGegessen @(Get-Gegessen) $monat)
    @{ anzahl = $frisch.Count; fertig = @($frisch | Where-Object { $_.name -in $g }).Count }
}
# Was hat das Abhaken gebracht? Vergleicht vorher und nachher.
function Get-Belohnungstext($vorher, $nachher, $altMonat, $neuMonat) {
    $plus = (Get-Punktestand $nachher) - (Get-Punktestand $vorher)
    if ($plus -le 0) { return '' }
    $teile = @((L "+{0} Punkte" $plus))
    $m = Get-Medaille $neuMonat.fertig $neuMonat.anzahl
    if ($m -and $m -ne (Get-Medaille $altMonat.fertig $altMonat.anzahl)) { $teile += (L "Medaille in {0}!" $m) }
    $s = Get-Stufe (Get-Punktestand $nachher)
    if ($s.nr -gt (Get-Stufe (Get-Punktestand $vorher)).nr) { $teile += (L "Stufe {0} erreicht: {1}!" $($s.nr) $($s.titel)) }
    $teile -join ' · '
}

# --- Anzeige ----------------------------------------------------------------------------------------
# Balken wandert sichtbar zum neuen Stand, solange dieselbe Sache gezeigt wird.
function Set-Balken($balken, [double]$max, [double]$wert, [string]$was) {
    $eigenschaft = [Windows.Controls.Primitives.RangeBase]::ValueProperty; $alt = $balken.Value
    $balken.BeginAnimation($eigenschaft, $null); $balken.Maximum = [Math]::Max(1, $max); $balken.Value = $wert
    if ($balken.Tag -eq $was -and $alt -ne $wert) {
        $a = New-Object Windows.Media.Animation.DoubleAnimation $alt, $wert, ([Windows.Duration][timespan]::FromMilliseconds(600))
        $a.FillBehavior = 'Stop'; $balken.BeginAnimation($eigenschaft, $a)
    }
    $balken.Tag = $was
}
function New-Medaillenbild($medaille, [bool]$an, [int]$ziel) {
    $g = New-Object Windows.Controls.Grid; $g.Width = 30; $g.Height = 30; $g.HorizontalAlignment = 'Right'
    $e = New-Object Windows.Shapes.Ellipse; $e.StrokeThickness = 2
    if ($an) { $e.Fill = New-Pinsel (ConvertTo-Farbe $medaille.farbe); $e.Stroke = New-Pinsel (Merge-Farbe (ConvertTo-Farbe $medaille.farbe) (ConvertTo-Farbe '#FFFFFF') 0.45) }
    else { $e.SetResourceReference([Windows.Shapes.Shape]::FillProperty, 'HinterFest'); $e.Stroke = New-Pinsel (ConvertTo-Farbe $medaille.farbe) }
    [void]$g.Children.Add($e)
    # Noch nicht erreicht: Zahl der nötigen Lebensmittel, sonst ein Stern
    $t = New-Text $(if ($an) { [string][char]0xE735 } else { [string]$ziel }) 'Leise' $(if ($an) { 14 } else { 12 })
    if ($an) { $t.FontFamily = 'Segoe MDL2 Assets'; $t.Foreground = New-Pinsel (ConvertTo-Farbe '#2A1C10') }
    $t.HorizontalAlignment = 'Center'; $t.VerticalAlignment = 'Center'; [void]$g.Children.Add($t)
    [Windows.Automation.AutomationProperties]::SetName($t, (L "Medaille {0}{1}" $($medaille.name) $(if ($an) { (L ', erreicht') } else { (L ", ab {0}" $ziel) })))
    $g
}
function Update-Spielstand($frisch, [int]$fertig, $alle, [string]$monat) {
    Set-Balken $bu.GBalken $frisch.Count $fertig $monat
    $bu.GMedaillen.Children.Clear()
    for ($i = 0; $i -lt 3; $i++) {
        $m = $script:Medaillen[$i]; $ziel = Get-Medaillenziel $m $frisch.Count
        $b = New-Medaillenbild $m ($frisch.Count -and $fertig -ge $ziel) $ziel; [Windows.Controls.Grid]::SetColumn($b, $i); [void]$bu.GMedaillen.Children.Add($b)
    }
    $bu.GFortschritt.Visibility = if ($frisch.Count) { 'Visible' } else { 'Collapsed' }
    $punkte = Get-Punktestand $alle; $s = Get-Stufe $punkte
    $bu.GStufe.Text = [string]$s.nr; $bu.GStufeTitel.Text = $s.titel
    $bu.GPunkte.Text = (L "{0} Punkte · noch {1} bis Stufe {2}" $punkte $($s.bis - $punkte) $($s.nr + 1))
    Set-Balken $bu.GStufeBalken ($s.bis - $s.von) ($punkte - $s.von) (L "Stufe {0}" $($s.nr))
}

# Karte mit Bild. Offenes ist abgedunkelt, Gegessenes leuchtet und trägt einen Haken.
function New-Karte($l, [bool]$gegessen, [int]$punkte) {
    $s = New-Object Windows.Controls.StackPanel; $s.Width = 104
    $g = New-Object Windows.Controls.Grid; $g.Height = 92; $g.Margin = '0,6,0,0'
    $grund = New-Object Windows.Controls.Border; $grund.Width = 92; $grund.CornerRadius = 5; $grund.Background = New-Pinsel (ConvertTo-Farbe '#180F0C'); [void]$g.Children.Add($grund)
    $b = New-Bildfeld (Get-Bild $l.bild $l.name $l.gruppe) 92; if (-not $gegessen) { $b.Opacity = 0.72 }; [void]$g.Children.Add($b)
    $schild = { param([string]$text, [string]$farbe, [string]$grundfarbe, $waag, $senk)
        $r = New-Object Windows.Controls.Border; $r.CornerRadius = 3; $r.Padding = '5,1'; $r.Margin = '10,4'; $r.HorizontalAlignment = $waag; $r.VerticalAlignment = $senk
        $r.Background = New-Pinsel (ConvertTo-Farbe $grundfarbe); $t = New-Text $text 'Schrift' 11; $t.Foreground = New-Pinsel (ConvertTo-Farbe $farbe); $t.FontWeight = 'SemiBold'; $r.Child = $t; [void]$g.Children.Add($r) }
    if ($gegessen) {
        $k = New-Object Windows.Controls.Border; $k.Width = 26; $k.Height = 26; $k.CornerRadius = 13; $k.HorizontalAlignment = 'Right'; $k.VerticalAlignment = 'Top'; $k.Margin = '0,3,9,0'
        $k.Background = New-Pinsel (ConvertTo-Farbe '#5FA04A'); $t = New-Text ([string][char]0xE73E) 'Schrift' 14; $t.FontFamily = 'Segoe MDL2 Assets'; $t.Foreground = [Windows.Media.Brushes]::White
        $t.HorizontalAlignment = 'Center'; $t.VerticalAlignment = 'Center'; $k.Child = $t; [void]$g.Children.Add($k)
    } else {
        if ($l.letzter) { & $schild (L 'letzter Monat') '#2A1C10' '#E8B93C' 'Left' 'Top' } elseif ($l.neu) { & $schild (L 'neu') '#FFFFFF' '#3E7A2E' 'Left' 'Top' }
        & $schild "+$punkte" '#F4E6C8' '#3A2A1C' 'Right' 'Bottom'
    }
    [void]$s.Children.Add($g)
    $t = New-Text (Get-LebensmittelName $l.name) $(if ($gegessen) { 'Fertig' } else { 'Schrift' }) 12.5; $t.TextWrapping = 'Wrap'; $t.TextAlignment = 'Center'; $t.Height = 36; $t.Margin = '3,5,3,2'; $t.TextTrimming = 'CharacterEllipsis'
    [void]$s.Children.Add($t)
    $s
}

# Sammlung des Jahres nach Gruppen und das zuletzt Gegessene mit Punkten
function New-Sammlung($kalender, $alle, [int]$jahr) {
    $dieses = @($alle | Where-Object { $_.tag -like "$jahr-*" })
    $r = New-Object Windows.Controls.Grid; $r.Margin = '0,14,0,6'
    foreach ($breite in '3*', '2*') { $c = New-Object Windows.Controls.ColumnDefinition; $c.Width = [Windows.GridLength](New-Object Windows.GridLengthConverter).ConvertFromString($breite); $r.ColumnDefinitions.Add($c) }
    $ueber = { param($text) $u = New-Text $text 'Akzent' 17; $u.FontWeight = 'SemiBold'; $u.Margin = '0,0,0,8'; $u.SetResourceReference([Windows.Documents.TextElement]::FontFamilyProperty, 'Zier'); $u }
    $links = New-Object Windows.Controls.StackPanel; $links.Margin = '0,0,28,0'; [void]$links.Children.Add((& $ueber (L "Sammlung {0}" $jahr)))
    foreach ($gr in $script:Gruppen) {
        $soll = @($kalender.lebensmittel | Where-Object gruppe -eq $gr | ForEach-Object name)
        if (-not $soll.Count) { continue }
        $hat = @($dieses | ForEach-Object name | Where-Object { $_ -in $soll } | Sort-Object -Unique).Count
        $z = New-Object Windows.Controls.DockPanel; $z.Margin = '0,0,0,8'
        $b = New-Bildfeld (Get-Bild '' '' $gr) 38; [Windows.Controls.DockPanel]::SetDock($b, 'Left'); [void]$z.Children.Add($b)
        $s = New-Object Windows.Controls.StackPanel; $s.Margin = '10,0,0,0'; $s.VerticalAlignment = 'Center'
        [void]$s.Children.Add((New-Text (L "{0}  {1} von {2}" (L $gr) $hat $($soll.Count)) 'Schrift' 13))
        $p = New-Object Windows.Controls.ProgressBar; $p.SetResourceReference([Windows.FrameworkElement]::StyleProperty, 'Balken'); $p.Height = 6; $p.Margin = '0,4,0,0'; $p.Maximum = $soll.Count; $p.Value = $hat
        [Windows.Automation.AutomationProperties]::SetName($p, (L "Sammlung {0}" (L $gr))); [void]$s.Children.Add($p)
        [void]$z.Children.Add($s); [void]$links.Children.Add($z)
    }
    $rechts = New-Object Windows.Controls.StackPanel; [Windows.Controls.Grid]::SetColumn($rechts, 1); [void]$rechts.Children.Add((& $ueber (L 'Zuletzt gegessen')))
    $letzte = @($alle | Sort-Object tag | Select-Object -Last 6); [array]::Reverse($letzte)
    if (-not $letzte.Count) { [void]$rechts.Children.Add((New-Text (L 'Noch nichts. Klick oben auf ein Bild, sobald du etwas davon gegessen hast.') 'Leise' 13)) }
    foreach ($e in $letzte) {
        $z = New-Object Windows.Controls.DockPanel; $z.Margin = '0,0,0,7'
        $l = $kalender.lebensmittel | Where-Object name -eq $e.name | Select-Object -First 1
        $b = New-Bildfeld (Get-Bild $l.bild $e.name $l.gruppe) 30 4; [Windows.Controls.DockPanel]::SetDock($b, 'Left'); [void]$z.Children.Add($b)
        $p = New-Text "+$(Get-Eintragspunkte $e)" 'Akzent' 13; $p.FontWeight = 'SemiBold'; $p.VerticalAlignment = 'Center'; [Windows.Controls.DockPanel]::SetDock($p, 'Right'); [void]$z.Children.Add($p)
        $t = New-Text "$(Get-LebensmittelName $e.name), $((ConvertFrom-Tag $e.tag).ToString((L 'd. MMM'), $script:Kultur))" 'Schrift' 13; $t.VerticalAlignment = 'Center'; $t.Margin = '10,0,8,0'; $t.TextWrapping = 'NoWrap'; $t.TextTrimming = 'CharacterEllipsis'; [void]$z.Children.Add($t)
        [void]$rechts.Children.Add($z)
    }
    [void]$r.Children.Add($links); [void]$r.Children.Add($rechts)
    $r
}
