# Große Karte im Questbuch: alles Eingetragene mit Ort als Symbol, zum Schieben, Zoomen und Finden. Dazu die Karte fürs Handy.
# Kacheln, Ortssuche und Routen stehen in Karte.ps1, gezeichnet wird in Kartenmaler.cs.

$script:welt = @{ x = -1.0; y = 0.0; z = 13; wahl = @(); suche = '' }   # Mitte: 0 bis 1 auf der Weltkarte
$script:weltEintraege = @(); $script:weltStand = ''; $script:weltZug = $null
$script:paket = $null
$script:PaketDatei = Join-Path $script:KartenOrdner 'handy.zip'

# --- Was auf die Karte gehört ---
function Get-Heim { if ($script:einst.startort) { $h = Get-Ort $script:einst.startort $null; if ($h -and -not $h.fehlt) { $h } } }
function Get-GlossarBild($g, $kl) {
    $eigen = (Get-QuestBilder)[[string]$g.id]
    if ($eigen -and (Get-SymbolDatei $eigen)) { return $eigen }
    if ((Get-Ortskennung $g.titel) -eq 'zuhause') { return 'zuhause' }
    $k = Get-KategorieBild $g.kategorie $kl -eigenes; if ($k) { return $k }
    if ((Get-FeldSchluessel (Get-Frage $g.kategorie $kl) $kl) -eq 'wer') { return 'freunde' }
    $s = Find-Symbol $g.titel; if ($s) { $s } else { 'reise' }
}
# Das Bild einer Kategorie: selbst gewählt, passend zum Namen (Restaurants, Kinos) oder von der Kategorie darüber.
# Mit -eigenes kommt nur etwas zurück, das mehr sagt als das allgemeine Bild. Es gilt dann für alle Einträge ohne eigenes Bild.
function Get-KategorieBild([string]$name, $kl, [switch]$eigenes) {
    $da = @(); $n = $name
    while ($n -and $n -notin $da) {
        $da += $n; $b = (Get-QuestBilder)["kat:$n"]; if ($b -and (Get-SymbolDatei $b)) { return $b }
        if (-not $script:Standardfragen.Contains($n)) { $s = Find-Symbol (Get-Anzeige $n); if ($s) { return $s } }
        $n = Get-Ober $n $kl
    }
    if ($eigenes) { return }
    if ((Get-FeldSchluessel (Get-Frage $name $kl) $kl) -eq 'wer') { 'freunde' } else { 'reise' }
}
# "Orte Restaurants": So findet die Suche nach Orten auch die Unterkategorien.
function Get-Kategoriepfad([string]$name, $kl) { $da = @(); while ($name -and $name -notin $da) { $da += $name; $name = Get-Ober $name $kl }; [array]::Reverse($da); @($da | ForEach-Object { Get-Anzeige $_ }) -join ' ' }
# Der Ort einer Quest: ein besonderer Ort, eine Person mit Adresse oder der eingetragene Text
function Get-QuestOrt($q, $heim) {
    $wohin = Get-Zielort $q; if (-not $wohin) { return }
    $b = Find-BesondererOrt $wohin
    if ($b) { return Get-GlossarOrt $b $heim }
    if (Test-OhneOrt $wohin) { return [pscustomobject]@{ fehlt = $true; ohne = $true } }
    Get-Ort $wohin $heim
}
function Get-KartenEintraege {
    $stand = "$([IO.File]::GetLastWriteTimeUtc($script:QuestDatei).Ticks)|$($script:heute)|$($script:einst.startort)|$($script:einst.verfolgt)|$($script:orte.Count)|$($script:bilderStand)"
    if ($stand -eq $script:weltStand) { return $script:weltEintraege }
    $heim = Get-Heim; $quests = @(Get-Quests); $kl = @(Get-Kategorien)
    # Aktiv ist, was heute in der Leiste steht und noch offen ist.
    $heute = @{}; foreach ($t in @(Get-TagesQuests $quests $script:heute $script:heute)) { if (-not $t.fertig) { $heute[[string]$t.quest.id] = $true } }
    $script:weltEintraege = @(
        foreach ($q in $quests) {
            $wohin = Get-Zielort $q; if (-not $wohin) { continue }
            $o = Get-QuestOrt $q $heim; if ($o.ohne) { continue }
            $fertig = (Get-Gruppe $q $script:heute) -eq 'Erledigt'
            $unter = @($(if ($q.datum) { (ConvertFrom-Tag $q.datum).ToString((L 'ddd, d. MMM'), $script:Kultur) + $(if ($q.zeit) { " $($q.zeit)" }) }), $wohin) -join ' · '
            @{ id = [string]$q.id; art = 'quest'; filter = $(if ($q.bonus) { '*Bonusquests' } else { '*Quests' }); titel = [string]$q.titel; unter = $unter.Trim(' ', '·'); suche = "$($q.titel) $wohin $($q.wer) $($q.notiz)"; ort = $o; bild = Get-BildName $q; farbe = $(if ($q.bonus) { 'Bonus' } else { 'Akzent' }); fertig = $fertig; aktiv = -not $fertig -and ($heute[[string]$q.id] -or $q.id -eq $script:einst.verfolgt); verfolgt = $q.id -eq $script:einst.verfolgt; kontakt = $false; text = "$($q.ort)|$($q.wer)" }
        }
        foreach ($g in @(Get-Glossar | Where-Object { $_.ort })) {
            # Adressen aus Handy-Kontakten werden erst gesucht, wenn du sie in der Liste anklickst.
            $o = if ($g.quelle -eq 'kontakt') { Get-OrtGemerkt $g.ort $heim } else { Get-GlossarOrt $g $heim }; $sterne = Get-SterneText $g
            @{ id = [string]$g.id; art = 'glossar'; filter = [string]$g.kategorie; titel = [string]$g.titel; unter = "$(if ($sterne) { "$sterne · " })$(Get-Anzeige $g.kategorie) · $($g.ort)"; rezension = $(if ($sterne) { ([string]$g.text).Trim() }); suche = "$($g.titel) $(Get-Kategoriepfad $g.kategorie $kl) $($g.ort) $($g.text)"; ort = $o; bild = Get-GlossarBild $g $kl; farbe = 'Schrift'; fertig = $false; aktiv = $true; verfolgt = $g.id -eq $script:einst.verfolgt; kontakt = $g.quelle -eq 'kontakt'; adresse = [string]$g.ort; text = [string]$g.ort }
        }
    )
    foreach ($e in $script:weltEintraege) { if ($e.ort -and -not $e.ort.fehlt) { $p = Get-Weltpunkt $e.ort.lat $e.ort.lon 0; $e.x = $p.X / 256; $e.y = $p.Y / 256 } }
    $script:weltStand = $stand
    $script:weltEintraege
}
# Ausgeblendetes: ganze Gruppen (Kategorie, *Quests, *Bonusquests) und einzelne Einträge
function Test-KarteAus([string]$gruppe, [string]$id) { $gruppe -in $script:einst.karteAus -or $id -in $script:einst.karteWeg }
function Switch-KarteAus([string]$liste, [string]$wert) {
    $da = @($script:einst[$liste] | Where-Object { $_ }); $script:einst[$liste] = [string[]]@(if ($wert -in $da) { $da | Where-Object { $_ -ne $wert } } else { $da + $wert })
    $script:welt.wahl = @(); Save-Einstellungen; Update-Weltkarte; Update-Karte
}
# Von den Quests stehen nur die aktiven auf der Karte, dazu alle Orte und Personen. Die Suche findet auch den Rest.
function Get-Kartentreffer {
    $worte = @((ConvertTo-Suchform $script:welt.suche).Trim() -split ' ' | Where-Object { $_ })
    @(foreach ($e in Get-KartenEintraege) {
        if (-not $worte.Count) { if (($e.aktiv -and -not (Test-KarteAus $e.filter $e.id)) -or $e.id -in $script:welt.wahl) { $e }; continue }
        $t = ConvertTo-Suchform $e.suche; if (-not @($worte | Where-Object { -not $t.Contains($_) }).Count) { $e }
    })
}

# --- Zeichnen ---
function Set-Weltmitte([double]$x, [double]$y) { $script:welt.x = $x - [Math]::Floor($x); $script:welt.y = [Math]::Max(0.0, [Math]::Min(1.0, $y)) }
# Zeigt alle Punkte auf einmal, höchstens bis Stufe 15.
function Show-Weltausschnitt($punkte) {
    $p = @($punkte | Where-Object { $null -ne $_.x }); if (-not $p.Count) { return }
    $mx = $p | ForEach-Object { $_.x } | Measure-Object -Minimum -Maximum; $my = $p | ForEach-Object { $_.y } | Measure-Object -Minimum -Maximum
    $b = [Math]::Max(200, $bu.WFlaeche.ActualWidth - 120); $h = [Math]::Max(160, $bu.WFlaeche.ActualHeight - 120)
    $z = 15; while ($z -gt 3 -and (($mx.Maximum - $mx.Minimum) * 256 * [Math]::Pow(2, $z) -gt $b -or ($my.Maximum - $my.Minimum) * 256 * [Math]::Pow(2, $z) -gt $h)) { $z-- }
    $script:welt.z = $z; Set-Weltmitte (($mx.Minimum + $mx.Maximum) / 2) (($my.Minimum + $my.Maximum) / 2)
}
function Add-Kartenform($ziel, $ort, [string]$farbe, [scriptblock]$lage) {
    $form = $null
    if ($ort.flaeche) {
        $form = New-Object Windows.Shapes.Polygon
        foreach ($p in $ort.flaeche.Split(' ')) { $k = $p.Split(','); $form.Points.Add((& $lage ([double]::Parse($k[1], $script:Inv)) ([double]::Parse($k[0], $script:Inv)))) }
    } elseif ($ort.radius) {
        $m = & $lage $ort.lat $ort.lon; $rand = & $lage ($ort.lat + $ort.radius / 111320) $ort.lon
        $form = New-Object Windows.Shapes.Ellipse; $form.Width = 2 * ($m.Y - $rand.Y); $form.Height = $form.Width
        [Windows.Controls.Canvas]::SetLeft($form, $m.X - $form.Width / 2); [Windows.Controls.Canvas]::SetTop($form, $m.Y - $form.Width / 2)
    }
    if (-not $form) { return }
    $form.StrokeThickness = 1.5; $form.IsHitTestVisible = $false; $form.SetResourceReference([Windows.Shapes.Shape]::StrokeProperty, $farbe)
    $fuellung = New-Object Windows.Media.SolidColorBrush $script:farben[$farbe].Color; $fuellung.Opacity = 0.28; $form.Fill = $fuellung
    [void]$ziel.Children.Add($form)
}
function Add-Kartenweg($ziel, $route, [double]$n, [double]$ax, [double]$ay) {
    # Weltkoordinaten sind vorberechnet; Punkte unter 2 Pixel Abstand fallen weg, sonst ruckelt es bei langen Routen.
    $weg = New-Object Windows.Media.PointCollection; $lx = -1e9; $ly = -1e9
    foreach ($w in $route.welt) {
        $x = $w[0] * $n - $ax; $y = $w[1] * $n - $ay
        if ([Math]::Abs($x - $lx) + [Math]::Abs($y - $ly) -lt 2) { continue }
        $weg.Add([Windows.Point]::new($x, $y)); $lx = $x; $ly = $y
    }
    $weg.Freeze()
    foreach ($strich in @('HinterFest', 6), @('Akzent', 3.5)) {
        $linie = New-Object Windows.Shapes.Polyline; $linie.StrokeThickness = $strich[1]; $linie.StrokeLineJoin = 'Round'; $linie.Points = $weg; $linie.IsHitTestVisible = $false
        $linie.SetResourceReference([Windows.Shapes.Shape]::StrokeProperty, $strich[0]); [void]$ziel.Children.Add($linie)
    }
}
# Namen von Orten, Gewässern und Straßen. Wichtiges zuerst, was sich überdecken würde, fällt weg.
$script:NamenRang = @{ country = 0; state = 1; city = 2; town = 3; village = 4; island = 4; suburb = 5; wasser = 6; quarter = 7; hamlet = 8; neighbourhood = 9; isolated_dwelling = 9; strasse = 10 }
$script:NamenGroesse = @{ country = 17; state = 14; city = 18; town = 15.5; village = 13.5; island = 13.5; suburb = 13; strasse = 11.5 }
function Add-Kartennamen($ziel, $namen, $belegt, [double]$n, [double]$ax, [double]$ay, [double]$breite, [double]$hoehe) {
    $land = New-Object Windows.Media.GeometryGroup; $wasser = New-Object Windows.Media.GeometryGroup; $land.FillRule = 'Nonzero'; $wasser.FillRule = 'Nonzero'; $gesetzt = @{}
    $schrift = New-Object Windows.Media.Typeface 'Segoe UI Semibold'; $anzahl = 0
    foreach ($e in ($namen | Sort-Object { $script:NamenRang[$_.Art] }, Rang)) {
        $x = $e.X * $n - $ax; $y = $e.Y * $n - $ay
        if ($x -lt -40 -or $y -lt -20 -or $x -gt $breite + 40 -or $y -gt $hoehe + 20 -or $anzahl -ge 70) { continue }
        $g = if ($script:NamenGroesse[$e.Art]) { $script:NamenGroesse[$e.Art] } else { 12 }
        $t = New-Object Windows.Media.FormattedText $e.Text, $script:Kultur, 'LeftToRight', $schrift, $g, ([Windows.Media.Brushes]::Black), 1.0
        if ($e.Art -eq 'strasse' -and $e.Laenge * $n -lt $t.Width * 0.8) { continue }
        $w = [Math]::Abs($e.Winkel) * [Math]::PI / 180; $b = $t.Width * [Math]::Cos($w) + $t.Height * [Math]::Sin($w); $h = $t.Width * [Math]::Sin($w) + $t.Height * [Math]::Cos($w)
        $platz = New-Object Windows.Rect ($x - $b / 2 - 4), ($y - $h / 2 - 2), ($b + 8), ($h + 4)
        $weg = $false; foreach ($r in $belegt) { if ($r.IntersectsWith($platz)) { $weg = $true; break } }; if ($weg) { continue }
        if ($gesetzt[$e.Text]) { foreach ($p in $gesetzt[$e.Text]) { if ([Math]::Abs($p[0] - $x) + [Math]::Abs($p[1] - $y) -lt 320) { $weg = $true } }; if ($weg) { continue } } else { $gesetzt[$e.Text] = New-Object Collections.ArrayList }
        [void]$gesetzt[$e.Text].Add(@($x, $y)); $belegt.Add($platz); $anzahl++
        $f = $t.BuildGeometry((New-Object Windows.Point ($x - $t.Width / 2), ($y - $t.Height / 2)))
        if ($e.Winkel) { $f.Transform = New-Object Windows.Media.RotateTransform $e.Winkel, $x, $y }
        $(if ($e.Art -eq 'wasser') { $wasser } else { $land }).Children.Add($f)
    }
    foreach ($x in @($land, '#3B2A18', '#F3EAD0'), @($wasser, '#24474D', '#B9D0D0')) {
        if (-not $x[0].Children.Count) { continue }; $x[0].Freeze()
        foreach ($teil in 'rand', 'schrift') {
            $p = New-Object Windows.Shapes.Path; $p.Data = $x[0]; $p.IsHitTestVisible = $false
            if ($teil -eq 'rand') { $p.Stroke = New-Pinsel (ConvertTo-Farbe $x[2]); $p.StrokeThickness = 3; $p.StrokeLineJoin = 'Round' } else { $p.Fill = New-Pinsel (ConvertTo-Farbe $x[1]) }
            [void]$ziel.Children.Add($p)
        }
    }
}
# Liegt eine Kachel noch nicht vor, steht so lange ein vergrößertes Stück der gröberen da.
function Get-Ersatzkachel([int]$z, [int]$x, [int]$y) {
    foreach ($s in 1..4) {
        if ($z - $s -lt 0) { return }
        $k = "$($z - $s)-$($x -shr $s)-$($y -shr $s)"; $b = $script:kacheln[$k]
        if ($b) { $t = [Math]::Pow(2, - $s); $p = New-Object Windows.Media.ImageBrush $b.PSObject.BaseObject; $p.Viewbox = New-Object Windows.Rect (($x -band ((1 -shl $s) - 1)) * $t), (($y -band ((1 -shl $s) - 1)) * $t), $t, $t; return $p }
    }
}
function New-Kartenzeichen($e, [int]$anzahl, [bool]$gewaehlt) {
    $gr = if ($gewaehlt -or $e.verfolgt) { 48 } else { 38 }
    $k = New-Object Windows.Controls.Grid; $k.Width = $gr; $k.Height = $gr + 7; $k.Cursor = 'Hand'; $k.Tag = $e; if ($e.fertig) { $k.Opacity = 0.65 }
    $spitze = New-Object Windows.Shapes.Polygon; foreach ($p in @(-7, -9), @(7, -9), @(0, 0)) { $spitze.Points.Add((New-Object Windows.Point ($gr / 2 + $p[0]), ($gr + 7 + $p[1]))) }
    $spitze.SetResourceReference([Windows.Shapes.Shape]::FillProperty, $e.farbe); [void]$k.Children.Add($spitze)
    $r = New-Object Windows.Controls.Border; $r.Width = $gr; $r.Height = $gr; $r.VerticalAlignment = 'Top'; $r.BorderThickness = $(if ($gewaehlt) { 4 } else { 2.5 }); $r.CornerRadius = $(if ($e.art -eq 'glossar') { $gr / 2 } else { 7 })
    $r.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, $e.farbe); $r.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'HinterFest')
    $innen = $gr - 2 * $r.BorderThickness.Left; $r.Child = New-Bildfeld (Get-Symbolbild $e.bild) $innen $(if ($e.art -eq 'glossar') { $innen / 2 } else { 4 }); [void]$k.Children.Add($r)
    if ($anzahl -gt 1) {
        $z = New-Object Windows.Controls.Border; $z.MinWidth = 20; $z.Height = 20; $z.CornerRadius = 10; $z.Padding = '5,0'; $z.HorizontalAlignment = 'Right'; $z.VerticalAlignment = 'Top'; $z.Margin = '0,-7,-7,0'; $z.BorderThickness = 1.5
        $z.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'HinterFest'); $z.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, $e.farbe)
        $t = New-Text "$anzahl" 'Schrift' 12; $t.FontWeight = 'Bold'; $t.HorizontalAlignment = 'Center'; $z.Child = $t; [void]$k.Children.Add($z)
    }
    [Windows.Automation.AutomationProperties]::SetName($k, $e.titel)
    $k
}
# Zeichen, die sich überdecken würden, werden zu einem mit Anzahl.
function Get-Kartengruppen($eintraege, [double]$n) {
    $aus = New-Object Collections.ArrayList
    foreach ($e in ($eintraege | Where-Object { $null -ne $_.x } | Sort-Object { -not ($_.id -in $script:welt.wahl) }, { -not $_.verfolgt }, { $_.art -ne 'quest' }, { $_.titel })) {
        $da = $null; foreach ($g in $aus) { if ([Math]::Abs($g[0].x - $e.x) * $n -lt 30 -and [Math]::Abs($g[0].y - $e.y) * $n -lt 34) { $da = $g; break } }
        if ($da) { [void]$da.Add($e) } else { $neu = New-Object Collections.ArrayList; [void]$neu.Add($e); [void]$aus.Add($neu) }
    }
    , $aus
}
function Update-Weltkarte {
    if (-not $script:buch -or $script:seite -ne 'Karte' -or $script:weltZug) { return }
    $breite = $bu.WFlaeche.ActualWidth; $hoehe = $bu.WFlaeche.ActualHeight; if ($breite -lt 50) { return }
    $treffer = @(Get-Kartentreffer); $heim = Get-Heim
    if ($script:welt.x -lt 0) {
        if ($heim) { $p = Get-Weltpunkt $heim.lat $heim.lon 0; Set-Weltmitte ($p.X / 256) ($p.Y / 256) }
        elseif (@($treffer | Where-Object { $null -ne $_.x }).Count) { Show-Weltausschnitt $treffer }
    }
    Update-Weltfilter; Update-Weltliste $treffer
    $bu.WLeer.Visibility = if ($script:welt.x -lt 0) { 'Visible' } else { 'Collapsed' }
    $f = $bu.WBild; $f.Children.Clear(); $f.RenderTransform = $null
    if ($script:welt.x -lt 0) { return }
    $z = $script:welt.z; $kacheln = [int][Math]::Pow(2, $z); $n = 256.0 * $kacheln; $ax = $script:welt.x * $n - $breite / 2; $ay = $script:welt.y * $n - $hoehe / 2
    $lage = { param($lat, $lon) $w = Get-Weltpunkt $lat $lon $z; New-Object Windows.Point ($w.X - $ax), ($w.Y - $ay) }
    $namen = New-Object Collections.ArrayList
    foreach ($ty in [int][Math]::Floor($ay / 256)..[int][Math]::Floor(($ay + $hoehe) / 256)) {
        if ($ty -lt 0 -or $ty -ge $kacheln) { continue }
        foreach ($tx in [int][Math]::Floor($ax / 256)..[int][Math]::Floor(($ax + $breite) / 256)) {
            $kx = (($tx % $kacheln) + $kacheln) % $kacheln; $quelle = Get-Kachel $z $kx $ty
            $r = New-Object Windows.Shapes.Rectangle; $r.Width = 256.6; $r.Height = 256.6
            $r.Fill = if ($quelle) { New-Object Windows.Media.ImageBrush $quelle.PSObject.BaseObject } else { Get-Ersatzkachel $z $kx $ty }
            if (-not $r.Fill) { continue }
            [Windows.Media.RenderOptions]::SetBitmapScalingMode($r, 'HighQuality')
            [Windows.Controls.Canvas]::SetLeft($r, $tx * 256 - $ax); [Windows.Controls.Canvas]::SetTop($r, $ty * 256 - $ay); [void]$f.Children.Add($r)
            if ($script:kachelNamen["$z-$kx-$ty"]) { $namen.AddRange($script:kachelNamen["$z-$kx-$ty"]) }
        }
    }
    # Die Route bleibt, auch wenn das Zeichen am Ziel ausgeblendet ist.
    $aktiv = Get-KartenEintraege | Where-Object { $_.verfolgt -and $null -ne $_.x } | Select-Object -First 1
    foreach ($e in $treffer) { if ($null -ne $e.x) { Add-Kartenform $f $e.ort $e.farbe $lage } }
    if ($heim -and $aktiv) { $route = Get-Route $heim $aktiv.ort; if ($route) { Add-Kartenweg $f $route $n $ax $ay } }
    $belegt = New-Object 'System.Collections.Generic.List[Windows.Rect]'; $zeichen = New-Object Collections.ArrayList
    # Nur was in der Nähe des Ausschnitts liegt, sonst dauert es bei vielen Orten.
    $sichtbar = @($treffer | Where-Object { $null -ne $_.x -and [Math]::Abs($_.x * $n - $ax - $breite / 2) -lt $breite / 2 + 120 -and [Math]::Abs($_.y * $n - $ay - $hoehe / 2) -lt $hoehe / 2 + 120 })
    foreach ($g in (Get-Kartengruppen $sichtbar $n)) {
        $x = $g[0].x * $n - $ax; $y = $g[0].y * $n - $ay; if ($x -lt -30 -or $y -lt -10 -or $x -gt $breite + 30 -or $y -gt $hoehe + 60) { continue }
        $m = New-Kartenzeichen $g[0] $g.Count (@($g | Where-Object { $_.id -in $script:welt.wahl }).Count -gt 0)
        [Windows.Controls.Canvas]::SetLeft($m, $x - $m.Width / 2); [Windows.Controls.Canvas]::SetTop($m, $y - $m.Height)
        $m.Tag = $g.ToArray(); $m.Add_MouseLeftButtonDown({ $_.Handled = $true; Select-Kartenzeichen $this.Tag })
        $belegt.Add((New-Object Windows.Rect ($x - $m.Width / 2 - 2), ($y - $m.Height - 2), ($m.Width + 4), ($m.Height + 4))); [void]$zeichen.Add($m)
    }
    if ($heim) { $p = & $lage $heim.lat $heim.lon; $belegt.Add((New-Object Windows.Rect ($p.X - 14), ($p.Y - 14), 28, 28)) }
    Add-Kartennamen $f $namen $belegt $n $ax $ay $breite $hoehe
    if ($heim) {
        $pfeil = New-Object Windows.Shapes.Polygon; foreach ($q in @(0, -13), @(9, 10), @(0, 5), @(-9, 10)) { $pfeil.Points.Add((New-Object Windows.Point ($p.X + $q[0]), ($p.Y + $q[1]))) }
        $pfeil.StrokeThickness = 2; $pfeil.IsHitTestVisible = $false; $pfeil.SetResourceReference([Windows.Shapes.Shape]::FillProperty, 'Schrift'); $pfeil.SetResourceReference([Windows.Shapes.Shape]::StrokeProperty, 'HinterFest'); [void]$f.Children.Add($pfeil)
    }
    foreach ($m in $zeichen) { [void]$f.Children.Add($m) }
    Update-Weltinfo
}

# --- Liste, Auswahl und Bedienung ---
# Das Menü »Anzeigen«: Quests, Bonusquests und der Baum der Kategorien, jede Zeile mit Bild, Anzahl, »Nur« und Auge.
# Ausgeblendet wird immer die einzelne Kategorie. Schaltet man eine Oberkategorie, gilt das für alles darunter.
# Am Handy rechnet kartenMenue in app.js genauso.
$script:weltFilter = ''
function Get-Kartenmenue {
    $zahl = @{}; foreach ($e in Get-KartenEintraege) { if ($e.aktiv) { $zahl[$e.filter] = 1 + $zahl[$e.filter] } }
    $kl = @(Get-Kategorien); $baum = @(Get-Kategoriebaum @(Get-Glossar) $kl)
    $zeilen = @([pscustomobject]@{ name = '*Quests'; tiefe = 0; ober = '' }, [pscustomobject]@{ name = '*Bonusquests'; tiefe = 0; ober = '' }) + $baum
    foreach ($b in $zeilen) {
        $teil = @(if ($b.name[0] -eq '*') { $b.name } else { Get-Teilbaum $b.name $kl })
        $hat = @($teil | Where-Object { $zahl[$_] }); if (-not $hat.Count) { continue }
        $aus = @($hat | Where-Object { $_ -in $script:einst.karteAus }).Count
        [pscustomobject]@{ name = $b.name; tiefe = $b.tiefe; ober = $b.ober; teil = $teil; anzahl = ($hat | ForEach-Object { $zahl[$_] } | Measure-Object -Sum).Sum; stand = $(if (-not $aus) { 'an' } elseif ($aus -eq $hat.Count) { 'aus' } else { 'teil' }); kinder = @($hat | Where-Object { $_ -ne $b.name }).Count -gt 0
            text = $(if ($b.name -eq '*Quests') { (L 'Quests') } elseif ($b.name -eq '*Bonusquests') { (L 'Bonusquests') } else { Get-Anzeige $b.name }); bild = $(if ($b.name -eq '*Quests') { 'aufgabe' } elseif ($b.name -eq '*Bonusquests') { 'bonus' } else { Get-KategorieBild $b.name $kl }) }
    }
}
function Set-KarteAus($namen) {
    $script:einst.karteAus = [string[]]@($namen | Where-Object { $_ } | Select-Object -Unique)
    $script:welt.wahl = @(); Save-Einstellungen; Update-Weltkarte; Update-Karte
}
function Get-Kartengruppennamen { @('*Quests', '*Bonusquests') + @(Get-KategorieNamen @(Get-Glossar) @(Get-Kategorien)) }
# Zeigt nur diese Gruppen. Stehen sie schon allein da, kommt alles zurück.
function Set-KarteNur($teil) {
    $rest = @(Get-Kartenmenue | Where-Object { $_.stand -ne 'aus' } | ForEach-Object { $n = $_.name; if ($n -notin $teil -and $n -notin $script:einst.karteAus -and @(Get-KartenEintraege | Where-Object { $_.aktiv -and $_.filter -eq $n }).Count) { $n } })
    $schon = -not $rest.Count -and -not @($teil | Where-Object { $_ -in $script:einst.karteAus }).Count -and @($script:einst.karteAus).Count
    Set-KarteAus $(if (-not $schon) { Get-Kartengruppennamen | Where-Object { $_ -notin $teil } })
}
function Switch-Kartenast([string]$name) {
    $da = @($script:einst.karteAuf | Where-Object { $_ }); $script:einst.karteAuf = [string[]]@(if ($name -in $da) { $da | Where-Object { $_ -ne $name } } else { $da + $name })
    Save-Einstellungen; Update-Weltfilter
}
function New-Kartenknopf([string]$zeichen, [string]$farbe, [string]$name, $daten, [scriptblock]$klick) {
    $t = New-Text $zeichen $farbe 13; if ($zeichen.Length -eq 1) { $t.FontFamily = 'Segoe MDL2 Assets' } else { $t.FontSize = 12.5 }
    $k = New-FlachKnopf '' $daten $klick; $k.Content = $t; $k.Padding = '6,5'; $k.Margin = '0'; $k.Background = [Windows.Media.Brushes]::Transparent; $k.BorderThickness = 0; $k.VerticalAlignment = 'Center'
    [Windows.Automation.AutomationProperties]::SetName($k, $name); $k
}
function Update-Weltfilter {
    $menue = @(Get-Kartenmenue); $weg = @(Get-KartenEintraege | Where-Object { $_.id -in $script:einst.karteWeg }).Count; $offen = '*zu' -notin $script:einst.karteAuf
    $stand = "$(@($menue | ForEach-Object { "$($_.name)=$($_.anzahl)=$($_.stand)=$($_.tiefe)=$($_.bild)" }) -join '|')|$($script:einst.karteAuf -join ',')|$weg"
    if ($stand -ceq $script:weltFilter -and ($bu.WFilter.Children.Count -or -not $menue.Count)) { return }; $script:weltFilter = $stand; $bu.WFilter.Children.Clear()
    if (-not $menue.Count) { return }
    $aus = @($menue | Where-Object { $_.stand -ne 'an' }).Count
    $kopf = New-Object Windows.Controls.DockPanel; $kopf.Margin = '0,0,0,2'
    $k = if ($aus) { New-Kartenknopf (L 'Alles zeigen') 'Akzent' (L 'Alle Gruppen zeigen') $null { Set-KarteAus @() } } else { New-Kartenknopf (L 'Alles ausblenden') 'Leise' (L 'Alle Gruppen ausblenden') $null { Set-KarteAus (Get-Kartengruppennamen) } }
    [Windows.Controls.DockPanel]::SetDock($k, 'Right'); [void]$kopf.Children.Add($k)
    $k = New-Kartenknopf ([string][char]$(if ($offen) { 0xE70D } else { 0xE76C })) 'Akzent' (L 'Anzeigen auf der Karte') $null { Switch-Kartenast '*zu' }; $k.Content.FontSize = 10; $k.HorizontalContentAlignment = 'Left'
    $z = New-Object Windows.Controls.StackPanel; $z.Orientation = 'Horizontal'; $pf = $k.Content; $k.Content = $null; $pf.VerticalAlignment = 'Center'; $pf.Margin = '0,0,7,0'; [void]$z.Children.Add($pf); $t = New-Text (L 'Anzeigen') 'Akzent' 15; $t.FontWeight = 'SemiBold'; [void]$z.Children.Add($t); $k.Content = $z
    [void]$kopf.Children.Add($k); [void]$bu.WFilter.Children.Add($kopf)
    if (-not $offen) { return }
    $zeigt = @{}   # Zeilen, deren Oberkategorie aufgeklappt ist
    foreach ($m in $menue) {
        if ($m.ober -and -not ($zeigt[$m.ober] -and $m.ober -in $script:einst.karteAuf)) { continue }; $zeigt[$m.name] = $true
        $d = New-Object Windows.Controls.DockPanel; $d.Margin = "$(16 * [Math]::Min(4, $m.tiefe)),0,0,1"; $d.Tag = $m
        $sicht = switch ($m.stand) { 'an' { (L '{0}, sichtbar' $m.text) } 'aus' { (L '{0}, ausgeblendet' $m.text) } default { (L '{0}, teilweise sichtbar' $m.text) } }
        $k = New-Kartenknopf ([string][char]$(if ($m.stand -eq 'aus') { 0xED1A } else { 0xE7B3 })) $(if ($m.stand -eq 'an') { 'Akzent' } else { 'Leise' }) $sicht $m { $m = $this.Tag; Set-KarteAus $(if ($m.stand -eq 'an') { @($script:einst.karteAus) + $m.teil } else { $script:einst.karteAus | Where-Object { $_ -notin $m.teil } }) }
        [Windows.Controls.DockPanel]::SetDock($k, 'Right'); [void]$d.Children.Add($k)
        $k = New-Kartenknopf (L 'Nur') 'Leise' (L 'Nur {0} zeigen' $m.text) $m { Set-KarteNur $this.Tag.teil }; [Windows.Controls.DockPanel]::SetDock($k, 'Right'); [void]$d.Children.Add($k)
        $auf = $m.name -in $script:einst.karteAuf
        if ($m.kinder) { $k = New-Kartenknopf ([string][char]$(if ($auf) { 0xE70D } else { 0xE76C })) 'Akzent' $(if ($auf) { (L '{0} zuklappen' $m.text) } else { (L '{0} aufklappen' $m.text) }) $m.name { Switch-Kartenast $this.Tag }; $k.Content.FontSize = 10; $k.Width = 24; [void]$d.Children.Add($k) }
        else { $l = New-Object Windows.Controls.Border; $l.Width = 24; [void]$d.Children.Add($l) }
        $b = New-Bildfeld (Get-Symbolbild $m.bild) 24 $(if ($m.name[0] -eq '*') { 4 } else { 12 }); $b.Margin = '0,3,8,3'; if ($m.stand -eq 'aus') { $b.Opacity = 0.4 }; [void]$d.Children.Add($b)
        $z = New-Text "$($m.anzahl)" 'Leise' 12.5; $z.VerticalAlignment = 'Center'; $z.Margin = '6,0,2,0'; [Windows.Controls.DockPanel]::SetDock($z, 'Right'); [void]$d.Children.Add($z)
        $t = New-Text $m.text $(if ($m.stand -eq 'aus') { 'Leise' } else { 'Schrift' }) 13.5; $t.TextWrapping = 'NoWrap'; $t.TextTrimming = 'CharacterEllipsis'; $t.VerticalAlignment = 'Center'; [void]$d.Children.Add($t)
        [void]$bu.WFilter.Children.Add($d)
    }
    if ($weg) { $k = New-FlachKnopf (L 'Einzeln Ausgeblendete zeigen: {0}' $weg) $null { $script:einst.karteWeg = @(); Save-Einstellungen; Update-Weltkarte; Update-Karte }; $k.Padding = '8,4'; $k.Margin = '0,4,0,4'; $k.HorizontalAlignment = 'Left'; $k.FontSize = 13; [void]$bu.WFilter.Children.Add($k) }
}
# Beim Schieben und Zoomen bleibt die Liste, wie sie ist. Das Neubauen kostet bei vielen Orten am meisten.
$script:weltListe = ''
function Update-Weltliste($treffer) {
    $stand = "$($script:weltStand)|$($script:welt.suche)|$($script:welt.wahl -join ',')|$(@($treffer | ForEach-Object { $_.id }) -join ',')"
    if ($stand -ceq $script:weltListe -and $bu.WListe.Children.Count) { return }; $script:weltListe = $stand
    $bu.WListe.Children.Clear()
    $da = @($treffer | Sort-Object { -not $_.verfolgt }, { $_.fertig }, { $_.art -ne 'quest' }, { $_.titel })
    foreach ($e in ($da | Select-Object -First 80)) {
        $d = New-Object Windows.Controls.DockPanel
        $b = New-Bildfeld (Get-Symbolbild $e.bild) 34 $(if ($e.art -eq 'glossar') { 17 } else { 4 }); $b.Margin = '0,0,10,0'; $b.VerticalAlignment = 'Center'; [void]$d.Children.Add($b)
        $s = New-Object Windows.Controls.StackPanel; $s.VerticalAlignment = 'Center'
        $t = New-Text $e.titel $(if ($e.fertig) { 'Leise' } elseif ($e.farbe -eq 'Bonus') { 'Bonus' } else { 'Schrift' }); $t.TextWrapping = 'NoWrap'; $t.TextTrimming = 'CharacterEllipsis'; [void]$s.Children.Add($t)
        $unter = if ($e.ort.fehlt) { (L 'Ort nicht gefunden') } elseif ($e.ort) { $e.unter } elseif ($e.kontakt) { (L 'Zum Suchen anklicken') } else { (L 'Wird gesucht …') }
        $u = New-Text $unter $(if ($e.ort.fehlt) { 'Fehler' } else { 'Leise' }) 12.5; $u.TextWrapping = 'NoWrap'; $u.TextTrimming = 'CharacterEllipsis'; [void]$s.Children.Add($u); [void]$d.Children.Add($s)
        $k = New-FlachKnopf '' $e { Show-Karteneintrag $this.Tag }; $k.Content = $d; $k.HorizontalContentAlignment = 'Stretch'; $k.Margin = '0,0,4,4'; $k.Padding = '6,4'; $k.Background = [Windows.Media.Brushes]::Transparent
        if ($e.id -in $script:welt.wahl) { Set-Rahmen $k $true } else { $k.BorderBrush = [Windows.Media.Brushes]::Transparent }
        [Windows.Automation.AutomationProperties]::SetName($k, "$($e.titel), $unter"); [void]$bu.WListe.Children.Add($k)
    }
    if ($da.Count -gt 80) { [void]$bu.WListe.Children.Add((New-Text (L '{0} weitere findest du über die Suche.' ($da.Count - 80)) 'Leise' 12.5)) }
    if (-not $da.Count) { [void]$bu.WListe.Children.Add((New-Text $(if ($script:welt.suche.Trim()) { (L 'Nichts gefunden zu »{0}«.' $script:welt.suche.Trim()) } elseif (@(Get-KartenEintraege | Where-Object { $_.aktiv }).Count) { (L 'Alles ausgeblendet. Mit den Schaltern oben holst du es zurück.') } else { (L 'Noch nichts mit Ort. Trag bei einer Quest einen Ort ein oder im Glossar eine Adresse, dann erscheint sie hier.') }) 'Leise')) }
}
function Show-Karteneintrag($e) {
    if (-not $e.ort -and $e.kontakt) { [void](Get-Ort $e.adresse (Get-Heim) -genau) }
    if ($null -eq $e.x) { $script:welt.wahl = @($e.id); Update-Weltkarte; return }
    $script:welt.wahl = @($e.id); if ($script:welt.z -lt 13) { $script:welt.z = 15 }
    if ($e.ort.flaeche -or $e.ort.radius) { $script:welt.z = 12 }
    Set-Weltmitte $e.x $e.y; Update-Weltkarte
}
# Mehrere an einer Stelle: näher heran, bis sie sich trennen. Am selben Haus stehen sie zusammen im Feld unten.
function Select-Kartenzeichen($gruppe) {
    $n = 256 * [Math]::Pow(2, 18); $weite = 0
    foreach ($e in $gruppe) { $weite = [Math]::Max($weite, [Math]::Max([Math]::Abs($e.x - $gruppe[0].x), [Math]::Abs($e.y - $gruppe[0].y)) * $n) }
    if ($gruppe.Count -gt 1 -and $weite -gt 36 -and $script:welt.z -lt 18) { $script:welt.wahl = @(); $z = $script:welt.z; Show-Weltausschnitt $gruppe; $script:welt.z = [Math]::Min(18, [Math]::Max($script:welt.z, $z + 1)) }
    else { $script:welt.wahl = @($gruppe | ForEach-Object { $_.id }) }
    Update-Weltkarte
}
function Update-Weltinfo {
    $da = @(Get-KartenEintraege | Where-Object { $_.id -in $script:welt.wahl }); $bu.WInfo.Visibility = if ($da.Count) { 'Visible' } else { 'Collapsed' }
    $bu.WInfoListe.Children.Clear(); $heim = Get-Heim
    foreach ($e in $da) {
        $d = New-Object Windows.Controls.DockPanel; $d.Margin = '0,4,0,4'
        $w = New-Object Windows.Controls.StackPanel; $w.Orientation = 'Horizontal'; $w.VerticalAlignment = 'Center'; [Windows.Controls.DockPanel]::SetDock($w, 'Right')
        $k = New-FlachKnopf (L 'Öffnen') $e { if ($this.Tag.art -eq 'quest') { Show-Quest $this.Tag.id } else { Show-Glossar $this.Tag.id } }; $k.Margin = '8,0,0,0'; [void]$w.Children.Add($k)
        if ($null -ne $e.x -and -not $e.fertig) { $k = New-FlachKnopf $(if ($e.verfolgt) { (L 'Route beenden') } else { (L 'Route hierhin') }) $e { Switch-Route $this.Tag }; $k.Margin = '8,0,0,0'; [void]$w.Children.Add($k) }
        $k = New-FlachKnopf $(if ($e.id -in $script:einst.karteWeg) { (L 'Einblenden') } else { (L 'Ausblenden') }) $e.id { Switch-KarteAus 'karteWeg' $this.Tag }; $k.Margin = '8,0,0,0'; [void]$w.Children.Add($k)
        $k = New-FlachKnopf (L 'Bild ändern …') $e.id { Show-Bildfenster $this.Tag }; $k.Margin = '8,0,0,0'; [void]$w.Children.Add($k); [void]$d.Children.Add($w)
        $b = New-Bildfeld (Get-Symbolbild $e.bild) 46 $(if ($e.art -eq 'glossar') { 23 } else { 5 }); $b.Margin = '0,0,12,0'; [void]$d.Children.Add($b)
        $s = New-Object Windows.Controls.StackPanel; $s.VerticalAlignment = 'Center'; $t = New-Text $e.titel 'Schrift' 15.5; $t.FontWeight = 'SemiBold'; [void]$s.Children.Add($t)
        $route = if ($e.verfolgt -and $heim -and $null -ne $e.x) { Get-RouteGemerkt (Get-RouteSchluessel $heim $e.ort) }
        $weit = if ($route) { ' · ' + (Get-RouteText $route) } elseif ($heim -and $null -ne $e.x) { $m = Get-Entfernung $heim.lat $heim.lon $e.ort.lat $e.ort.lon; if ($m -ge 40) { ' · ' + (L '{0} Luftlinie' (Format-Strecke $m)) } }
        [void]$s.Children.Add((New-Text "$($e.unter)$weit" 'Leise' 12.5))
        if ($e.rezension) { $kurz = if ($e.rezension.Length -gt 280) { $e.rezension.Substring(0, 280).TrimEnd() + ' …' } else { $e.rezension }; $r = New-Text $kurz 'Schrift' 13; $r.Margin = '0,3,0,0'; [void]$s.Children.Add($r) }
        [void]$d.Children.Add($s); [void]$bu.WInfoListe.Children.Add($d)
    }
}
# Wie in einem Spiel: Ziel wählen, dann führt die Route auf der Minimap und auf der großen Karte dorthin.
function Switch-Route($e) {
    $heim = Get-Heim
    if (-not $e.verfolgt -and -not $heim) { Show-Meldung (L 'Leg zuerst deinen Startort fest, dort beginnt die Route.'); Set-Seite 'Optionen'; [void]$bu.Startort.Focus(); return }
    Set-Verfolgt $(if ($e.verfolgt) { '' } else { $e.id }); $script:welt.wahl = @($e.id)
    if (-not $e.verfolgt) { $p = Get-Weltpunkt $heim.lat $heim.lon 0; Show-Weltausschnitt @(@{ x = $p.X / 256; y = $p.Y / 256 }, $e) }
    Update-Leiste; Update-Weltkarte
}
function Switch-Weltstufe([int]$um, $punkt) {
    $z = [Math]::Max(3, [Math]::Min(18, $script:welt.z + $um)); if ($z -eq $script:welt.z -or $script:welt.x -lt 0) { return }
    if ($punkt) {
        # Die Stelle unter der Maus bleibt, wo sie ist.
        $dx = $punkt.X - $bu.WFlaeche.ActualWidth / 2; $dy = $punkt.Y - $bu.WFlaeche.ActualHeight / 2; $alt = 256 * [Math]::Pow(2, $script:welt.z); $neu = 256 * [Math]::Pow(2, $z)
        Set-Weltmitte ($script:welt.x + $dx / $alt - $dx / $neu) ($script:welt.y + $dy / $alt - $dy / $neu)
    }
    $script:welt.z = $z; Update-Weltkarte
}
function Move-Welt([double]$dx, [double]$dy) { $n = 256 * [Math]::Pow(2, $script:welt.z); Set-Weltmitte ($script:welt.x - $dx / $n) ($script:welt.y - $dy / $n) }
# Öffnet die große Karte, auf Wunsch mit einem Eintrag in der Mitte.
function Show-Weltkarte([string]$id) {
    $script:welt.suche = ''
    if ($id) { $script:welt.wahl = @($id); $e = Get-KartenEintraege | Where-Object { $_.id -eq $id } | Select-Object -First 1; if ($null -ne $e.x) { Set-Weltmitte $e.x $e.y; if ($script:welt.z -lt 12) { $script:welt.z = 14 } } }
    Show-Buch 'Karte'
}
function Register-KartenKlicks {
    $bu.RKarte.Add_Click({ Set-Seite 'Karte' })
    $bu.WFlaeche.Add_SizeChanged({ Update-Weltkarte })
    $bu.WSuche.Add_TextChanged({ if (-not $script:laedt) { $script:welt.suche = $bu.WSuche.Text; $script:welt.wahl = @(); Update-Weltkarte; $bu.WListe.Parent.ScrollToTop() } })
    $bu.WSuche.Add_KeyDown({
        if ($_.Key -eq 'Escape') { $bu.WSuche.Text = ''; $_.Handled = $true }
        elseif ($_.Key -eq 'Return') { $k = $bu.WListe.Children | Where-Object { $_.Tag } | Select-Object -First 1; if ($k) { Show-Karteneintrag $k.Tag } }
    })
    $bu.WPlus.Add_Click({ Switch-Weltstufe 1 }); $bu.WMinus.Add_Click({ Switch-Weltstufe -1 })
    $bu.WHeim.Add_Click({ $h = Get-Heim; if ($h) { $p = Get-Weltpunkt $h.lat $h.lon 0; Set-Weltmitte ($p.X / 256) ($p.Y / 256); if ($script:welt.z -lt 13) { $script:welt.z = 14 }; Update-Weltkarte } else { Set-Seite 'Optionen'; [void]$bu.Startort.Focus() } })
    $bu.WAlles.Add_Click({ $script:welt.wahl = @(); Show-Weltausschnitt @(Get-Kartentreffer); Update-Weltkarte })
    $bu.WQuelle.Add_Click({ Start-Process 'https://www.openstreetmap.org/copyright' }); $bu.WQuelle2.Add_Click({ Start-Process 'https://www.openmaptiles.org/' })
    $bu.WHandy.Add_Click({ if ($script:paket) { Stop-Kartenpaket } else { Start-Kartenpaket } })
    $bu.WFlaeche.Add_MouseWheel({ $_.Handled = $true; Switch-Weltstufe $(if ($_.Delta -gt 0) { 1 } else { -1 }) ($_.GetPosition($bu.WFlaeche)) })
    $bu.WFlaeche.Add_MouseLeftButtonDown({
        if ($script:welt.x -lt 0) { return }
        if ($_.ClickCount -eq 2) { Switch-Weltstufe 1 ($_.GetPosition($bu.WFlaeche)); return }
        $p = $_.GetPosition($bu.WFlaeche); $script:weltZug = @{ start = $p; punkt = $p; weit = $false }; [void]$bu.WFlaeche.CaptureMouse()
    })
    $bu.WFlaeche.Add_MouseMove({
        $g = $script:weltZug; if (-not $g) { return }
        $p = $_.GetPosition($bu.WFlaeche); $dx = $p.X - $g.punkt.X; $dy = $p.Y - $g.punkt.Y
        if ([Math]::Abs($p.X - $g.start.X) + [Math]::Abs($p.Y - $g.start.Y) -gt 4) { $g.weit = $true }
        if (-not $g.weit) { return }
        # Beim Ziehen wird nur verschoben, nachgezeichnet erst nach einem Stück Weg.
        if ([Math]::Abs($dx) + [Math]::Abs($dy) -gt 140) { Move-Welt $dx $dy; $g.punkt = $p; $script:weltZug = $null; Update-Weltkarte; $script:weltZug = $g }
        else { $bu.WBild.RenderTransform = New-Object Windows.Media.TranslateTransform $dx, $dy }
    })
    $script:weltLos = {
        $g = $script:weltZug; if (-not $g) { return }
        $script:weltZug = $null; $t = $bu.WBild.RenderTransform
        if ($g.weit) { if ($t -is [Windows.Media.TranslateTransform]) { Move-Welt $t.X $t.Y } } else { $script:welt.wahl = @() }
        $bu.WFlaeche.ReleaseMouseCapture(); Update-Weltkarte
    }
    $bu.WFlaeche.Add_MouseLeftButtonUp($script:weltLos); $bu.WFlaeche.Add_LostMouseCapture($script:weltLos)
}

# --- Karte fürs Handy ---
# Das Handy ist nie online, die Karte rund um alles Eingetragene kommt deshalb beim Abgleich mit. Geladen wird nur auf Knopfdruck
# und in Grenzen, so verlangt es OpenFreeMap: höchstens 3.000 Kacheln und 50 MB auf einmal, vier Anfragen zugleich.
$script:PaketKacheln = 2500; $script:PaketMenge = 45MB
# Wohin das Handy Wege mitbekommt: alles, was auf seiner Karte steht, höchstens 150. Adressen aus Handy-Kontakten nur, wenn sie das Ziel sind.
$script:PaketWege = 150
function Get-Wegziele {
    $heim = Get-Heim; if (-not $heim) { return }; $da = @{}
    foreach ($e in (Get-KartenEintraege | Where-Object { $null -ne $_.x -and -not $_.fertig -and ($_.verfolgt -or -not $_.kontakt) } | Sort-Object { -not $_.verfolgt }, { $_.art -ne 'quest' }, { Get-Entfernung $heim.lat $heim.lon $_.ort.lat $_.ort.lon })) {
        if ($da.Count -ge $script:PaketWege) { break }
        $k = Get-RouteSchluessel $heim $e.ort; if ($k -and -not $da[$k]) { $da[$k] = 1; @{ schluessel = $k; ort = $e.ort } }
    }
}
function Get-Paketkacheln($punkte, $routen) {
    $da = New-Object 'System.Collections.Generic.HashSet[string]'; $liste = New-Object 'System.Collections.Generic.List[object]'
    $dazu = { param($z, $x, $y) $m = [int][Math]::Pow(2, $z); if ($y -lt 0 -or $y -ge $m) { return }; $x = (($x % $m) + $m) % $m; if ($da.Add("$z-$x-$y") -and $liste.Count -lt $script:PaketKacheln) { $liste.Add(@($z, $x, $y)) } }
    $erster = $true
    foreach ($p in $punkte) {
        foreach ($z in 0, 2, 4, 6, 8, 10, 12, 14) {
            $m = [Math]::Pow(2, $z); $x = [int][Math]::Floor($p[0] * $m); $y = [int][Math]::Floor($p[1] * $m); $um = if ($z -lt 4) { 0 } elseif ($z -lt 8) { [int]$erster } elseif ($z -eq 14 -and $erster) { 2 } else { 1 }
            foreach ($i in (- $um)..$um) { foreach ($j in (- $um)..$um) { & $dazu $z ($x + $i) ($y + $j) } }
        }
        $erster = $false
    }
    foreach ($route in $routen) { foreach ($w in $route.welt) { $k = "12-$([int][Math]::Floor($w[0] * 4096))-$([int][Math]::Floor($w[1] * 4096))"; if (-not $da.Contains($k)) { $t = $k.Split('-'); & $dazu 12 ([int]$t[1]) ([int]$t[2]) } } }
    , $liste
}
function Get-Paketpunkte {
    $heim = Get-Heim; $punkte = New-Object Collections.ArrayList
    if ($heim) { $p = Get-Weltpunkt $heim.lat $heim.lon 0; [void]$punkte.Add(@(($p.X / 256), ($p.Y / 256))) }
    foreach ($e in (Get-KartenEintraege | Where-Object { $null -ne $_.x -and -not $_.fertig } | Sort-Object { -not $_.verfolgt }, { $_.art -ne 'quest' })) { [void]$punkte.Add(@($e.x, $e.y)) }
    , $punkte
}
function Get-Paketstand {
    if ($null -eq $script:paketStand) { $script:paketStand = @{ stand = ''; kacheln = @(); ohne = @() }; try { if (Test-Path -LiteralPath $script:PaketDatei) { $j = ConvertFrom-Json ([IO.File]::ReadAllText("$($script:KartenOrdner)\handy.json", $script:Utf8)); $script:paketStand = @{ stand = [string]$j.stand; kacheln = @($j.kacheln); ohne = @($j.ohne) } } } catch { } }
    $script:paketStand
}
# Wie viele Einträge liegen außerhalb der Karte, die das Handy schon hat?
function Get-Paketluecken {
    $da = New-Object 'System.Collections.Generic.HashSet[string]' (, [string[]]@((Get-Paketstand).kacheln))
    @(Get-Paketpunkte | ForEach-Object { $_ } | ForEach-Object { "14-$([int][Math]::Floor($_[0] * 16384))-$([int][Math]::Floor($_[1] * 16384))" } | Where-Object { -not $da.Contains($_) }).Count
}
function Get-Wegluecken { $ohne = @((Get-Paketstand).ohne); @(Get-Wegziele | Where-Object { -not (Get-Wegspeicher)[$_.schluessel] -and $_.schluessel -notin $ohne }).Count }
function Update-Handykarte {
    if (-not $script:buch) { return }
    $bu.WHandyFeld.Visibility = if ($script:einst.handy -and (Test-Path -LiteralPath $script:HandyApk)) { 'Visible' } else { 'Collapsed' }
    if ($script:paket) { $bu.WHandy.Content = (L 'Abbrechen'); $bu.WHandyInfo.Text = (L 'Karte wird geladen: {0} von {1}' $script:paket.fertig $script:paket.anzahl); return }
    $stand = Get-Paketstand; $fehlen = Get-Paketluecken
    $bu.WHandy.Content = if ($stand.stand) { (L 'Karte fürs Handy auffrischen') } else { (L 'Karte fürs Handy laden') }
    $bu.WHandyInfo.Text = if ($script:paketFehler) { $script:paketFehler } elseif (-not $stand.stand) { (L 'Das Handy ist nie online. Lade hier die Karte rund um deine Orte, beim nächsten Abgleich kommt sie mit.') }
    elseif ($fehlen) { (L 'Orte ohne Karte auf dem Handy: {0}' $fehlen) } elseif ($wege = Get-Wegluecken) { (L 'Orte ohne Route auf dem Handy: {0}' $wege) } else { (L 'Alle deine Orte sind dabei. Die Karte kommt beim Abgleich aufs Handy.') }
}
function Start-Kartenpaket {
    $script:paketFehler = ''; $punkte = Get-Paketpunkte
    if (-not $punkte.Count) { $script:paketFehler = (L 'Dafür braucht es einen Startort oder Einträge mit Ort.'); Update-Handykarte; return }
    # Erst die Wege, dann die Karte, denn sie soll auch entlang der Wege reichen.
    $wege = New-Object System.Collections.Queue; foreach ($w in @(Get-Wegziele)) { if (-not (Get-Wegspeicher)[$w.schluessel]) { $wege.Enqueue($w) } }
    $liste = Get-Paketkacheln $punkte @(); $offen = New-Object System.Collections.Queue
    $script:paket = @{ anzahl = $liste.Count + $wege.Count; fertig = 0; wege = $wege; weg = $null; wegZeit = [datetime]::MinValue; ohne = @(); offen = $offen; punkte = $punkte; liste = $liste; laeuft = @{}; menge = 0; fehler = 0; seit = Get-Date }
    Update-Handykarte; $paketuhr.Start()
}
function Stop-Kartenpaket { $paketuhr.Stop(); $script:paket = $null; Update-Handykarte }
$paketuhr = New-Object Windows.Threading.DispatcherTimer
$paketuhr.Interval = [timespan]::FromMilliseconds(150)
$paketuhr.Add_Tick({
    $p = $script:paket; if (-not $p) { $paketuhr.Stop(); return }
    try {
        if ($p.wege) {
            if ($p.weg) {
                $k = $p.weg.schluessel; if ($script:abrufe.ContainsKey("route:$k")) { return }
                if (-not (Get-Wegspeicher)[$k]) { $p.ohne += $k }; $p.weg = $null; $p.fertig++
                if ($p.ohne.Count -gt 5 -and $p.ohne.Count -eq $p.fertig) { $p.ohne = @(); $p.wege.Clear() }   # Dienst nicht erreichbar, dann ohne Wege
            }
            if ($p.wege.Count) {
                # Der Routendienst erlaubt höchstens eine Anfrage pro Sekunde.
                if (((Get-Date) - $p.wegZeit).TotalSeconds -lt 1.3) { return }
                $p.weg = $p.wege.Dequeue(); $p.wegZeit = Get-Date; [void](Get-Route (Get-Heim) $p.weg.ort -still)
                if ($script:buch) { $bu.WHandyInfo.Text = (L 'Karte wird geladen: {0} von {1}' $p.fertig $p.anzahl) }; return
            }
            $p.wege = $null; $p.liste = Get-Paketkacheln $p.punkte @(Get-Wegziele | ForEach-Object { Get-RouteGemerkt $_.schluessel }); foreach ($k in $p.liste) { $p.offen.Enqueue($k) }; $p.anzahl = $p.fertig + $p.liste.Count; $p.seit = Get-Date
        }
        foreach ($k in @($p.laeuft.Keys)) {
            $datei = Get-RohkachelDatei $k
            if (Test-Path -LiteralPath $datei) { $p.menge += (Get-Item -LiteralPath $datei).Length; $p.fertig++; $p.laeuft.Remove($k) }
            elseif (-not $script:abrufe.ContainsKey("roh:$k") -and $script:sperre["roh:$k"]) { $p.fehler++; $p.fertig++; $p.laeuft.Remove($k) }
            elseif (-not $script:abrufe.ContainsKey("roh:$k")) { $t = $k.Split('-'); [void](Get-Rohkachel ([int]$t[0]) ([int]$t[1]) ([int]$t[2])) }
        }
        while ($p.offen.Count -and $p.laeuft.Count -lt 4 -and $p.menge -lt $script:PaketMenge) {
            $k = $p.offen.Dequeue(); $name = $k -join '-'
            if (Get-Rohkachel $k[0] $k[1] $k[2]) { $p.menge += (Get-Item -LiteralPath (Get-RohkachelDatei $name)).Length; $p.fertig++ } else { $p.laeuft[$name] = 1 }
        }
        if ($p.fehler -gt 8 -or ((Get-Date) - $p.seit).TotalMinutes -gt 15) { throw (L 'Die Karte ließ sich nicht ganz laden. Versuch es später nochmal.') }
        if (-not $p.laeuft.Count -and (-not $p.offen.Count -or $p.menge -ge $script:PaketMenge)) { Save-Kartenpaket $p; Stop-Kartenpaket; return }
        if ($script:buch) { $bu.WHandyInfo.Text = (L 'Karte wird geladen: {0} von {1}' $p.fertig $p.anzahl) }
    } catch { $script:paketFehler = $_.Exception.Message; Stop-Kartenpaket }
})
function Save-Kartenpaket($p) {
    $namen = @(foreach ($k in $p.liste) { $n = $k -join '-'; if (Test-Path -LiteralPath (Get-RohkachelDatei $n)) { $n } })
    $stand = [guid]::NewGuid().ToString('N')
    [Questleiste.Maler]::Packe($script:KartenOrdner + '\roh', [string[]]$namen, $stand, $script:PaketDatei)
    [IO.File]::WriteAllText("$($script:KartenOrdner)\handy.json", (ConvertTo-Json @{ stand = $stand; kacheln = $namen; ohne = @($p.ohne) } -Compress), $script:Utf8)
    $script:paketStand = @{ stand = $stand; kacheln = $namen; ohne = @($p.ohne) }
}
# Was die App zum Zeichnen braucht: Orte aller Einträge mit dem Weg dorthin, Startort und Route zum gewählten Ziel
# Startort und Ziel dürfen auch am Handy gewählt werden. Nach dem Abgleich gelten sie hier ebenso.
function Merge-Startwahl($wahl) {
    if (-not $wahl -or -not ([string]$wahl.text).Trim()) { return }
    $lat = $wahl.lat -as [double]; $lon = $wahl.lon -as [double]; if ($null -eq $wahl.lat -or $null -eq $wahl.lon -or $null -eq $lat -or $null -eq $lon -or [Math]::Abs($lat) -gt 90 -or [Math]::Abs($lon) -gt 180) { return }
    Set-Startort ([string]$wahl.text); if (-not $script:orte) { Read-Orte }
    $k = Get-OrtSchluessel $script:einst.startort $null; $script:orte[$k] = [pscustomobject]@{ schluessel = $k; name = [string]$wahl.name; lat = $lat; lon = $lon; flaeche = ''; radius = 0; land = [string]$wahl.land }; Save-Orte
    $script:weltStand = ''; $script:buchStand = ''
}
function Merge-Ziel($ziel) {
    if (-not $ziel -or [string]$ziel.pc -cne [string]$script:einst.verfolgt -or [string]$ziel.id -ceq [string]$script:einst.verfolgt) { return }   # am PC inzwischen selbst geändert, dann gilt das
    if ($ziel.id -and -not (@(Get-Quests) + @(Get-Glossar) | Where-Object { $_.id -eq $ziel.id })) { return }
    Set-Verfolgt ([string]$ziel.id); $script:weltStand = ''
}
# Was das Handy unterwegs selbst gefunden hat (Suchtext -> Ort), gilt danach auch hier. Bleibt etwas übrig, weil der Startort noch gesucht wird, behält es das Handy.
function Merge-Ortwahl($wahl) {
    $offen = @{}; $liste = @(if ($wahl) { $wahl.PSObject.Properties }); if (-not $liste.Count) { return $offen }
    $heim = Get-Heim; if (-not $script:orte) { Read-Orte }
    foreach ($p in $liste) {
        $o = $p.Value; $lat = $o.lat -as [double]; $lon = $o.lon -as [double]
        if ($null -eq $o.lat -or $null -eq $o.lon -or $null -eq $lat -or $null -eq $lon -or [Math]::Abs($lat) -gt 90 -or [Math]::Abs($lon) -gt 180) { continue }
        if ($script:einst.startort -and -not $heim -and -not (Get-Ort $script:einst.startort $null)) { $offen[$p.Name] = $o; continue }
        $flaeche = [string]$o.flaeche; if ($flaeche -cnotmatch '^(-?[\d.]+,-?[\d.]+( |$))*$') { $flaeche = '' }
        $k = Get-OrtSchluessel $p.Name $heim
        foreach ($s in $k, "$k|genau") { $script:orte[$s] = [pscustomobject]@{ schluessel = $s; name = [string]$o.name; lat = $lat; lon = $lon; flaeche = $flaeche; radius = [int]($o.radius -as [double]) } }
    }
    Save-Orte; $script:weltStand = ''; $offen
}
function Get-HandyKartendaten {
    $heim = Get-Heim; $f = { param($w) [Math]::Round([double]$w, 5) }; $orte = @{}; $offen = @{}
    foreach ($e in Get-KartenEintraege) { if ($e.ort.fehlt) { $offen[$e.id] = @{ stand = $(if ($e.ort.ohne) { 'ohne' } else { 'fehlt' }); text = $e.text } }   # das Handy sagt dann, dass die Suche nichts fand
        if ($null -ne $e.x) { $orte[$e.id] = @{ lat = & $f $e.ort.lat; lon = & $f $e.ort.lon; bild = $e.bild; flaeche = [string]$e.ort.flaeche; radius = [int]$e.ort.radius; text = $e.text; name = $(if ($e.ort.name) { Get-KurzName $e.ort.name $e.text } else { '' }) }
        $k = if ($heim) { Get-RouteSchluessel $heim $e.ort }; $w = if ($k) { (Get-Wegspeicher)[$k] }; if ($w) { $orte[$e.id].weg = @{ linie = [string]$w.linie; text = Get-RouteText $w } } } }
    $kl = @(Get-Kategorien); $bilder = @{}; foreach ($n in (Get-KategorieNamen @(Get-Glossar) $kl)) { $bilder[$n] = Get-KategorieBild $n $kl }
    $aus = @{ orte = $orte; offen = $offen; gruppen = $bilder; zoom = [int]$script:einst.zoom }
    if ($heim) { $aus.heim = @{ lat = & $f $heim.lat; lon = & $f $heim.lon; land = $(if (Test-Deutsch $heim) { 'de' } else { '' }) }; $aus.start = [string]$script:einst.startort }
    $z = Get-KartenEintraege | Where-Object { $_.verfolgt -and $null -ne $_.x } | Select-Object -First 1
    $r = if ($heim -and $z) { Get-Route $heim $z.ort }
    if ($r) { $s = [Math]::Max(1, [Math]::Ceiling($r.punkte.Count / 600)); $aus.route = @(for ($i = 0; $i -lt $r.punkte.Count; $i += $s) { "$((& $f $r.punkte[$i][1]).ToString($script:Inv)),$((& $f $r.punkte[$i][0]).ToString($script:Inv))" }) -join ' ' }
    $aus
}
