# Wetter am Startort: aktuelle Werte, passende Kleidung und Hinweise mit sinnvollem Vorlauf.
# Vorhersage: Open-Meteo. Amtliche Warnungen: Deutscher Wetterdienst über Bright Sky (nur in Deutschland).
# Übertragen wird nur der auf etwa einen Kilometer gerundete Startort. Das Handy rechnet dasselbe in handy\web\wetter.js, Änderungen immer in beiden.

$script:wetter = $null          # @{ ort; zeit; daten; warnungen; warnzeit }
$script:WetterDatei = Join-Path $script:KartenOrdner 'wetter.json'

# --- Abrufen ----------------------------------------------------------------------------------------
function Get-WetterOrt($heim) { [string]::Format($script:Inv, '{0:0.00},{1:0.00}', $heim.lat, $heim.lon) }

function Test-Deutsch($heim) { $heim.land -eq 'de' -or $heim.name -match '(Deutschland|Germany|Allemagne|德国|Alemania|Germania|Niemcy|Германия)\s*$|^-?\d+\.\d+, ' }
function Read-WetterSpeicher([string]$ort) {
    try {
        $s = ConvertFrom-Json ([IO.File]::ReadAllText($script:WetterDatei, $script:Utf8))
        if ($s.ort -ne $ort) { return }
        $script:wetter.daten = ConvertFrom-Vorhersage $s.vorhersage; $script:wetter.zeit = [datetime]::Parse($s.zeit, $script:Inv); $script:wetter.vorhersage = $s.vorhersage
        if ($s.warntext) { $script:wetter.warnungen = @(ConvertFrom-Warnungen $s.warntext); $script:wetter.warnzeit = [datetime]::Parse($s.warnzeit, $script:Inv); $script:wetter.warntext = $s.warntext }
    } catch { }
}
function Save-WetterSpeicher {
    $w = $script:wetter
    if (-not $w.vorhersage) { return }
    [void][IO.Directory]::CreateDirectory($script:KartenOrdner)
    [IO.File]::WriteAllText($script:WetterDatei, (ConvertTo-Json @{ ort = $w.ort; zeit = $w.zeit.ToString('s'); vorhersage = $w.vorhersage; warnzeit = $w.warnzeit.ToString('s'); warntext = $w.warntext }), $script:Utf8)
}

function Start-Wetterabruf($heim) {
    $ort = Get-WetterOrt $heim
    if (-not $script:wetter -or $script:wetter.ort -ne $ort) {
        $script:wetter = @{ ort = $ort; zeit = [datetime]::MinValue; warnzeit = [datetime]::MinValue; daten = $null; warnungen = @(); vorhersage = ''; warntext = ''; deutsch = Test-Deutsch $heim }
        Read-WetterSpeicher $ort
    }
    $lat, $lon = $ort.Split(','); $alt = (Get-Date).AddMinutes(-15)
    if ($script:wetter.zeit -lt $alt) {
        Start-Abruf "wetter:$ort" ("https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon" +
            '&current=temperature_2m,relative_humidity_2m,apparent_temperature,precipitation,weather_code,wind_speed_10m,wind_gusts_10m,is_day' +
            '&hourly=temperature_2m,apparent_temperature,precipitation,precipitation_probability,weather_code,wind_gusts_10m,uv_index' +
            '&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_sum,snowfall_sum,wind_gusts_10m_max' +
            '&timezone=auto&timeformat=unixtime&forecast_days=7') 'wetter' $ort
    }
    if ($script:wetter.deutsch -and $script:wetter.warnzeit -lt $alt) { Start-Abruf "warnung:$ort" "https://api.brightsky.dev/alerts?lat=$lat&lon=$lon" 'warnung' $ort }
}
function Complete-Wetter([string]$ort, [string]$art, [string]$json) {
    if ($script:wetter.ort -ne $ort) { return }   # Startort inzwischen geändert
    if ($art -eq 'wetter') { $script:wetter.daten = ConvertFrom-Vorhersage $json; $script:wetter.vorhersage = $json; $script:wetter.zeit = Get-Date }
    else { $script:wetter.warnungen = @(ConvertFrom-Warnungen $json); $script:wetter.warntext = $json; $script:wetter.warnzeit = Get-Date }
    Save-WetterSpeicher
}

# --- Lesen ------------------------------------------------------------------------------------------
function ConvertFrom-Vorhersage([string]$json) {
    $r = ConvertFrom-Json $json
    if (-not $r.current -or -not $r.hourly) { throw (L 'Unklare Wetterdaten') }
    $zeit = { param($u) [DateTimeOffset]::FromUnixTimeSeconds([long]$u).LocalDateTime }
    $c = $r.current; $h = $r.hourly; $d = $r.daily
    @{
        hoehe = [double]$r.elevation
        jetzt = [pscustomobject]@{ temp = [double]$c.temperature_2m; gefuehlt = [double]$c.apparent_temperature; feuchte = [int]$c.relative_humidity_2m; regen = [double]$c.precipitation
            wind = [double]$c.wind_speed_10m; boeen = [double]$c.wind_gusts_10m; code = [int]$c.weather_code; hell = [bool]$c.is_day }
        # Regen und Böen gelten für die Stunde VOR dem Zeitstempel, deshalb um eins versetzt.
        stunden = @(for ($i = 0; $i -lt $h.time.Count - 1; $i++) {
            [pscustomobject]@{ zeit = (& $zeit $h.time[$i]); temp = [double]$h.temperature_2m[$i]; gefuehlt = [double]$h.apparent_temperature[$i]; uv = [double]$h.uv_index[$i]
                regen = [double]$h.precipitation[$i + 1]; wahrsch = [double]$h.precipitation_probability[$i + 1]; code = [int]$h.weather_code[$i + 1]; boeen = [double]$h.wind_gusts_10m[$i + 1] }
        })
        tage = @(for ($i = 0; $i -lt $d.time.Count; $i++) {
            [pscustomobject]@{ tag = (& $zeit $d.time[$i]).Date; code = [int]$d.weather_code[$i]; max = [double]$d.temperature_2m_max[$i]; min = [double]$d.temperature_2m_min[$i]
                regen = [double]$d.precipitation_sum[$i]; schnee = [double]$d.snowfall_sum[$i]; boeen = [double]$d.wind_gusts_10m_max[$i] }
        })
    }
}
function ConvertFrom-Warnungen([string]$json) {
    $r = ConvertFrom-Json $json
    if ($null -eq $r.PSObject.Properties['alerts']) { throw (L 'Unklare Warndaten') }
    $ereignis, $beschreibung, $anweisung = 'event', 'description', 'instruction' | ForEach-Object { "${_}_$(if ($script:sprache -eq 'de') { 'de' } else { 'en' })" }
    foreach ($a in $r.alerts) {
        if ($a.status -ne 'actual' -or $a.response_type -eq 'allclear') { continue }
        $ab = [DateTimeOffset]::Parse($(if ($a.onset) { $a.onset } else { $a.effective }), $script:Inv).LocalDateTime
        [pscustomobject]@{
            # Den Deutschen Wetterdienst gibt es auf Deutsch und Englisch, andere Sprachen bekommen Englisch.
            ereignis = [string]$a.event_de
            name = $script:Kultur.TextInfo.ToTitleCase(([string]$a.$ereignis).ToLower($script:Kultur)); text = "$($a.$beschreibung)`n`n$($a.$anweisung)".Trim()
            ab = $ab; bis = $(if ($a.expires) { [DateTimeOffset]::Parse($a.expires, $script:Inv).LocalDateTime } else { $ab.AddHours(24) })
            stufe = $(switch ($a.severity) { 'minor' { 1 } 'moderate' { 2 } default { 3 } })
            ueber = $(if ($a.description_de -match 'oberhalb (?:von )?(\d+) m') { [int]$Matches[1] } else { 0 })
        }
    }
}

# --- Deuten -----------------------------------------------------------------------------------------
$script:EisCodes = 56, 57, 66, 67
$script:SchneeCodes = 71, 73, 75, 77, 85, 86
function Get-WetterName([int]$code, [bool]$hell = $true) {
    switch ($code) {
        0 { if ($hell) { (L 'Sonnig') } else { (L 'Klar') } } 1 { if ($hell) { (L 'Meist sonnig') } else { (L 'Meist klar') } } 2 { (L 'Teils bewölkt') } 3 { (L 'Bedeckt') }
        { $_ -in 45, 48 } { (L 'Nebel') } { $_ -in 51, 53, 55 } { (L 'Nieselregen') } { $_ -in $script:EisCodes } { (L 'Gefrierender Regen') }
        61 { (L 'Leichter Regen') } 63 { (L 'Regen') } 65 { (L 'Starker Regen') } 71 { (L 'Leichter Schneefall') } { $_ -in 73, 77 } { (L 'Schneefall') } 75 { (L 'Starker Schneefall') }
        { $_ -in 80, 81 } { (L 'Regenschauer') } 82 { (L 'Starke Regenschauer') } { $_ -in 85, 86 } { (L 'Schneeschauer') } 95 { (L 'Gewitter') } { $_ -in 96, 99 } { (L 'Gewitter mit Hagel') }
        default { (L 'Wetter') }
    }
}
function Get-WetterZeichen([int]$code, [bool]$hell = $true) {
    [char]::ConvertFromUtf32($(
        if ($code -le 1) { if ($hell) { 0x2600 } else { 0x263D } } elseif ($code -eq 2) { 0x26C5 } elseif ($code -le 48) { 0x2601 }
        elseif ($code -ge 95) { 0x26A1 } elseif ($code -in $script:SchneeCodes) { 0x2744 } else { 0x2614 }))
}
# Windstufen wie beim Deutschen Wetterdienst
function Get-BoeenName([double]$b) { if ($b -ge 118) { (L 'Orkanböen') } elseif ($b -ge 103) { (L 'Orkanartige Böen') } elseif ($b -ge 89) { (L 'Schwere Sturmböen') } elseif ($b -ge 65) { (L 'Sturmböen') } else { (L 'Windböen') } }
function Get-BoeenStufe([double]$b) { if ($b -ge 89) { 3 } elseif ($b -ge 65) { 2 } else { 1 } }
function Format-Grad([double]$t) { "$([int][Math]::Round($t))°" }
function Test-Nass($s) { $s.regen -ge 0.5 -or ($s.regen -ge 0.2 -and $s.wahrsch -ge 40) }
function New-Hinweis([int]$stufe, [string]$art, [string]$text, [datetime]$ab, [string]$mehr = '', [int]$tage = 1) { [pscustomobject]@{ stufe = $stufe; art = $art; text = $text; ab = $ab; mehr = $mehr; tage = $tage } }

# Was bringt der Rest des Tages? $jetzt ist nur für heute gesetzt, dann zählt die Abweichung vom Wetter gerade eben.
function Get-TagesHinweise($stunden, [string]$vor, $jetzt) {
    $stunden = @($stunden)
    if (-not $stunden.Count) { return }
    $ende = $stunden[-1].zeit.AddHours(1)
    $ab = { param($s) if ($jetzt -and $s -eq $stunden[0]) { (L 'in der nächsten Stunde') } else { (L "ab etwa {0} Uhr" $($s.zeit.Hour)) } }

    $eis = $stunden | Where-Object { $_.code -in $script:EisCodes -and $_.regen -gt 0 } | Select-Object -First 1
    if ($eis) { New-Hinweis 3 'eis' (L "{0}Gefrierender Regen {1}, Glatteisgefahr" ${vor} $(& $ab $eis)) $eis.zeit }
    $blitz = $stunden | Where-Object { $_.code -ge 95 } | Select-Object -First 1
    if ($blitz) { New-Hinweis 2 'gewitter' (L "{0}Gewitter möglich {1}" ${vor} $(& $ab $blitz)) $blitz.zeit }

    # Regen: läuft er schon, zählt das Ende, sonst der Anfang des nächsten Regens. Kurze Pausen gehören dazu.
    $nass = $jetzt -and ($jetzt.regen -gt 0 -or $jetzt.code -ge 51) -and $stunden[0].regen -ge 0.1
    $start = if ($nass) { 0 } else { $i = 0; while ($i -lt $stunden.Count -and -not (Test-Nass $stunden[$i])) { $i++ }; $i }
    if ($start -lt $stunden.Count) {
        $letzte = $start
        for ($i = $start; $i -lt $stunden.Count -and $i -le $letzte + 2; $i++) { if ($stunden[$i].regen -ge 0.1) { $letzte = $i } }
        $teil = $stunden[$start..$letzte]; $staerke = ($teil | Measure-Object regen -Maximum).Maximum
        $schnee = @($teil | Where-Object { $_.code -in $script:SchneeCodes }).Count * 2 -gt $teil.Count
        $was = if ($schnee) { (L 'Schnee') } elseif ($staerke -ge 4) { (L 'Kräftiger Regen') } elseif ($staerke -lt 0.5) { (L 'Leichter Regen') } else { (L 'Regen') }
        $bis = $stunden[$letzte].zeit.AddHours(1); $offen = $bis -ge $ende
        $wann = if ($nass) { if ($offen) { (L 'hält heute an') } else { (L "noch bis etwa {0} Uhr" $($bis.Hour)) } }
        elseif ($offen -or ($jetzt -and $start -eq 0)) { & $ab $stunden[$start] } else { (L "etwa {0} bis {1} Uhr" $($stunden[$start].zeit.Hour) $($bis.Hour)) }
        if (-not $offen -and ($stunden | Where-Object { $_.zeit -ge $bis -and (Test-Nass $_) })) { $wann += (L ', später wieder') }
        New-Hinweis $(if ($staerke -ge 4 -or $schnee) { 2 } else { 1 }) $(if ($schnee) { 'schnee' } else { 'regen' }) "$vor$was $wann" $stunden[$start].zeit
    }

    $spitze = $stunden | Sort-Object boeen -Descending | Select-Object -First 1
    if ($spitze.boeen -ge 50 -and (-not $jetzt -or $spitze.boeen -ge 65 -or $spitze.boeen -ge $jetzt.boeen + 12)) {
        $grenze = [Math]::Max(50.0, $spitze.boeen * 0.85)   # 50.0, sonst rundet PowerShell auf ganze Zahlen
        $erste = $stunden | Where-Object { $_.boeen -ge $grenze } | Select-Object -First 1
        New-Hinweis (Get-BoeenStufe $spitze.boeen) 'wind' (L "{0}{1} bis {2} km/h {3}" $vor $(Get-BoeenName $spitze.boeen) $([int]$spitze.boeen) $(& $ab $erste)) $erste.zeit
    }

    $glatt = $null
    for ($i = 0; $i -lt $stunden.Count -and -not $glatt; $i++) {
        if ($stunden[$i].temp -le 0 -and ($stunden[[Math]::Max(0, $i - 4)..$i] | Measure-Object regen -Sum).Sum -ge 0.5) { $glatt = $stunden[$i] }
    }
    if ($glatt -and -not $eis) { New-Hinweis 2 'eis' (L "{0}Glätte möglich {1}" ${vor} $(& $ab $glatt)) $glatt.zeit }

    if ($jetzt) {
        $kalt = $stunden | Sort-Object temp, zeit | Select-Object -First 1; $warm = $stunden | Sort-Object @{ e = 'temp'; Descending = $true }, zeit | Select-Object -First 1
        $frost = $stunden | Where-Object { $_.temp -lt 0 } | Select-Object -First 1
        if ($jetzt.temp - $kalt.temp -ge 8) { New-Hinweis $(if ($jetzt.temp - $kalt.temp -ge 13) { 2 } else { 1 }) 'temperatur' (L "Kühlt bis {0} Uhr auf {1} ab" $($kalt.zeit.Hour) $(Format-Grad $kalt.temp)) $kalt.zeit }
        elseif ($frost -and $jetzt.temp -gt 1) { New-Hinweis 1 'temperatur' (L "Frost {0}, bis {1}" $(& $ab $frost) $(Format-Grad $kalt.temp)) $frost.zeit }
        if ($warm.temp - $jetzt.temp -ge 8) { New-Hinweis 1 'waerme' (L "Wird bis {0} Uhr {1} warm" $($warm.zeit.Hour) $(Format-Grad $warm.temp)) $warm.zeit }
    }
    $heiss = $stunden | Sort-Object gefuehlt -Descending | Select-Object -First 1
    if ($heiss.gefuehlt -ge 32) { New-Hinweis 2 'hitze' (L "{0}Hitze, gefühlt bis {1}" ${vor} $(Format-Grad $heiss.gefuehlt)) $heiss.zeit }
    $sonne = $stunden | Sort-Object uv -Descending | Select-Object -First 1
    if ($sonne.uv -ge 6) { New-Hinweis 1 'uv' (L "{0}Starke Sonne, UV-Index {1}" ${vor} $([int][Math]::Round($sonne.uv))) $sonne.zeit }
}

# Die nächsten Tage: nur, worauf man sich früh einstellen will. Je heftiger, desto früher.
function Get-AusblickHinweise($tage, [datetime]$heute) {
    $basis = $tage | Where-Object { $_.tag -eq $heute } | Select-Object -First 1
    $kommend = @($tage | Where-Object { $_.tag -gt $heute })
    $fern = { param($t) ($t.tag - $heute).Days }
    $namen = { param($treffer) (@($treffer | ForEach-Object { if ((& $fern $_) -eq 1) { (L 'Morgen') } else { $_.tag.ToString('dddd', $script:Kultur) } }) -join ', ') + $(if ((& $fern @($treffer)[0]) -ge 4) { (L ' (noch unsicher)') }) }
    $melde = { param($treffer, $art, $feld, $stufe, $text)
        $treffer = @($treffer | Where-Object { $_ }); if (-not $treffer.Count) { return }
        $wert = ($treffer | Measure-Object $feld -Maximum).Maximum
        New-Hinweis (& $stufe $wert) $art "$(& $namen $treffer): $(& $text $wert)" $treffer[0].tag '' $treffer.Count
    }
    # Je Windstärke ein eigener Hinweis, damit ein Sturm morgen nicht wie der Orkan am Sonntag klingt.
    foreach ($g in ($kommend | Where-Object { $_.boeen -ge $(if ((& $fern $_) -le 3) { 70 } else { 89 }) } | Group-Object { Get-BoeenName $_.boeen })) {
        & $melde $g.Group 'wind' 'boeen' { param($x) Get-BoeenStufe $x } { param($x) (L "{0} bis {1} km/h" $(Get-BoeenName $x) $([int]$x)) }
    }
    $nah = @($kommend | Where-Object { (& $fern $_) -le 3 })
    & $melde ($nah | Where-Object { $_.regen -ge 25 -and $_.schnee -lt 5 }) 'regen' 'regen' { 2 } { param($x) (L "Sehr viel Regen, bis {0} l/m²" $([int]$x)) }
    & $melde ($nah | Where-Object { $_.schnee -ge 5 }) 'schnee' 'schnee' { 2 } { param($x) (L "Viel Neuschnee, etwa {0} cm" $([int]$x)) }
    & $melde ($nah | Where-Object { $_.code -in $script:EisCodes }) 'eis' 'code' { 2 } { (L 'Gefrierender Regen möglich, Glatteisgefahr') }
    & $melde ($nah | Where-Object { $_.max -ge 33 }) 'hitze' 'max' { 2 } { param($x) (L "Hitze bis {0}" $(Format-Grad $x)) }
    $frostig = @($nah | Where-Object { $_.min -le -10 })
    if ($frostig) { New-Hinweis 2 'temperatur' (L "{0}: Strenger Frost bis {1}" $(& $namen $frostig) $(Format-Grad ($frostig | Measure-Object min -Minimum).Minimum)) $frostig[0].tag '' $frostig.Count }
    elseif ($basis) {
        $wechsel = $kommend | Where-Object { (& $fern $_) -le 2 -and [Math]::Abs($_.max - $basis.max) -ge 8 } | Select-Object -First 1
        if ($wechsel) { New-Hinweis 1 'temperatur' (L "{0}: {1}° {2} als heute, höchstens {3}" $(& $namen $wechsel) $([int][Math]::Abs([Math]::Round($wechsel.max - $basis.max))) $(if ($wechsel.max -lt $basis.max) { (L 'kälter') } else { (L 'wärmer') }) $(Format-Grad $wechsel.max)) $wechsel.tag }
    }
}

function Format-Zeitpunkt([datetime]$z, [datetime]$heute) {
    $tag = switch (($z.Date - $heute).Days) { 0 { (L 'heute') } 1 { (L 'morgen') } default { $z.ToString('dddd', $script:Kultur) } }
    (L "{0} {1} Uhr" $tag $($z.Hour))
}

# Alles zusammen, das Wichtigste zuerst.
function Get-WetterHinweise($daten, $warnungen, [datetime]$jetzt) {
    $heute = $jetzt.Date
    $amtlich = @(foreach ($w in $warnungen) {
        if ($w.bis -le $jetzt -or ($w.ueber -and $daten.hoehe -lt $w.ueber)) { continue }
        $art = switch -Regex ($(if ($w.ereignis) { $w.ereignis } else { $w.name })) { 'Gewitter' { 'gewitter'; break } 'Böen|Sturm|Orkan' { 'wind'; break } 'Schnee' { 'schnee'; break } 'Glätte|Glatteis' { 'eis'; break } 'Regen' { 'regen'; break } 'Hitze' { 'hitze'; break } 'Frost' { 'temperatur'; break } default { 'sonst' } }
        $wann = $(if ($w.ab -gt $jetzt) { "$(Format-Zeitpunkt $w.ab $heute) " }) + (L "bis {0}" $(if ($w.bis.Date -eq $(if ($w.ab -gt $jetzt) { $w.ab.Date } else { $heute })) { (L "{0} Uhr" $($w.bis.Hour)) } else { Format-Zeitpunkt $w.bis $heute }))
        New-Hinweis $w.stufe $art (L "Amtliche Warnung: {0}, {1}" $($w.name) $wann) $w.ab $w.text | Add-Member bis $w.bis -PassThru
    }) | Sort-Object text -Unique
    $rest = @($daten.stunden | Where-Object { $_.zeit -gt $jetzt.AddHours(-1) -and $_.zeit -lt $heute.AddDays(1) })
    $eigene = @(Get-TagesHinweise $rest '' $daten.jetzt)
    # Abends zählt schon der nächste Tag.
    if ($jetzt.Hour -ge 18) { $eigene += @(Get-TagesHinweise @($daten.stunden | Where-Object { $_.zeit -ge $heute.AddHours(30) -and $_.zeit -lt $heute.AddHours(46) }) (L 'Morgen: ') $null) }
    $eigene += @(Get-AusblickHinweise $daten.tage $heute)
    $gesehen = @{}; $script:folge = 0   # bei Gleichstand bleibt die Reihenfolge, so wie am Handy
    $eigene = @($eigene | Sort-Object @{ e = 'stufe'; Descending = $true }, @{ e = 'tage'; Descending = $true }, @{ e = { $script:folge++; $script:folge } } | Where-Object {
        $h = $_; $k = "$($h.art)|$($h.ab.Date)"
        if ($gesehen[$k]) { return $false }
        $gesehen[$k] = $true
        # Regen bleibt immer stehen, sonst genügt die amtliche Warnung für denselben Tag.
        -not ($h.art -ne 'regen' -and $h.tage -eq 1 -and @($amtlich | Where-Object { $_.art -eq $h.art -and $_.stufe -ge $h.stufe -and $_.ab.Date -le $h.ab.Date -and $_.bis -gt $h.ab }).Count)
    })
    @(@($amtlich) + $eigene | Where-Object { $_ } | Sort-Object @{ e = 'stufe'; Descending = $true }, ab, @{ e = { $script:folge++; $script:folge } })
}

# Kleidung für die nächsten acht Stunden, nach gefühlter Temperatur
function Get-Kleidung($daten, [datetime]$jetzt) {
    $bald = @($daten.stunden | Where-Object { $_.zeit -gt $jetzt.AddHours(-1) -and $_.zeit -lt $jetzt.AddHours(8) })
    $klassen = (L 'T-Shirt'), (L 'dünner Pullover'), (L 'leichte Jacke'), (L 'warme Jacke'), (L 'Winterjacke'), (L 'Winterjacke, Mütze und Handschuhe')
    $klasse = { param($g) if ($g -ge 22) { 0 } elseif ($g -ge 17) { 1 } elseif ($g -ge 11) { 2 } elseif ($g -ge 5) { 3 } elseif ($g -ge -3) { 4 } else { 5 } }
    $nun = & $klasse $daten.jetzt.gefuehlt
    $kalt = & $klasse ([Math]::Min($daten.jetzt.gefuehlt, [double]($bald | Measure-Object gefuehlt -Minimum).Minimum))
    $teile = @(if ($kalt - $nun -ge 2) { (L "{0}, für später {1}" $($klassen[$nun]) $($klassen[$kalt])) } else { $klassen[$kalt] })
    $nass = @($bald | Where-Object { Test-Nass $_ })
    if ($nass -or $daten.jetzt.regen -gt 0) {
        $schnee = $nass -and @($nass | Where-Object { $_.code -in $script:SchneeCodes }).Count * 2 -gt $nass.Count
        $teile += if ($schnee) { (L 'feste Schuhe') } elseif (($bald | Measure-Object boeen -Maximum).Maximum -ge 40) { $(if ($kalt -ge 3) { (L 'wasserdicht statt Schirm') } else { (L 'Regenjacke statt Schirm') }) } elseif ($kalt -ge 3) { (L 'wasserdicht oder mit Schirm') } else { (L 'Regenjacke oder Schirm') }
    }
    if (($bald | Measure-Object uv -Maximum).Maximum -ge 6) { $teile += (L 'Sonnencreme') }
    $t = $teile -join ', '; $t.Substring(0, 1).ToUpper() + $t.Substring(1)
}

# Für Fragen wie "Brauche ich heute eine Regenjacke?"
function Get-WetterKontext {
    $w = $script:wetter
    if (-not $script:einst.wetter -or -not $w.daten -or ((Get-Date) - $w.zeit).TotalHours -gt 6) { return 'nicht verfügbar' }
    $jetzt = Get-Date; $j = $w.daten.jetzt
    ConvertTo-Json -Compress -Depth 4 ([ordered]@{
        jetzt = "$(Get-WetterName $j.code $j.hell), $($j.temp) °C, gefühlt $($j.gefuehlt) °C, Luftfeuchtigkeit $($j.feuchte) %, Wind $($j.wind) km/h, Böen $($j.boeen) km/h"
        anziehen = Get-Kleidung $w.daten $jetzt
        hinweise = @(Get-WetterHinweise $w.daten $w.warnungen $jetzt | ForEach-Object text)
        stunden = @($w.daten.stunden | Where-Object { $_.zeit -gt $jetzt.AddHours(-1) -and $_.zeit -lt $jetzt.AddHours(24) } | ForEach-Object { "$($_.zeit.ToString('ddd HH', $script:Kultur)) Uhr: $([int][Math]::Round($_.temp)) °C, $($_.regen) mm, Böen $([int]$_.boeen)" })
        tage = @($w.daten.tage | ForEach-Object { "$($_.tag.ToString('dddd yyyy-MM-dd', $script:Kultur)): $(Get-WetterName $_.code), $([int][Math]::Round($_.min)) bis $([int][Math]::Round($_.max)) °C, $($_.regen) mm, Böen bis $([int]$_.boeen) km/h" })
    })
}

# --- Anzeigen ---------------------------------------------------------------------------------------
function Update-Wetter {
    $ui.Wetter.Visibility = 'Collapsed'
    if (-not $script:einst.wetter -or -not $script:einst.startort) { return }
    $heim = Get-Ort $script:einst.startort $null
    if (-not $heim -or $heim.fehlt) { return }
    Start-Wetterabruf $heim
    $jetzt = Get-Date; $w = $script:wetter; $tag = $script:tag
    if ($tag -lt $jetzt.Date) { return }
    $ui.WetterHinweise.Children.Clear()
    $ui.WetterKopf.Visibility = 'Collapsed'; $ui.WetterAnziehen.Visibility = 'Collapsed'
    if (-not $w.daten -or ($jetzt - $w.zeit).TotalHours -gt 6) {
        $ui.Wetter.Visibility = 'Visible'
        [void]$ui.WetterHinweise.Children.Add((New-Text $(if ($script:sperre["wetter:$($w.ort)"]) { (L 'Wetter gerade nicht erreichbar') } else { (L 'Wetter wird geladen …') }) 'Leise' 12.5))
        return
    }
    if ($tag -eq $jetzt.Date) {
        $j = $w.daten.jetzt
        $ui.WetterBild.Text = Get-WetterZeichen $j.code $j.hell; $ui.WetterGrad.Text = Format-Grad $j.temp
        $ui.WetterText.Text = (L "{0}, gefühlt {1}" $(Get-WetterName $j.code $j.hell) $(Format-Grad $j.gefuehlt))
        $ui.WetterWerte.Text = (L "Luftfeuchte {0} % · Wind {1} km/h" $($j.feuchte) $([int]$j.wind)) + $(if ($j.boeen -ge $j.wind + 10) { (L ", Böen {0}" $([int]$j.boeen)) })
        $ui.WetterAnziehen.Text = Get-Kleidung $w.daten $jetzt; $ui.WetterAnziehen.Visibility = 'Visible'
        foreach ($h in @(Get-WetterHinweise $w.daten $w.warnungen $jetzt | Select-Object -First 5)) {
            $zeile = New-Object Windows.Controls.DockPanel; $zeile.Margin = '0,4,0,0'
            $farbe = if ($h.stufe -ge 3) { 'Fehler' } elseif ($h.stufe -eq 2) { 'Akzent' } else { 'Schrift' }
            $z = New-Text ([string][char]$(if ($h.stufe -ge 2) { 0xE7BA } else { 0xE946 })) $farbe 13; $z.FontFamily = 'Segoe MDL2 Assets'; $z.Margin = '0,2,8,0'; $z.VerticalAlignment = 'Top'
            [void]$zeile.Children.Add($z); [void]$zeile.Children.Add((New-Text ($h.text -replace ' (Uhr|km/h)', "$([char]0xA0)`$1") $farbe 12.5))
            if ($h.mehr) { $t = New-Text $h.mehr '' 12.5; $t.MaxWidth = 380; $zeile.ToolTip = $t }
            [void]$ui.WetterHinweise.Children.Add($zeile)
        }
        # Fehlende Warnungen nicht verschweigen, sonst wirkt es wie Entwarnung.
        if ($w.deutsch -and ($jetzt - $w.warnzeit).TotalHours -gt 1 -and $script:sperre["warnung:$($w.ort)"]) { $t = New-Text (L 'Amtliche Warnungen gerade nicht erreichbar') 'Leise' 12.5; $t.Margin = '0,4,0,0'; [void]$ui.WetterHinweise.Children.Add($t) }
    } else {
        $d = $w.daten.tage | Where-Object { $_.tag -eq $tag } | Select-Object -First 1
        if (-not $d) { return }
        $ui.WetterBild.Text = Get-WetterZeichen $d.code; $ui.WetterGrad.Text = Format-Grad $d.max
        $ui.WetterText.Text = (L "{0}, nachts {1}" $(Get-WetterName $d.code) $(Format-Grad $d.min))
        $ui.WetterWerte.Text = (L "Böen bis {0} km/h" $([int]$d.boeen)) + $(if ($d.regen -ge 0.1) { (L " · {0} l/m² Niederschlag" $($d.regen.ToString('0.#', $script:Kultur))) })
    }
    $ui.WetterKopf.ToolTip = (L "Stand {0} Uhr`nWetterdaten: Open-Meteo.com" $($w.zeit.ToString('HH:mm'))) + $(if ($w.deutsch) { (L "`nWarnungen: Deutscher Wetterdienst über Bright Sky") })
    if (($jetzt - $w.zeit).TotalHours -gt 1) { $ui.WetterWerte.Text += (L " · Stand {0}" $($w.zeit.ToString('HH:mm'))) }
    $ui.WetterKopf.Visibility = 'Visible'; $ui.Wetter.Visibility = 'Visible'
}
