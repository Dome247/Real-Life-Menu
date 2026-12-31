# Minimap: Karte rund um den Startort, Quests mit Ort als Marker, Route zur verfolgten Quest.
# Karte, Ortssuche und Routen kommen von OpenStreetMap-Diensten. Übertragen werden nur Orte, nie Titel oder Notizen.

$script:KR = 88                       # Radius der Karte in Pixeln
$script:kartenQuests = @()
$script:kacheln = @{}
$script:orte = $null
$script:routen = @{}
$script:abrufe = @{}                  # laufende Downloads
$script:sperre = @{}                  # nach Fehlern erst später erneut versuchen
$script:ortSchlange = New-Object System.Collections.Queue
$script:letzteOrtsuche = [datetime]::MinValue
$script:KartenOrdner = Join-Path (Split-Path $script:QuestDatei) 'karte'

function Get-Netz {
    if (-not $script:netz) {
        Add-Type -AssemblyName System.Net.Http
        # 0 = Windows entscheidet (auch TLS 1.3, das der Routendienst verlangt). Nur alte feste Vorgaben ergänzen.
        if ([int][Net.ServicePointManager]::SecurityProtocol) { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 }
        $script:netz = New-Object System.Net.Http.HttpClient
        $script:netz.Timeout = [timespan]::FromSeconds(20)
        [void]$script:netz.DefaultRequestHeaders.UserAgent.TryParseAdd('Real-Life-Menu/1.0')
    }
    $script:netz
}
function Start-Abruf([string]$schluessel, [string]$url, [string]$art, $daten) {
    if ($script:abrufe.ContainsKey($schluessel)) { return }
    if ($script:sperre[$schluessel] -and (Get-Date) -lt $script:sperre[$schluessel]) { return }
    $netz = Get-Netz
    $aufgabe = if ($art -eq 'roh') { [Questleiste.Maler]::Lade($netz, $url) } else { $netz.GetStringAsync($url) }
    $script:abrufe[$schluessel] = @{ aufgabe = $aufgabe; art = $art; daten = $daten }
    $kartenuhr.Start()
}

# --- Orte -------------------------------------------------------------------------------------------
function Read-Orte {
    $script:orte = @{}
    try { foreach ($o in (ConvertFrom-Json ([IO.File]::ReadAllText("$($script:KartenOrdner)\orte.json", $script:Utf8))).orte) { $script:orte[$o.schluessel] = $o } } catch { }
}
function Save-Orte {
    [void][IO.Directory]::CreateDirectory($script:KartenOrdner)
    [IO.File]::WriteAllText("$($script:KartenOrdner)\orte.json", (ConvertTo-Json @{ orte = @($script:orte.Values) } -Depth 4), $script:Utf8)
}
# Das eigene Land zuerst: "Freiburg" soll in Deutschland liegen und nicht in der Schweiz.
$script:Land = [Globalization.RegionInfo]::CurrentRegion.TwoLetterISORegionName.ToLower()
function Get-OrtSchluessel([string]$text, $nahe) {
    $k = $(if ($script:sprache -ne 'de') { "$($script:sprache)|" }) + "$($script:Land)|$($text.Trim().ToLower())"
    if ($nahe) { $k += [string]::Format($script:Inv, '|{0:0.0},{1:0.0}', $nahe.lat, $nahe.lon) }
    $k
}
# Liefert den Ort, $null solange gesucht wird, oder einen Eintrag mit fehlt = $true.
# $genau: selbst eingetragene Adresse, dann ist jede Art von Treffer erlaubt.
function Get-Ort([string]$text, $nahe, [switch]$genau) {
    if ($text -match '^\s*(-?\d{1,2}[.,]\d+)\s*[,;\s]\s*(-?\d{1,3}[.,]\d+)\s*$') {
        $m = $Matches; $lat = [double]::Parse($m[1].Replace(',', '.'), $script:Inv); $lon = [double]::Parse($m[2].Replace(',', '.'), $script:Inv)
        return [pscustomobject]@{ name = [string]::Format($script:Inv, '{0:0.0000}, {1:0.0000}', $lat, $lon); lat = $lat; lon = $lon; flaeche = ''; radius = 0 }
    }
    if (-not $script:orte) { Read-Orte }
    $k = (Get-OrtSchluessel $text $nahe) + $(if ($genau) { '|genau' })
    if ($script:orte.ContainsKey($k)) { return $script:orte[$k] }
    if (-not ($script:ortSchlange | Where-Object { $_.schluessel -eq $k }) -and -not $script:abrufe.ContainsKey("ort:$k") -and
        -not ($script:sperre["ort:$k"] -and (Get-Date) -lt $script:sperre["ort:$k"])) {
        $script:ortSchlange.Enqueue(@{ schluessel = $k; text = $text.Trim(); nahe = $nahe; genau = [bool]$genau; stufe = $(if ($nahe) { 'nahe' } else { 'land' }) })
        $kartenuhr.Start()
    }
    return $null
}
# Nur nachsehen, nicht suchen
# Der Ort eines Glossareintrags. "lage" enthält Koordinaten und die Adresse, zu der sie gehören: Ändert jemand die Adresse, gilt sie nicht mehr.
function Get-GlossarLage($g) { if ($g.lage) { $t = ([string]$g.lage).Split([char[]]'|', 2); if ($t.Count -eq 2 -and $t[1] -ceq [string]$g.ort) { $t[0] } } }
function Get-GlossarOrt($g, $nahe) { $l = Get-GlossarLage $g; if ($l) { Get-Ort $l $null } else { Get-Ort $g.ort $nahe -genau } }
function Get-OrtGemerkt([string]$text, $nahe) { if (-not $script:orte) { Read-Orte }; $script:orte[(Get-OrtSchluessel $text $nahe) + '|genau'] }
function Test-OhneOrt([string]$wohin) { $wohin -match '(?i)^\s*(online|telefon|phone|t[eé]l[eé]phone|en ligne|tel[eé]fono|онлайн|телефон|电话|在线|线上)\s*$' -or (Get-Ortskennung $wohin) -eq 'zuhause' }
function Start-Ortsuche($o) {
    $url = 'https://nominatim.openstreetmap.org/search?format=json&limit=1&polygon_geojson=1&polygon_threshold=0.0003&accept-language=' + $script:sprache + '&q=' + [Uri]::EscapeDataString($o.text)
    if ($o.stufe -eq 'land') { $url += "&countrycodes=$($script:Land)" }
    if ($o.stufe -eq 'nahe') {
        # Erst in der Umgebung suchen, damit "Rewe" nicht am anderen Ende der Welt landet.
        $url += [string]::Format($script:Inv, '&bounded=1&viewbox={0:0.0000},{1:0.0000},{2:0.0000},{3:0.0000}', $o.nahe.lon - 0.7, $o.nahe.lat + 0.45, $o.nahe.lon + 0.7, $o.nahe.lat - 0.45)
    }
    Start-Abruf "ort:$($o.schluessel)" $url 'ort' $o
}
function Complete-Ortsuche($o, [string]$json) {
    $treffer = @(ConvertFrom-Json $json | ForEach-Object { $_ }) | Select-Object -First 1
    # Fern der Heimat nur Städte, Regionen und genaue Adressen annehmen, keine gleichnamigen Läden.
    if ($treffer -and -not $o.genau -and $o.stufe -ne 'nahe' -and $o.nahe -and $treffer.class -notin 'place', 'boundary', 'highway', 'building') { $treffer = $null }
    # Umgebung, dann eigenes Land, dann weltweit
    if (-not $treffer -and $o.stufe -ne 'welt') { $o.stufe = if ($o.stufe -eq 'nahe') { 'land' } else { 'welt' }; $script:ortSchlange.Enqueue($o); return }
    if (-not $treffer) { $script:orte[$o.schluessel] = [pscustomobject]@{ schluessel = $o.schluessel; fehlt = $true }; Save-Orte; return }
    $bb = @($treffer.boundingbox | ForEach-Object { [double]::Parse($_, $script:Inv) })
    $lat = [double]::Parse($treffer.lat, $script:Inv); $lon = [double]::Parse($treffer.lon, $script:Inv)
    $groesse = Get-Entfernung $bb[0] $bb[2] $bb[1] $bb[3]
    $ring = ''
    if ($groesse -gt 250 -and $treffer.geojson.type -in 'Polygon', 'MultiPolygon') {
        $punkte = if ($treffer.geojson.type -eq 'Polygon') { $treffer.geojson.coordinates[0] }
        else { ($treffer.geojson.coordinates | Sort-Object { $_[0].Count } -Descending | Select-Object -First 1)[0] }
        $schritt = [Math]::Max(1, [Math]::Ceiling($punkte.Count / 300))
        $ring = @(for ($i = 0; $i -lt $punkte.Count; $i += $schritt) { [string]::Format($script:Inv, '{0:0.00000},{1:0.00000}', $punkte[$i][0], $punkte[$i][1]) }) -join ' '
    }
    # Manche Sprachen liefern mehrere Schreibweisen: "德国;德國"
    $script:orte[$o.schluessel] = [pscustomobject]@{
        schluessel = $o.schluessel; name = ([string]$treffer.display_name -replace ';[^,]*', ''); lat = $lat; lon = $lon; flaeche = $ring
        radius = $(if ($groesse -gt 250 -and $treffer.class -ne 'highway' -and -not $ring) { [int]($groesse / 2) } else { 0 })
    }
    Save-Orte
}

# --- Rechnen ----------------------------------------------------------------------------------------
function Get-Entfernung([double]$lat1, [double]$lon1, [double]$lat2, [double]$lon2) {
    $r = [Math]::PI / 180
    $a = [Math]::Pow([Math]::Sin(($lat2 - $lat1) * $r / 2), 2) + [Math]::Cos($lat1 * $r) * [Math]::Cos($lat2 * $r) * [Math]::Pow([Math]::Sin(($lon2 - $lon1) * $r / 2), 2)
    12742000 * [Math]::Asin([Math]::Sqrt($a))
}
function Get-Weltpunkt([double]$lat, [double]$lon, [int]$z) {
    $n = 256 * [Math]::Pow(2, $z); $s = [Math]::Sin($lat * [Math]::PI / 180)
    New-Object Windows.Point (($lon + 180) / 360 * $n), ((0.5 - [Math]::Log((1 + $s) / (1 - $s)) / (4 * [Math]::PI)) * $n)
}
function Format-Strecke([double]$m) { if ($m -lt 950) { (L "{0} m" $([Math]::Round($m / 10) * 10)) } else { ($m / 1000).ToString($(if ($m -lt 20000) { '0.0' } else { '0' }), $script:Kultur) + (L ' km') } }

# --- Route ------------------------------------------------------------------------------------------
function Get-RouteSchluessel($von, $nach) {
    $luft = Get-Entfernung $von.lat $von.lon $nach.lat $nach.lon
    if ($luft -lt 30 -or $luft -gt 1500000) { return }
    [string]::Format($script:Inv, '{0}|{1:0.00000},{2:0.00000};{3:0.00000},{4:0.00000}', $(if ($luft -lt 2500) { 'foot' } else { 'car' }), $von.lon, $von.lat, $nach.lon, $nach.lat)
}
# Berechnete Wege bleiben gespeichert, das schont den Dienst, und das Handy bekommt sie fertig mit.
$script:wegspeicher = $null
function Get-Wegspeicher {
    if ($null -eq $script:wegspeicher) {
        $script:wegspeicher = @{}
        try { foreach ($w in (ConvertFrom-Json ([IO.File]::ReadAllText("$($script:KartenOrdner)\routen.json", $script:Utf8))).routen) { if ((Get-Date) -lt ([datetime]$w.am).AddDays(120)) { $script:wegspeicher[[string]$w.k] = $w } } } catch { }
    }
    $script:wegspeicher
}
function Save-Wegspeicher {
    [void][IO.Directory]::CreateDirectory($script:KartenOrdner); $alle = @((Get-Wegspeicher).Values | Sort-Object { $_.am } -Descending | Select-Object -First 400)
    [IO.File]::WriteAllText("$($script:KartenOrdner)\routen.json", (ConvertTo-Json @{ routen = $alle } -Depth 4 -Compress), $script:Utf8)
}
# Nur nachsehen, nicht berechnen lassen
function Get-RouteGemerkt([string]$k) {
    if (-not $k) { return }; if ($script:routen.ContainsKey($k)) { return $script:routen[$k] }
    $w = (Get-Wegspeicher)[$k]; if (-not $w) { return }
    $z = [Questleiste.Weg]::Lies([string]$w.linie); $p = @(for ($i = 0; $i + 1 -lt $z.Length; $i += 2) { , @($z[($i + 1)], $z[$i]) })
    $script:routen[$k] = New-Route $p $w.meter $w.minuten $w.art; $script:routen[$k]
}
function New-Route($punkte, $meter, $minuten, $art) {
    $welt = @(foreach ($q in $punkte) { $s = [Math]::Sin($q[1] * [Math]::PI / 180); , @((($q[0] + 180) / 360), (0.5 - [Math]::Log((1 + $s) / (1 - $s)) / (4 * [Math]::PI))) })
    @{ punkte = $punkte; welt = $welt; meter = [double]$meter; minuten = [int]$minuten; art = [string]$art }
}
function Get-Route($von, $nach, [switch]$still) {
    $k = Get-RouteSchluessel $von $nach; if (-not $k) { return $null }
    $da = Get-RouteGemerkt $k; if ($da) { return $da }
    $t = $k.Split('|')
    Start-Abruf "route:$k" "https://routing.openstreetmap.de/routed-$($t[0])/route/v1/driving/$($t[1])?overview=full&geometries=geojson" 'route' @{ schluessel = $k; art = $t[0]; still = [bool]$still }
    return $null
}
function Get-RouteText($route) { "$(Format-Strecke $route.meter), $(if ($route.minuten -ge 60) { (L "{0} Std. {1} Min." $([Math]::Floor($route.minuten / 60)) $($route.minuten % 60)) } else { (L "{0} Min." $($route.minuten)) }) $(if ($route.art -eq 'foot') { (L 'zu Fuß') } else { (L 'mit dem Auto') })" }
function Complete-Route($d, [string]$json) {
    $r = (ConvertFrom-Json $json).routes | Select-Object -First 1
    if (-not $r) { throw (L 'Keine Route') }
    $p = $r.geometry.coordinates; $lat = New-Object double[] $p.Count; $lon = New-Object double[] $p.Count
    for ($i = 0; $i -lt $p.Count; $i++) { $lon[$i] = $p[$i][0]; $lat[$i] = $p[$i][1] }
    (Get-Wegspeicher)[$d.schluessel] = [pscustomobject]@{ k = $d.schluessel; art = $d.art; meter = [Math]::Round([double]$r.distance); minuten = [int][Math]::Ceiling($r.duration / 60); linie = [Questleiste.Weg]::Packe($lat, $lon, 600); am = (Get-Date).ToString('s') }
    Save-Wegspeicher
}
# Das Ziel der Route darf auch ein Ort oder eine Person aus dem Glossar sein. Für die Karte sieht es dann aus wie eine Quest.
function Get-Glossarziel {
    if (-not $script:einst.verfolgt) { return }
    $g = Get-Glossar | Where-Object { $_.id -eq $script:einst.verfolgt -and $_.ort } | Select-Object -First 1
    if ($g) { [pscustomobject]@{ id = [string]$g.id; titel = [string]$g.titel; ort = [string]$g.ort; bonus = $false; glossar = $g } }
}

# --- Kacheln ----------------------------------------------------------------------------------------
# Rohdaten kommen von OpenFreeMap (Daten: OpenStreetMap), gezeichnet wird auf dem PC, siehe Kartenmaler.cs.
$script:KachelQuelle = 'https://tiles.openfreemap.org/planet'
$script:kachelAdresse = ''; $script:kachelAdresseVon = [datetime]::MinValue
$script:kachelNamen = @{}; $script:kachelZeit = @{}; $script:kachelZaehler = 0
Add-Type -AssemblyName System.Net.Http
Add-Type -Path (Join-Path $PSScriptRoot 'Kartenmaler.cs') -ReferencedAssemblies System.Drawing, System.Core, System.Net.Http, System.IO.Compression
[Questleiste.Maler]::Stil([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'kartenstil.txt'), $script:Utf8))
function Get-RohkachelDatei([string]$name) { "$($script:KartenOrdner)\roh\$name.pbf" }
# Liefert die Datei, sobald sie da ist, und lädt sie sonst.
function Get-Rohkachel([int]$z, [int]$x, [int]$y) {
    $k = "$z-$x-$y"; $datei = Get-RohkachelDatei $k; $da = Test-Path -LiteralPath $datei
    if ($da -and [IO.File]::GetLastWriteTime($datei) -gt (Get-Date).AddDays(-60)) { return $datei }
    # Die Adresse enthält den Stand der Daten und wechselt jede Woche.
    if (-not $script:kachelAdresse -or $script:kachelAdresseVon -lt (Get-Date).AddDays(-1)) { Start-Abruf 'adresse' $script:KachelQuelle 'adresse' $null }
    if ($script:kachelAdresse) { Start-Abruf "roh:$k" $script:kachelAdresse.Replace('{z}', $z).Replace('{x}', $x).Replace('{y}', $y) 'roh' $k }
    if ($da) { $datei }
}
function Get-Kachel([int]$z, [int]$x, [int]$y) {
    $k = "$z-$x-$y"; $script:kachelZeit[$k] = ++$script:kachelZaehler
    if ($script:kacheln.ContainsKey($k)) { return $script:kacheln[$k] }
    if ($script:abrufe.ContainsKey("bild:$k") -or ($script:sperre["bild:$k"] -and (Get-Date) -lt $script:sperre["bild:$k"])) { return }
    $q = [Math]::Min($z, 14); $s = $z - $q; $datei = Get-Rohkachel $q ($x -shr $s) ($y -shr $s)
    if (-not $datei) { return }
    $script:abrufe["bild:$k"] = @{ aufgabe = [Questleiste.Maler]::Male($datei, $q, $z, $x, $y, $script:sprache); art = 'bild'; daten = $k; datei = $datei }
    $kartenuhr.Start()
}
function Save-Kachel([string]$k, $bild) {
    # Nur das zuletzt Gezeigte behalten, jede Kachel braucht 1 MB.
    if ($script:kacheln.Count -ge 110) { foreach ($alt in @($script:kacheln.Keys | Sort-Object { $script:kachelZeit[$_] } | Select-Object -First 40)) { $script:kacheln.Remove($alt); $script:kachelNamen.Remove($alt); $script:kachelZeit.Remove($alt) } }
    $script:kacheln[$k] = New-Kachelbild $bild.Png; $script:kachelNamen[$k] = $bild.Namen
}
function New-Kachelbild([byte[]]$bytes) {
    $b = New-Object Windows.Media.Imaging.BitmapImage
    $b.BeginInit(); $b.CacheOption = 'OnLoad'; $b.StreamSource = New-Object IO.MemoryStream (, $bytes); $b.EndInit(); $b.Freeze()
    $b
}

$kartenuhr = New-Object Windows.Threading.DispatcherTimer
$kartenuhr.Interval = [timespan]::FromMilliseconds(250)
$kartenuhr.Add_Tick({
    $neu = $false; $gefunden = $false
    foreach ($k in @($script:abrufe.Keys)) {
        $a = $script:abrufe[$k]
        if (-not $a.aufgabe.IsCompleted) { continue }
        $script:abrufe.Remove($k); if (-not ($a.art -eq 'route' -and $a.daten.still)) { $neu = $true }
        try {
            if ($a.aufgabe.IsFaulted -or $a.aufgabe.IsCanceled) { throw (L 'Download fehlgeschlagen') }
            switch ($a.art) {
                'adresse' { $script:kachelAdresse = [string]@((ConvertFrom-Json $a.aufgabe.Result).tiles)[0]; $script:kachelAdresseVon = Get-Date }
                'roh' {
                    [void][IO.Directory]::CreateDirectory("$($script:KartenOrdner)\roh"); $datei = Get-RohkachelDatei $a.daten
                    [IO.File]::WriteAllBytes("$datei.neu", [byte[]]$a.aufgabe.Result); [IO.File]::Copy("$datei.neu", $datei, $true); [IO.File]::Delete("$datei.neu")
                }
                'bild' { Save-Kachel $a.daten $a.aufgabe.Result }
                'ort' { Complete-Ortsuche $a.daten $a.aufgabe.Result; $gefunden = $true }
                'route' { Complete-Route $a.daten $a.aufgabe.Result }
                { $_ -in 'wetter', 'warnung' } { Complete-Wetter $a.daten $a.art $a.aufgabe.Result }
            }
        } catch {
            $script:sperre[$k] = (Get-Date).AddMinutes($(if ($a.art -in 'roh', 'adresse') { 1 } else { 5 }))
            if ($a.art -eq 'roh') { $script:kachelAdresse = '' }
            if ($a.art -eq 'bild') { try { [IO.File]::Delete($a.datei) } catch { } }   # beschädigt, dann neu laden
        }
    }
    # Die Ortssuche erlaubt höchstens eine Anfrage pro Sekunde.
    if ($script:ortSchlange.Count -and ((Get-Date) - $script:letzteOrtsuche).TotalSeconds -ge 1.3) {
        $script:letzteOrtsuche = Get-Date
        Start-Ortsuche $script:ortSchlange.Dequeue()
    }
    if (-not $script:abrufe.Count -and -not $script:ortSchlange.Count) { $kartenuhr.Stop() }
    if ($neu) { Update-Karte; Update-Weltkarte; Update-Wetter; Update-OrtInfo }
    # Ist das Handy angesteckt, bekommt es die neuen Orte gleich mit.
    if ($gefunden -and -not $script:ortSchlange.Count -and $script:handyLauf) { Send-Handystand }
})

# --- Zeichnen ---------------------------------------------------------------------------------------
function Add-Marker([double]$x, [double]$y, [string]$farbe, [double]$groesse, [string]$tipp) {
    # Außerhalb der Karte sitzt der Marker wie im Spiel am Rand und zeigt die Richtung.
    $dx = $x - $script:KR; $dy = $y - $script:KR; $ab = [Math]::Sqrt($dx * $dx + $dy * $dy); $max = $script:KR - 9
    if ($ab -gt $max) { $x = $script:KR + $dx / $ab * $max; $y = $script:KR + $dy / $ab * $max; $groesse *= 0.8 }
    $m = New-Object Windows.Shapes.Rectangle
    $m.Width = $groesse; $m.Height = $groesse; $m.StrokeThickness = 1.5; $m.ToolTip = $tipp
    $m.SetResourceReference([Windows.Shapes.Shape]::FillProperty, $farbe)
    $m.SetResourceReference([Windows.Shapes.Shape]::StrokeProperty, 'HinterFest')
    $m.RenderTransformOrigin = '0.5,0.5'; $m.RenderTransform = New-Object Windows.Media.RotateTransform 45
    [Windows.Controls.Canvas]::SetLeft($m, $x - $groesse / 2); [Windows.Controls.Canvas]::SetTop($m, $y - $groesse / 2)
    [void]$ui.KarteBild.Children.Add($m)
}

function Update-Karte {
    if (-not $script:einst.karte) { $ui.Karte.Visibility = 'Collapsed'; return }
    $ui.Karte.Visibility = 'Visible'
    $ui.KarteFeld.Visibility = 'Collapsed'; $ui.KarteEinrichten.Visibility = 'Collapsed'; $ui.KarteInfo.Visibility = 'Visible'
    if (-not $script:einst.startort) { $ui.KarteEinrichten.Visibility = 'Visible'; $ui.KarteInfo.Visibility = 'Collapsed'; return }
    $heim = Get-Ort $script:einst.startort $null
    if (-not $heim) { $ui.KarteInfo.Text = $(if ($script:sperre["ort:$(Get-OrtSchluessel $script:einst.startort $null)"]) { (L 'Karte gerade nicht erreichbar') } else { (L 'Karte wird geladen …') }); return }
    if ($heim.fehlt) { $ui.KarteInfo.Text = (L "Startort »{0}« nicht gefunden" $($script:einst.startort)); $ui.KarteEinrichten.Visibility = 'Visible'; return }
    $ui.KarteFeld.Visibility = 'Visible'

    $z = [int]$script:einst.zoom; $r = $script:KR
    $mitte = Get-Weltpunkt $heim.lat $heim.lon $z
    $lage = { param($lat, $lon) $w = Get-Weltpunkt $lat $lon $z; New-Object Windows.Point ($w.X - $mitte.X + $r), ($w.Y - $mitte.Y + $r) }

    # Verfolgte Quest zuerst, dann die Quests des gezeigten Tages
    $ziele = @(foreach ($q in $script:kartenQuests) {
        $wohin = Get-Zielort $q; $b = if ($q.glossar) { $q.glossar } else { Find-BesondererOrt $wohin }
        if (-not $b -and (Test-OhneOrt $wohin)) { continue }
        $o = if ($b) { Get-GlossarOrt $b $heim } else { Get-Ort $wohin $heim }
        if ($o -and -not $o.fehlt) { @{ quest = $q; ort = $o; verfolgt = $q.id -eq $script:einst.verfolgt } }
        elseif ($q.id -eq $script:einst.verfolgt) { @{ quest = $q; ort = $null; verfolgt = $true; fehlt = [bool]$o.fehlt } }
    })
    $aktiv = $ziele | Where-Object { $_.verfolgt } | Select-Object -First 1
    $route = if ($aktiv.ort) { Get-Route $heim $aktiv.ort }

    # Drehung: Blickrichtung ist der Anfang der Route. Ohne Route liegt Norden oben.
    $drehung = 0.0
    if ($route) {
        $blick = $route.punkte[-1]
        foreach ($p in $route.punkte) { if ((Get-Entfernung $heim.lat $heim.lon $p[1] $p[0]) -gt 150) { $blick = $p; break } }
        $b = & $lage $blick[1] $blick[0]
        $drehung = - [Math]::Atan2($b.X - $r, $r - $b.Y) * 180 / [Math]::PI
    }
    $dreher = New-Object Windows.Media.RotateTransform $drehung, $r, $r

    $ui.KarteBild.Children.Clear()
    $grund = New-Object Windows.Controls.Canvas
    $grund.Width = 2 * $r; $grund.Height = 2 * $r; $grund.RenderTransform = $dreher
    $anzahl = [int][Math]::Pow(2, $z)
    foreach ($tx in [int][Math]::Floor(($mitte.X - $r) / 256)..[int][Math]::Floor(($mitte.X + $r) / 256)) {
        foreach ($ty in [int][Math]::Floor(($mitte.Y - $r) / 256)..[int][Math]::Floor(($mitte.Y + $r) / 256)) {
            if ($ty -lt 0 -or $ty -ge $anzahl) { continue }
            $quelle = Get-Kachel $z ((($tx % $anzahl) + $anzahl) % $anzahl) $ty
            if (-not $quelle) { continue }
            $bild = New-Object Windows.Controls.Image; $bild.Width = 256.5; $bild.Height = 256.5; $bild.Source = $quelle.PSObject.BaseObject
            [Windows.Controls.Canvas]::SetLeft($bild, $tx * 256 - $mitte.X + $r); [Windows.Controls.Canvas]::SetTop($bild, $ty * 256 - $mitte.Y + $r)
            [void]$grund.Children.Add($bild)
        }
    }
    $ton = New-Object Windows.Shapes.Rectangle; $ton.Width = 4 * $r; $ton.Height = 4 * $r; $ton.SetResourceReference([Windows.Shapes.Shape]::FillProperty, 'Kartenton')
    [Windows.Controls.Canvas]::SetLeft($ton, - $r); [Windows.Controls.Canvas]::SetTop($ton, - $r); [void]$grund.Children.Add($ton)

    foreach ($ziel in $ziele) {
        if (-not $ziel.ort) { continue }
        $farbe = if ($ziel.quest.bonus) { 'Bonus' } else { 'Akzent' }
        Add-Kartenform $grund $ziel.ort $farbe $lage
    }
    if ($route) { Add-Kartenweg $grund $route (256 * [Math]::Pow(2, $z)) ($mitte.X - $r) ($mitte.Y - $r) }
    [void]$ui.KarteBild.Children.Add($grund)

    # Besondere Orte aus dem Glossar: kleine Kreise, nur im sichtbaren Ausschnitt
    [void](Find-BesondererOrt 'x')
    # Adressen aus Handy-Kontakten werden nicht alle online gesucht, nur wenn eine Quest dorthin führt.
    foreach ($b in @($script:besondereOrte | Where-Object { $_.quelle -ne 'kontakt' -and -not (Test-KarteAus $_.kategorie $_.id) })) {
        $ort = Get-GlossarOrt $b $heim
        if (-not $ort -or $ort.fehlt -or (Get-Entfernung $heim.lat $heim.lon $ort.lat $ort.lon) -lt 40) { continue }
        $p = $dreher.Transform((& $lage $ort.lat $ort.lon))
        if ([Math]::Sqrt([Math]::Pow($p.X - $r, 2) + [Math]::Pow($p.Y - $r, 2)) -gt $r - 8) { continue }
        $kreis = New-Object Windows.Shapes.Ellipse; $kreis.Width = 11; $kreis.Height = 11; $kreis.StrokeThickness = 2.5; $kreis.ToolTip = $b.titel
        $kreis.SetResourceReference([Windows.Shapes.Shape]::FillProperty, 'HinterFest'); $kreis.SetResourceReference([Windows.Shapes.Shape]::StrokeProperty, 'Schrift')
        [Windows.Controls.Canvas]::SetLeft($kreis, $p.X - 5.5); [Windows.Controls.Canvas]::SetTop($kreis, $p.Y - 5.5)
        [void]$ui.KarteBild.Children.Add($kreis)
    }

    foreach ($ziel in ($ziele | Sort-Object { $_.verfolgt })) {
        if (-not $ziel.ort) { continue }
        $p = $dreher.Transform((& $lage $ziel.ort.lat $ziel.ort.lon))
        # Bei Gebieten zeigt die Fläche das Ziel, ein Marker nur, wenn sie außerhalb liegt.
        $gebiet = $ziel.ort.flaeche -or $ziel.ort.radius
        if ($gebiet -and [Math]::Sqrt([Math]::Pow($p.X - $r, 2) + [Math]::Pow($p.Y - $r, 2)) -lt $r) { continue }
        Add-Marker $p.X $p.Y $(if ($ziel.quest.bonus) { 'Bonus' } else { 'Akzent' }) $(if ($ziel.verfolgt) { 14 } else { 10 }) "$($ziel.quest.titel)`n$($ziel.ort.name)"
    }
    # Spielerpfeil in der Mitte, N am Rand
    $pfeil = New-Object Windows.Shapes.Polygon
    foreach ($p in @(0, -9), @(6.5, 7), @(0, 3.5), @(-6.5, 7)) { $pfeil.Points.Add((New-Object Windows.Point ($r + $p[0]), ($r + $p[1]))) }
    $pfeil.StrokeThickness = 1.5
    $pfeil.SetResourceReference([Windows.Shapes.Shape]::FillProperty, 'Schrift'); $pfeil.SetResourceReference([Windows.Shapes.Shape]::StrokeProperty, 'HinterFest')
    [void]$ui.KarteBild.Children.Add($pfeil)
    $n = $dreher.Transform((New-Object Windows.Point $r, 1))
    [Windows.Controls.Canvas]::SetLeft($ui.KarteNord, $n.X); [Windows.Controls.Canvas]::SetTop($ui.KarteNord, $n.Y)

    $ui.KarteInfo.Text = if ($route) { "$($aktiv.quest.titel): $(Get-RouteText $route)" }
    elseif ($aktiv.ort -and (Get-Entfernung $heim.lat $heim.lon $aktiv.ort.lat $aktiv.ort.lon) -lt 40) { (L "{0}: direkt am Startort" $($aktiv.quest.titel)) }
    elseif ($aktiv.ort) { (L "{0}: {1} Luftlinie" $($aktiv.quest.titel) $(Format-Strecke (Get-Entfernung $heim.lat $heim.lon $aktiv.ort.lat $aktiv.ort.lon))) }
    elseif ($aktiv.fehlt) { (L "Ort »{0}« nicht gefunden" $(Get-Zielort $aktiv.quest)) }
    elseif ($aktiv) { (L 'Ort wird gesucht …') }
    # Ohne Ziel steht hier nichts. Die eigene Adresse wird nie gezeigt, auch nicht für Aufnahmen vom Bildschirm.
    $ui.KarteInfo.Visibility = if ($ui.KarteInfo.Text) { 'Visible' } else { 'Collapsed' }
}

# "Lüneburg, Landkreis Lüneburg, Niedersachsen, Deutschland" -> "Lüneburg, Niedersachsen, Deutschland"
# $gesucht: der eingegebene Text. Ein Lokal im selben Haus wird nur genannt, wenn danach gesucht wurde.
function Get-KurzName([string]$name, [string]$gesucht) {
    $t = @($name -split '\s*,\s*' | Where-Object { $_ -and $_ -notmatch '^\d{4,6}$|^\d\d-\d{3}$|^(Landkreis|Kreis|Regierungsbezirk)\b' })
    # Adresse: "5, Hauptstraße, Altstadt, Lüneburg, ..." -> "Hauptstraße 5, Lüneburg"
    $stadt = if ($t.Count -ge 5) { if ($t[-2] -in 'Berlin', 'Hamburg') { $t[-2] } else { $t[-3] } }
    if ($stadt -and $t[0] -match '^\d+\s*[a-zA-Z]?$') { return "$($t[1]) $($t[0]), $stadt" }
    if ($stadt -and $t.Count -ge 6 -and $t[1] -match '^\d+\s*[a-zA-Z]?$') {
        return $(if ($gesucht.IndexOf($t[0], [StringComparison]::CurrentCultureIgnoreCase) -ge 0) { "$($t[0]), " }) + "$($t[2]) $($t[1]), $stadt"
    }
    if ($t.Count -le 3) { $t -join ', ' } else { "$($t[0]), $($t[-2]), $($t[-1])" }
}
function Set-Verfolgt([string]$id) { $script:einst.verfolgt = $id; Save-Einstellungen; $script:buchStand = '' }
# Ein besonderer Ort wie "Zuhause" wird durch seine Adresse ersetzt.
function Set-Startort([string]$ort) {
    $b = Find-BesondererOrt $ort
    $script:einst.startort = $(if ($b) { $b.ort } else { $ort.Trim() });
    Save-Einstellungen; $script:sperre.Clear()
}
