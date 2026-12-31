# Gleicht Quests und Glossar mit der Handy-App ab. Wird von Questleiste.ps1 geladen, die Verbindung steht in Handy.ps1.
# Für jedes Handy ist der zuletzt gemeinsame Stand gespeichert. Daran ist zu sehen, welche Seite etwas geändert hat.

$script:HandyApk = Join-Path $PSScriptRoot 'handy\Questleiste.apk'
$script:HandyBasisOrdner = Join-Path (Split-Path $script:QuestDatei) 'handy-app'
$script:FeldNamen = @{ titel = 'Titel'; datum = 'Wann'; zeit = 'Uhrzeit'; wiederholung = 'Wiederholung'; abstand = 'Abstand'; bis = 'Letzter Tag, freiwillig'; notiz = 'Notizen'; text = 'Notizen'; kategorie = 'Kategorie'; termin = 'Art'; erledigtAm = 'Erledigt' }

function Get-HandyBasisDatei([string]$kennung) { if ($kennung -notmatch '^[0-9a-f]{32}$') { throw (L 'Die App auf dem Handy antwortet nicht richtig.') }; Join-Path $script:HandyBasisOrdner "$kennung.json" }
function Read-HandyBasis([string]$kennung) {
    $d = Get-HandyBasisDatei $kennung
    if (Test-Path -LiteralPath $d) { try { return ConvertFrom-Json ([IO.File]::ReadAllText($d, $script:Utf8)) } catch { } }
    [pscustomobject]@{ quests = @(); glossar = @(); gegessen = @() }
}

# --- Zusammenführen ---
# Vergleichsform: Leeres ist gleich, egal ob es fehlt, "" oder 0 ist. Nur bei "termin" und "zeigen" zählt der Unterschied.
function Get-Vergleich([string]$feld, $wert) {
    if ($feld -eq 'termin') { return $(if ($null -eq $wert) { '' } else { [string][bool]$wert }) }
    if ($feld -eq 'zeigen') { return $(if ($null -eq $wert) { '' } else { '=' + (@($wert | Sort-Object) -join '|') }) }
    if ($null -eq $wert -or $wert -is [bool] -and -not $wert -or [string]$wert -in '', '0') { return '' }
    if ($feld -eq 'angaben') { return (@($wert.PSObject.Properties | Where-Object Value | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join '|') }
    ([string]$wert).Replace("`r", '')
}
function Get-TageListe($q) { @($q.erledigtTage | Where-Object { $_ }) }
function Set-Eigenschaft($e, [string]$name, $wert) { $e | Add-Member -NotePropertyName $name -NotePropertyValue $wert -Force }
function Copy-Eintrag($e) { ConvertFrom-Json (ConvertTo-Json $e -Depth 6 -Compress) }
# Meistens ist gar nichts anders, das zeigt der Text am schnellsten. Bei vielen Kontakten macht das den Unterschied.
function Test-Wortgleich($a, $b) { $a -and $b -and (ConvertTo-Json $a -Depth 6 -Compress) -ceq (ConvertTo-Json $b -Depth 6 -Compress) }
function Test-Gleich($a, $b) {
    if (Test-Wortgleich $a $b) { return $true }
    foreach ($n in @($a.PSObject.Properties.Name) + @($b.PSObject.Properties.Name) | Select-Object -Unique) {
        if ($n -in 'id', 'stand') { continue }
        if ($n -eq 'erledigtTage') { if ((@(Get-TageListe $a | Sort-Object -Unique) -join ',') -ne (@(Get-TageListe $b | Sort-Object -Unique) -join ',')) { return $false } }
        elseif ((Get-Vergleich $n $a.$n) -cne (Get-Vergleich $n $b.$n)) { return $false }
    }
    $true
}
# Ein Eintrag, der auf beiden Seiten da ist. $wahl: "id/feld" -> pc oder handy
function Merge-Eintrag($basis, $pc, $handy, $wahl, $fragen) {
    if (Test-Wortgleich $basis $handy) { return $pc }
    $e = Copy-Eintrag $pc
    foreach ($n in @($pc.PSObject.Properties.Name) + @($handy.PSObject.Properties.Name) | Select-Object -Unique) {
        if ($n -in 'id', 'stand') { continue }
        if ($n -eq 'erledigtTage') {
            $b = @(Get-TageListe $basis); $p = @(Get-TageListe $pc); $h = @(Get-TageListe $handy)
            Set-Eigenschaft $e $n @(@($p) + @($h) | Select-Object -Unique | Where-Object { $_ -notin $b -or ($_ -in $p -and $_ -in $h) } | Sort-Object); continue
        }
        $p = Get-Vergleich $n $pc.$n; $h = Get-Vergleich $n $handy.$n; $b = Get-Vergleich $n $basis.$n
        if ($p -ceq $h -or $h -ceq $b) { continue }
        if ($p -cne $b) {
            # Auf beiden Seiten abgehakt: Der spätere Tag gilt, da gibt es nichts zu fragen.
            if ($n -eq 'datum' -and $pc.wiederholung -eq 'nachErledigung' -and $handy.wiederholung -eq 'nachErledigung' -and $p -and $h) { if ([string]::CompareOrdinal($p, $h) -ge 0) { continue } }
            elseif ($n -eq 'erledigtAm' -and $p -and $h) { continue }
            else {
                $k = "$($pc.id)/$n"
                if (-not $wahl[$k]) { $fragen.Add([pscustomobject]@{ schluessel = $k; titel = [string]$pc.titel; feld = $n; pc = $pc; handy = $handy }); continue }
                if ($wahl[$k] -eq 'pc') { continue }
            }
        }
        Set-Eigenschaft $e $n $handy.$n
    }
    $e
}
# Führt eine Liste zusammen. Geändertes geht vor Gelöschtem, damit nichts verloren geht.
function Merge-Liste([string]$art, $basis, $pc, $handy, $wahl, $fragen) {
    $bi = @{}; foreach ($x in $basis) { $bi[$x.id] = $x }; $hi = @{}; foreach ($x in $handy) { $hi[$x.id] = $x }; $pi_ = @{}; foreach ($x in $pc) { $pi_[$x.id] = $x }
    $liste = New-Object 'System.Collections.Generic.List[object]'; $zumPc = New-Object 'System.Collections.Generic.List[object]'
    foreach ($p in $pc) {
        $h = $hi[$p.id]; $b = $bi[$p.id]
        if ($h) { $e = Merge-Eintrag $b $p $h $wahl $fragen; if ([object]::ReferenceEquals($e, $p) -or (Test-Gleich $e $p)) { $liste.Add($p) } else { $liste.Add($e); $zumPc.Add($e) } }
        elseif ($b -and (Test-Gleich $b $p)) { $zumPc.Add($p) }   # am Handy gelöscht
        else { $liste.Add($p) }
    }
    foreach ($h in $handy) {
        if ($pi_[$h.id]) { continue }
        $b = $bi[$h.id]; if ($b -and (Test-Gleich $b $h)) { continue }   # am PC gelöscht
        $da = if ($b) { $null } elseif ($art -eq 'glossar') { $liste | Where-Object { $_.titel -eq $h.titel } | Select-Object -First 1 }
        else { $liste | Where-Object { $_.titel -eq $h.titel -and [string]$_.datum -eq [string]$h.datum -and [string]$_.zeit -eq [string]$h.zeit -and [string]$_.wiederholung -eq [string]$h.wiederholung } | Select-Object -First 1 }
        if (-not $da) { $n = Copy-Eintrag $h; $liste.Add($n); $zumPc.Add($n); continue }
        # Auf beiden Seiten unabhängig angelegt: ergänzen statt doppeln
        $e = Copy-Eintrag $da; $feld = if ($art -eq 'glossar') { 'text' } else { 'notiz' }
        if ($h.$feld -and -not ([string]$e.$feld).Contains([string]$h.$feld)) { Set-Eigenschaft $e $feld "$($e.$feld)`r`n$($h.$feld)".Trim() }
        if ($h.ort -and -not $e.ort) { Set-Eigenschaft $e 'ort' $h.ort }
        if ($h.foto -and -not $e.foto) { Set-Eigenschaft $e 'foto' $h.foto }
        if (-not (Test-Gleich $e $da)) { $liste[$liste.IndexOf($da)] = $e; $zumPc.Add($e) }
    }
    @{ liste = $liste; zumPc = $zumPc }
}
function Merge-Handy($basis, $quests, $glossar, $app, $wahl) {
    $q = @($app.quests | Where-Object { $_ }); $g = @($app.glossar | Where-Object { $_ }); $bq = @($basis.quests | Where-Object { $_ }); $bg = @($basis.glossar | Where-Object { $_ })
    # Fehlt auf einer Seite plötzlich ein Großteil, ist sie eher neu eingerichtet oder beschädigt als aufgeräumt.
    # Ist sie ganz leer, wird nichts gelöscht, sonst entscheidet der Nutzer.
    $fragen = New-Object 'System.Collections.Generic.List[object]'
    foreach ($wo in 'handy', 'pc') {
        $seite = if ($wo -eq 'handy') { @($q) + $g } else { @($quests) + $glossar }; $da = @($seite | ForEach-Object id); $bekannt = @($bq) + $bg; $weg = @($bekannt | Where-Object { $_.id -notin $da }).Count
        if ($weg -ge 3 -and ($weg -eq $bekannt.Count -or ($weg -ge 5 -and $weg * 2 -gt $bekannt.Count))) {
            $k = "*geloescht/$wo"; if ($wahl[$k] -eq 'loeschen') { continue }
            if ($da.Count -and -not $wahl[$k]) { $fragen.Add([pscustomobject]@{ schluessel = $k; titel = ''; feld = '*geloescht'; pc = $weg; handy = $wo }) }
            $bq = @(); $bg = @(); break
        }
    }
    @{ quests = Merge-Liste 'quests' $bq $quests $q $wahl $fragen; glossar = Merge-Liste 'glossar' $bg $glossar $g $wahl $fragen; fragen = $fragen }
}
# Gourmet-Event: Je Lebensmittel und Monat zählt ein Eintrag, zu fragen gibt es da nichts.
function Get-EssSchluessel($e) { "$($e.name)|$(([string]$e.tag).PadRight(7).Substring(0, 7))".ToLower() }
function Test-Essgleich($a, $b) { [string]$a.tag -eq [string]$b.tag -and [string]$a.punkte -eq [string]$b.punkte }
function Merge-Gegessen($basis, $pc, $app) {
    $pc = @($pc | Where-Object { $_ }); if (-not $app.PSObject.Properties['gegessen']) { return $pc }   # App vor 1.2
    $h = @($app.gegessen | Where-Object { $_ }); $bi = @{}; $pi_ = @{}; $hi = @{}
    foreach ($e in $pc) { $pi_[(Get-EssSchluessel $e)] = $e }; foreach ($e in $h) { $hi[(Get-EssSchluessel $e)] = $e }; foreach ($e in @($basis | Where-Object { $_ })) { $bi[(Get-EssSchluessel $e)] = $e }
    foreach ($seite in $pi_, $hi) { $weg = @($bi.Keys | Where-Object { -not $seite[$_] }).Count; if ($weg -ge 3 -and ($weg -eq $bi.Count -or ($weg -ge 5 -and $weg * 2 -gt $bi.Count))) { $bi = @{}; break } }
    foreach ($e in $pc) { $k = Get-EssSchluessel $e; $b = $bi[$k]; $x = $hi[$k]; if ($x) { if ($b -and (Test-Essgleich $b $e)) { $x } else { $e } } elseif (-not $b) { $e } }
    foreach ($e in $h) { $k = Get-EssSchluessel $e; if (-not $pi_[$k] -and -not $bi[$k]) { $e } }
}
function Get-EssUnterschiede($neu, $alt) {
    $i = @{}; foreach ($e in $alt) { if ($e) { $i[(Get-EssSchluessel $e)] = $e } }; $n = 0
    foreach ($e in $neu) { if ($e) { $k = Get-EssSchluessel $e; if (-not $i[$k] -or -not (Test-Essgleich $i[$k] $e)) { $n++ }; $i.Remove($k) } }
    $n + $i.Count
}
# Gemessene Zeiten: Bei jedem Durchgang gilt die spätere Änderung, zu fragen gibt es nichts.
function Merge-Zeiten($basis, $pc, $app) {
    $pc = @($pc | Where-Object { $_ }); if (-not $app.PSObject.Properties['zeiten']) { return $pc }   # App vor 0.19
    $bi = @{}; $pi_ = @{}; $hi = @{}; foreach ($z in $basis) { if ($z) { $bi[$z.id] = $z } }; foreach ($z in $pc) { $pi_[$z.id] = $z }; $h = @($app.zeiten | Where-Object { $_ }); foreach ($z in $h) { $hi[$z.id] = $z }
    foreach ($seite in $pi_, $hi) { $weg = @($bi.Keys | Where-Object { -not $seite[$_] }).Count; if ($weg -ge 3 -and ($weg -eq $bi.Count -or ($weg -ge 5 -and $weg * 2 -gt $bi.Count))) { $bi = @{}; break } }
    $neu = @(foreach ($z in $pc) { $x = $hi[$z.id]; if ($x) { if ([int64]$x.geaendert -gt [int64]$z.geaendert) { $x } else { $z } } elseif (-not $bi[$z.id] -or [int64]$bi[$z.id].geaendert -ne [int64]$z.geaendert) { $z } }
        foreach ($z in $h) { if (-not $pi_[$z.id] -and (-not $bi[$z.id] -or [int64]$bi[$z.id].geaendert -ne [int64]$z.geaendert)) { $z } })
    # Auf beiden Seiten gestartet: Die spätere Messung läuft weiter, die andere endete mit deren Beginn.
    $laufend = @($neu | Where-Object { $_.stand -eq 'laeuft' } | Sort-Object { [int64]$_.seit }, id)
    if ($laufend.Count -gt 1) { $ab = [int64]$laufend[-1].seit; $jetztM = Get-Jetzt; foreach ($z in $laufend[0..($laufend.Count - 2)]) { $k = Copy-Eintrag $z; Set-Zeitstand $k 'pause' $ab; $k.geaendert = $jetztM; $neu[[array]::IndexOf($neu, $z)] = $k } }
    # Dieselbe Quest zweimal offen wird ein Durchgang.
    foreach ($g in @($neu | Where-Object { $_.stand -ne 'fertig' } | Group-Object quest | Where-Object Count -gt 1)) {
        $o = @($g.Group | Sort-Object { $_.stand -ne 'laeuft' }, { -[int64]$_.geaendert }, id); $k = Copy-Eintrag $o[0]; $dazu = $o[1..($o.Count - 1)]
        $k.teile = @($dazu | ForEach-Object { $_.teile }) + @($k.teile) | Where-Object { $_ }; $k.teile = @($k.teile); $k.geaendert = Get-Jetzt
        $neu[[array]::IndexOf($neu, $o[0])] = $k; $neu = @($neu | Where-Object { $_ -notin $dazu })
    }
    $neu
}
function Get-Zeitunterschiede($neu, $alt) {
    $i = @{}; foreach ($z in $alt) { if ($z) { $i[$z.id] = [int64]$z.geaendert } }; $n = 0
    foreach ($z in $neu) { if ($z) { if (-not $i.ContainsKey($z.id) -or $i[$z.id] -ne [int64]$z.geaendert) { $n++ }; $i.Remove($z.id) } }
    $n + $i.Count
}
# Der Saisonkalender mit allen Anpassungen geht fertig ans Handy, eigene Bilder gleich mit.
function Get-HandyGourmet {
    $k = Get-Kalender (Get-Region); $bilder = @{}
    $liste = @(foreach ($l in $k.lebensmittel) {
        $b = Get-EssBildname $l.bild $l.name $l.gruppe; if ($b -like 'eigen-*' -and -not $bilder[$b]) { $bilder[$b] = 'data:image/jpeg;base64,' + [Convert]::ToBase64String([IO.File]::ReadAllBytes((Get-Bilddatei $b))) }
        @{ name = $l.name; gruppe = $l.gruppe; frisch = @($l.frisch); lager = @($l.lager); bild = $b }
    })
    @{ an = [bool]$script:einst.gourmet; region = Get-Anzeige $k.region; quelle = $k.quelle; ki = $k.ki; lebensmittel = $liste; bilder = $bilder }
}
function Get-Unterschiede($neu, $alt) {
    $i = @{}; foreach ($x in $alt) { if ($x) { $i[$x.id] = $x } }; $n = 0
    foreach ($x in $neu) { if (-not $i[$x.id] -or -not (Test-Gleich $x $i[$x.id])) { $n++ }; $i.Remove($x.id) }
    $n + $i.Count
}
# Das Handy ist nie online. Wetter mit Vorhersage und die gezeichnete Minimap bekommt es deshalb fertig mit.
function Get-HandyWetter {
    $w = $script:wetter; if (-not $script:einst.wetter -or -not $w.daten -or ((Get-Date) - $w.zeit).TotalHours -gt 6) { return }
    $jetzt = Get-Date; $j = $w.daten.jetzt
    @{
        zeit = $w.zeit.ToString('s'); anziehen = [string](Get-Kleidung $w.daten $jetzt)
        jetzt = @{ bild = Get-WetterZeichen $j.code $j.hell; grad = Format-Grad $j.temp; text = (L "{0}, gefühlt {1}" $(Get-WetterName $j.code $j.hell) $(Format-Grad $j.gefuehlt)); werte = (L "Luftfeuchte {0} % · Wind {1} km/h" $($j.feuchte) $([int]$j.wind)) + $(if ($j.boeen -ge $j.wind + 10) { (L ", Böen {0}" $([int]$j.boeen)) }) }
        hinweise = @(Get-WetterHinweise $w.daten $w.warnungen $jetzt | Select-Object -First 5 | ForEach-Object { @{ stufe = [int]$_.stufe; text = [string]$_.text } })
        tage = @($w.daten.tage | ForEach-Object { @{ tag = ConvertTo-Tag $_.tag; bild = Get-WetterZeichen $_.code; grad = Format-Grad $_.max; text = (L "{0}, nachts {1}" $(Get-WetterName $_.code) $(Format-Grad $_.min)); werte = (L "Böen bis {0} km/h" $([int]$_.boeen)) + $(if ($_.regen -ge 0.1) { (L " · {0} l/m² Niederschlag" $($_.regen.ToString('0.#', $script:Kultur))) }) } })
    }
}
function Get-HandyKarte {
    if (-not $ui -or -not $ui.KarteBild -or $ui.KarteFeld.Visibility -ne 'Visible' -or -not $ui.KarteBild.Children.Count) { return }
    try {
        $r = $script:KR; $v = New-Object Windows.Media.DrawingVisual; $z = $v.RenderOpen()
        $pinsel = New-Object Windows.Media.VisualBrush $ui.KarteBild; $pinsel.ViewboxUnits = 'Absolute'; $o = [Windows.Media.VisualTreeHelper]::GetOffset($ui.KarteBild); $pinsel.Viewbox = New-Object Windows.Rect $o.X, $o.Y, (2 * $r), (2 * $r)
        $z.DrawRectangle($pinsel, $null, (New-Object Windows.Rect 0, 0, 440, 440)); $z.Close()
        $b = New-Object Windows.Media.Imaging.RenderTargetBitmap 440, 440, 96, 96, ([Windows.Media.PixelFormats]::Pbgra32); $b.Render($v)
        $k = New-Object Windows.Media.Imaging.JpegBitmapEncoder; $k.QualityLevel = 82; $k.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($b)); $s = New-Object IO.MemoryStream; $k.Save($s)
        # Worum es in der Zeile unter der Karte geht: die verfolgte Quest
        $q = $script:kartenQuests | Where-Object { $_.id -eq $script:einst.verfolgt } | Select-Object -First 1
        @{ bild = 'data:image/jpeg;base64,' + [Convert]::ToBase64String($s.ToArray()); info = [string]$ui.KarteInfo.Text; quest = [string]$q.id
            nord = @([Math]::Round([Windows.Controls.Canvas]::GetLeft($ui.KarteNord) / (2 * $r), 3), [Math]::Round([Windows.Controls.Canvas]::GetTop($ui.KarteNord) / (2 * $r), 3)) }
    } catch { }
}
# Eigene Bilder klein mitschicken, die mitgelieferten hat die App selbst.
function Get-HandyLogo([string]$name) {
    try {
        $b = Get-Symbolbild $name; if (-not $b) { return }
        $k = New-Object Windows.Media.Imaging.JpegBitmapEncoder; $k.QualityLevel = 85; $k.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($b)); $s = New-Object IO.MemoryStream; $k.Save($s)
        'data:image/jpeg;base64,' + [Convert]::ToBase64String($s.ToArray())
    } catch { }
}
# Am Handy gewählte Bilder übernehmen: ein Symbol, '' für zurückgesetzt oder der Name eines Fotos.
# Fehlt das Foto noch, kommt es mit diesem Abgleich, bis dahin bleibt die Wahl am Handy stehen. Liefert, was noch wartet.
function Merge-Bildwahl($wahl) {
    $offen = @{}; if (-not $wahl) { return $offen }
    foreach ($p in $wahl.PSObject.Properties) {
        $id = $p.Name; $b = [string]$p.Value; if ($id -notmatch '^[a-z0-9]{1,40}$') { continue }
        if ($b -and (Get-SymbolDatei $b)) { Set-QuestBild $id $b; continue }
        if (-not $b) { if ((Get-QuestBilder)[$id]) { Set-QuestBild $id '' }; continue }
        if ($b -cnotmatch '^[a-f0-9]{32}$') { continue }
        if (Get-SymbolDatei ('eigen-' + $b.Substring(0, 12))) { continue }   # schon übernommen
        $logo = Import-Handybild $b; if (-not $logo) { $offen[$id] = $b; continue }
        Add-Vorschlag $id $logo; Set-QuestBild $id $logo
    }
    $offen
}
# Liefert, was ans Handy geht, oder nichts, wenn die Fragen abgebrochen wurden.
function Merge-HandyApp([string]$text, [scriptblock]$fragen) {
    $app = ConvertFrom-Json $text; $basis = Read-HandyBasis $app.kennung; $wahl = @{}; $vorher = Get-DatenText
    $m = Merge-Handy $basis @(Get-Quests) @(Get-Glossar) $app $wahl
    if ($m.fragen.Count) { $wahl = & $fragen $m.fragen.ToArray(); if (-not $wahl) { return } }
    $anzahl = 0; $ess = @(Get-Gegessen); $zeitenDa = @(Get-Zeiten)
    if ((Get-EssUnterschiede @(Merge-Gegessen $basis.gegessen $ess $app) $ess) -or (Get-Zeitunterschiede @(Merge-Zeiten $basis.zeiten $zeitenDa $app) $zeitenDa) -or $m.fragen.Count -or $m.quests.zumPc.Count -or $m.glossar.zumPc.Count) {
        Edit-Quests {
            param($ql, $gl, $kl, $el, $zl)
            $neueZeiten = @(Merge-Zeiten $basis.zeiten $zl.ToArray() $app); $zl.Clear(); foreach ($z in $neueZeiten) { $zl.Add($z) }
            $neuesEssen = @(Merge-Gegessen $basis.gegessen $el.ToArray() $app); $el.Clear(); foreach ($e in $neuesEssen) { $el.Add($e) }
            if ($wahl.Count -or $vorher -cne (Get-DatenText)) { $m = Merge-Handy $basis $ql.ToArray() $gl.ToArray() $app $wahl }   # sonst gilt das Ergebnis von eben
            if ($m.fragen.Count) { throw (L 'Während des Abgleichs wurde etwas geändert. Bitte nochmal abgleichen.') }
            $alteTitel = @{}; foreach ($g in $gl) { $alteTitel[$g.id] = $g.titel }
            $ql.Clear(); foreach ($q in $m.quests.liste) { $ql.Add($q) }; $gl.Clear(); foreach ($g in $m.glossar.liste) { $gl.Add($g) }
            # Am Handy angelegte Unterkategorien, aber nur, wenn etwas darin steht
            foreach ($k in @($app.kategorien | Where-Object { $_.ober })) { if ($k.name -notin @($kl | ForEach-Object name) -and $k.name -in @($gl | ForEach-Object kategorie)) { $kl.Add([pscustomobject]@{ name = [string]$k.name; frage = ''; ober = [string]$k.ober }) } }
            foreach ($g in $m.glossar.zumPc) { if ($alteTitel[$g.id] -and $alteTitel[$g.id] -cne $g.titel) { Rename-Bezug $ql $g $alteTitel[$g.id] } }
            foreach ($q in $m.quests.zumPc) { if ($ql.Contains($q)) { [void]@(Add-FeldEintraege $gl $kl $q) } }
        }
        $anzahl = (Merge-Zaehler $vorher)
    }
    $quests = @(Get-Quests); $glossar = @(Get-Glossar); $gegessen = @(Get-Gegessen); $zeiten = @(Get-Zeiten); $p = Get-Palette
    $wartet = Merge-Bildwahl $app.bildwahl; $aktionen = @(Merge-Bildaktionen $app.bildaktionen); $sammlung = Get-Sammlung
    $bilder = @{}; $logos = @{}; $eigene = Get-QuestBilder; foreach ($q in $quests + $glossar) { $b = $eigene[[string]$q.id]; if ($b -and $script:Symbole.Contains($b)) { $bilder[$q.id] = $b } elseif ($b -and ($l = Get-HandyLogo $b)) { $bilder[$q.id] = $b; $logos[$b] = $l } }
    Merge-Startwahl $app.startwahl; Merge-Ziel $app.ziel; $orteOffen = Merge-Ortwahl $app.ortwahl; $karte = Get-HandyKarte; if (-not $karte) { $karte = @{} }; $kd = Get-HandyKartendaten; foreach ($x in $kd.Keys) { $karte[$x] = $kd[$x] }
    foreach ($o in @($karte.orte.Values) + @($karte.gruppen.Values | ForEach-Object { @{ bild = $_ } })) { if (-not $script:Symbole.Contains($o.bild) -and -not $logos[$o.bild] -and ($l = Get-HandyLogo $o.bild)) { $logos[$o.bild] = $l } }
    $zeichnet = @{}; $auftraege = Merge-Zeichenauftraege $app.zeichnen
    foreach ($id in $auftraege.Keys) {
        $v = @(foreach ($n in @(Get-Vorschlaege $id | Select-Object -First 6)) { if (-not $logos[$n] -and -not $script:Symbole.Contains($n)) { $l = Get-HandyLogo $n; if (-not $l) { continue }; $logos[$n] = $l }; $n })
        $zeichnet[$id] = @{ stand = $auftraege[$id].stand; text = $auftraege[$id].text; bilder = $v }
    }
    # Was hier fehlt, behält das Handy. Deshalb "zeichnen" ausdrücklich leeren, sonst käme jeder Auftrag wieder.
    # Eigene Bilder ohne Auftrag stehen am Handy auch bei den Vorschlägen, damit man sie dort aufheben oder löschen kann.
    foreach ($id in @($bilder.Keys)) { if (-not $zeichnet[$id] -and $bilder[$id] -like 'eigen-*') { $zeichnet[$id] = @{ stand = ''; text = ''; bilder = @($bilder[$id]) } } }
    $allgemein = @(foreach ($n in $sammlung.bilder) { if (-not $logos[$n]) { $l = Get-HandyLogo $n; if (-not $l) { continue }; $logos[$n] = $l }; $n })
    $neu = [pscustomobject]@{
        kennung = $app.kennung; version = $app.version; quests = $quests; glossar = $glossar; kategorien = @(Get-Kategorien); gegessen = $gegessen; zeiten = $zeiten; bildwahl = $wartet; zeichnen = @{}; ortwahl = $orteOffen; startwahl = $null; bildaktionen = $aktionen; gourmet = Get-HandyGourmet; abgeglichen = (Get-Date).ToString('s')
        aussehen = @{ sprache = $script:sprache; hinten = @($p.hinten); schrift = $p.schrift; akzent = $p.akzent; zier = [bool]$script:Designs[[string]$script:einst.design].zier; bilder = $bilder; logos = $logos; zeichnet = $zeichnet; allgemein = $allgemein; ohne = @($sammlung.ohne); verfolgt = [string]$script:einst.verfolgt; wetter = Get-HandyWetter; wetterAn = [bool]$script:einst.wetter; karte = $karte }
    }
    $json = ConvertTo-Json $neu -Depth 7 -Compress
    # Nur einfache Zeichen, dann kann auf dem Weg durch Windows und adb nichts verloren gehen.
    $json = [regex]::Replace($json, '[^\x20-\x7E]', { param($z) '\u{0:x4}' -f [int][char]$z.Value })
    $stand = Get-Paketstand; $paket = if ($app.app -and $app.app.PSObject.Properties['karte'] -and $stand.stand -and $app.app.karte -ne $stand.stand) { $script:PaketDatei }
    # Fotos gehen einzeln hinüber, jede Seite bekommt nur die, die ihr fehlen. Eine App vor 1.7 kennt noch keine.
    $hin = @(); $her = @()
    if ($app.app -and $app.app.PSObject.Properties['fotos']) {
        $dort = @($app.app.fotos | Where-Object { $_ })
        foreach ($n in Get-Fotonamen $glossar) { if (Get-FotoDatei $n) { if ($n -notin $dort) { $hin += $n } } elseif ($n -in $dort) { $her += $n } }
        foreach ($n in @($wartet.Values) + @($aktionen | ForEach-Object { $_.n })) { if ($n -in $dort -and $n -notin $her) { $her += $n } }
    }
    @{ kennung = $app.kennung; gelesen = ConvertTo-Json @{ quests = @($app.quests); glossar = @($app.glossar); gegessen = @($app.gegessen); zeiten = @($app.zeiten | Where-Object { $_ }) } -Depth 6 -Compress; version = [int]$app.version; json = $json; fotosHin = $hin; fotosHer = $her; bildwahl = [pscustomobject]$wartet; bildaktionen = $aktionen; zeichnen = $app.zeichnen; fotoOrdner = $script:FotoOrdner; karte = $paket; kartenstand = $stand.stand; abgeglichen = $neu.abgeglichen; vomHandy = $anzahl; zumHandy = (Get-Unterschiede $quests $app.quests) + (Get-Unterschiede $glossar $app.glossar) + $(if ($app.PSObject.Properties['gegessen']) { Get-EssUnterschiede $gegessen $app.gegessen } else { 0 }) + (Get-Zeitunterschiede $zeiten $app.zeiten); vorher = $vorher; nachher = Get-DatenText
        basis = ConvertTo-Json @{ quests = $quests; glossar = $glossar; gegessen = $gegessen; zeiten = $zeiten } -Depth 6 -Compress }
}
function Merge-Zaehler([string]$vorher) {
    $a = if ($vorher) { ConvertFrom-Json $vorher }
    (Get-Unterschiede @(Get-Quests) @($a.quests)) + (Get-Unterschiede @(Get-Glossar) @($a.glossar)) + (Get-EssUnterschiede @(Get-Gegessen) @($a.gegessen)) + (Get-Zeitunterschiede @(Get-Zeiten) @($a.zeiten))
}
function Save-HandyBasis($a) {
    $d = Get-HandyBasisDatei $a.kennung; [void][IO.Directory]::CreateDirectory($script:HandyBasisOrdner)
    [IO.File]::WriteAllText("$d.neu", $a.basis, $script:Utf8); [IO.File]::Copy("$d.neu", $d, $true); [IO.File]::Delete("$d.neu")
}

# --- Fragen, wenn beide Seiten dasselbe geändert haben ---
$script:FragenXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Was soll gelten?" Width="560" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True" ShowInTaskbar="False"
        Background="Transparent" ResizeMode="NoResize" WindowStartupLocation="CenterScreen" FontFamily="Segoe UI" FontSize="14"
        Foreground="{DynamicResource Schrift}" UseLayoutRounding="True">
  RESSOURCEN
  <Border Background="{DynamicResource HinterFest}" BorderBrush="{DynamicResource Akzent}" BorderThickness="1" CornerRadius="8">
    <StackPanel Margin="22,18,22,20">
      <TextBlock Text="Was soll gelten?" FontFamily="{DynamicResource Zier}" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}"/>
      <TextBlock Text="Das wurde am PC und am Handy verschieden geändert." FontSize="12.5" Foreground="{DynamicResource Leise}" TextWrapping="Wrap" Margin="0,6,0,0"/>
      <ScrollViewer VerticalScrollBarVisibility="Auto" MaxHeight="430"><StackPanel x:Name="Zeilen" Margin="0,0,8,0"/></ScrollViewer>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,18,0,0">
        <Button x:Name="Spaeter" Style="{StaticResource Flach}" Content="Später" IsCancel="True"/>
        <Button x:Name="Uebernehmen" Style="{StaticResource Flach}" Content="Übernehmen" IsDefault="True" Margin="0"/>
      </StackPanel>
    </StackPanel>
  </Border>
</Window>
'@
function Get-FrageWert($e, [string]$feld) {
    $w = $e.$feld
    $t = switch ($feld) {
        { $_ -in 'datum', 'bis', 'erledigtAm' } { if ($w) { (ConvertFrom-Tag $w).ToString((L 'ddd, d. MMM yyyy'), $script:Kultur) } }
        { $_ -in 'wiederholung', 'abstand' } { Get-WiederholText $e }
        'termin' { if (Test-Termin $e) { (L 'Termin') } else { (L 'Aufgabe') } }
        'bonus' { if ($w) { (L 'Bonusquest') } else { (L 'Normale Quest') } }
        'kategorie' { Get-Anzeige $w }
        'angaben' { @($w.PSObject.Properties | Where-Object Value | ForEach-Object { "$($_.Name): $($_.Value)" }) -join ', ' }
        'zeigen' { @($w) -join ', ' }
        'foto' { if ($w) { (L 'eigenes Foto') } }
        default { [string]$w }
    }
    if ($t) { $t = ([string]$t).Trim(); if ($t.Length -gt 220) { $t.Substring(0, 220) + ' …' } else { $t } } else { (L 'leer') }
}
function Get-FrageName([string]$feld) {
    if ($feld -eq 'ort') { Get-Anzeige 'Wo' } elseif ($feld -eq 'wer') { Get-Anzeige 'Wer' } elseif ($feld -eq 'bonus') { (L 'Bonusquest') } elseif ($feld -eq 'foto') { (L 'Foto') } elseif ($script:FeldNamen[$feld]) { L $script:FeldNamen[$feld] } else { (L 'Felder wählen') }
}
function Show-HandyFragen($fragen) {
    $stile = [regex]::Match($script:BuchXaml, '(?s)<Window\.Resources>.*?(?=</Window\.Resources>)').Value + $script:WahlStil
    $dialog = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml](Convert-Xaml $script:FragenXaml).Replace('RESSOURCEN', $stile))))
    $dialog.Resources.MergedDictionaries.Add($script:farben)
    $script:hf = @{ fenster = $dialog; wahl = @{}; fertig = $false }; $ziel = $dialog.FindName('Zeilen')
    foreach ($f in $fragen) {
        $viel = $f.feld -eq '*geloescht'; $script:hf.wahl[$f.schluessel] = if ($viel) { 'behalten' } else { 'handy' }
        $k = New-Text $(if (-not $viel) { "$($f.titel) · $(Get-FrageName $f.feld)" } elseif ($f.handy -eq 'handy') { (L 'Am Handy fehlen {0} Einträge, die hier noch stehen.' $f.pc) } else { (L 'Hier fehlen {0} Einträge, die am Handy noch stehen.' $f.pc) }) 'Schrift'; $k.FontWeight = 'SemiBold'; $k.TextWrapping = 'Wrap'; $k.Margin = '0,14,0,6'; [void]$ziel.Children.Add($k)
        foreach ($s in $(if ($viel) { 'behalten', 'loeschen' } else { 'handy', 'pc' })) {
            $r = New-Object Windows.Controls.RadioButton; $r.Style = $dialog.FindResource('Wahl'); $r.GroupName = $f.schluessel; $r.Margin = '0,0,0,6'; $r.HorizontalContentAlignment = 'Left'
            if (-not $viel) { $wert = Get-FrageWert $f.$s $f.feld }; $text = if ($s -eq 'behalten') { (L 'Behalten, auf beiden Seiten') } elseif ($s -eq 'loeschen') { (L 'Ich habe sie gelöscht, überall entfernen') } elseif ($s -eq 'pc') { (L "Am PC: {0}" $wert) } else { (L "Am Handy: {0}" $wert) }
            $r.Content = New-Text $text 'Schrift'; [Windows.Automation.AutomationProperties]::SetName($r, $text)
            $r.Tag = @($f.schluessel, $s); $r.IsChecked = $s -in 'handy', 'behalten'; $r.Add_Checked({ $script:hf.wahl[$this.Tag[0]] = $this.Tag[1] }); [void]$ziel.Children.Add($r)
        }
    }
    $dialog.FindName('Uebernehmen').Add_Click({ $script:hf.fertig = $true; $script:hf.fenster.Close() })
    $dialog.Add_MouseLeftButtonDown({ $script:hf.fenster.DragMove() })
    # Vor dem Questbuch, sonst liegt die Frage unsichtbar dahinter und alles wirkt eingefroren.
    $dialog.Owner = if ($script:buch) { $script:buch } else { $fenster }; $dialog.Topmost = $true; $dialog.Add_ContentRendered({ [void]$this.Activate() })
    $script:handyFragt = $true; try { [void]$dialog.ShowDialog() } finally { $script:handyFragt = $false }
    if ($script:hf.fertig) { $script:hf.wahl }
}

# --- Ablauf ---
function Sync-HandyApp([string]$text, [bool]$vonHand) {
    Save-Eintrag
    $a = Merge-HandyApp $text { param($f) Show-HandyFragen $f }
    if (-not $a) { Set-HandyStatus (L 'Der Abgleich wartet noch auf deine Entscheidung.') 'Akzent'; return }
    # Was eben gelesen wurde, ist jetzt am PC enthalten und damit die gemeinsame Grundlage.
    # Ändert das Handy denselben Eintrag gleich weiter, muss deshalb niemand gefragt werden.
    Save-HandyBasis @{ kennung = $a.kennung; basis = $a.gelesen }
    Start-HandyLauf 'schreiben' $vonHand $a
    # Erst losschicken, dann anzeigen: So ist der Weg zum Handy kurz, und das Fenster bleibt zwischendurch bedienbar.
    if ($a.vomHandy) { $script:rueck = @{ vorher = $a.vorher; nachher = $a.nachher }; $script:buchStand = ''; [void]$fenster.Dispatcher.BeginInvoke([Windows.Threading.DispatcherPriority]::Background, [action] { Update-Leiste }) }
}
function Complete-HandyApp($st, $a, [bool]$vonHand) {
    if ($st.ergebnis -eq 'neuer') {   # am Handy ging es inzwischen weiter, der nächste Abgleich folgt von selbst
        Set-HandyStatus (L 'Am Handy hat sich noch etwas geändert. Es wird gleich nochmal abgeglichen.') 'Leise'
        if ($a.vomHandy) { $ui.Rueck.Visibility = 'Visible' }; return
    }
    if ($st.ergebnis -ne 'fertig') { Show-HandyErgebnis (L 'Das Handy hat den neuen Stand nicht angenommen. Bitte nochmal abgleichen.') 'Fehler' (-not $vonHand); return }
    Save-HandyBasis $a
    $viel = [bool]($a.vomHandy + $a.zumHandy)
    Show-HandyErgebnis (L "Mit dem Handy abgeglichen. Vom Handy: {0}, zum Handy: {1}" $a.vomHandy $a.zumHandy) 'Fertig' ($viel -and (-not $vonHand -or $a.vomHandy))
    if ($a.fotosHer.Count) { [void](Merge-Bildwahl $a.bildwahl); [void]@(Merge-Bildaktionen $a.bildaktionen); Update-NachFoto; Update-Leiste }
    Start-Zeichenauftraege $a.zeichnen
    if ($st.fotos -eq 'fehlt') { Show-HandyErgebnis (L 'Abgeglichen, aber nicht alle Fotos kamen an. Bitte nochmal abgleichen.') 'Fehler' (-not $vonHand) }
    if ($st.karte -eq 'fehlt') { Show-HandyErgebnis (L 'Abgeglichen, aber die Karte kam nicht am Handy an. Bitte nochmal abgleichen.') 'Fehler' (-not $vonHand) }
    Update-Version
    if ($a.vomHandy) { $ui.Rueck.Visibility = 'Visible' }   # zuletzt, jede Meldung blendet den Knopf aus
}

# --- Neuere Version übernehmen ---
# Beide Seiten tragen dieselbe Versionsnummer (versionCode im AndroidManifest). Ist das Handy älter, bekommt es die App von hier.
# Ist es neuer, steckt in seiner App auch das Programm für den PC: assets/pc/liste.json nennt jede Datei der App mit Prüfsumme,
# liste.sig ist die Unterschrift dazu. Übernommen wird nur, was zu handy\unterschrift.cer passt.
$script:HandyPaket = 'org.questleiste.handy'
$script:NeuOrdner = Join-Path (Split-Path $script:QuestDatei) 'neue-version'
$script:VorigeVersion = Join-Path (Split-Path $script:QuestDatei) 'vorherige-version'
function Get-ProgrammVersion([string]$ordner = $PSScriptRoot) {
    try { $t = [IO.File]::ReadAllText((Join-Path $ordner 'handy\AndroidManifest.xml')) } catch { return [pscustomobject]@{ nr = 0; name = '' } }
    [pscustomobject]@{ nr = [int][regex]::Match($t, 'versionCode="(\d+)"').Groups[1].Value; name = [regex]::Match($t, 'versionName="([^"]+)"').Groups[1].Value }
}
function Test-GitOrdner { Test-Path -LiteralPath (Join-Path $PSScriptRoot '.git') }
# Nach jedem Abgleich: Welche Seite ist neuer? Eine abgelehnte Installation wird nicht bei jedem Anstecken wiederholt.
function Update-Version {
    $h = $script:handyVersion; $pc = Get-ProgrammVersion; $script:handyNeuer = $false
    if (-not $h -or -not $pc.nr) { return }
    if ($h.nr -lt $pc.nr -and (Test-Path -LiteralPath $script:HandyApk)) {
        $versuch = "$($h.kennung):$($pc.nr)"; $m = Read-HandyStand
        if ($m.versuch -eq $versuch) { return }
        $m.versuch = $versuch; Save-HandyStand $m; Start-HandyLauf 'installieren' $false $script:HandyApk
    } elseif ($h.nr -gt $pc.nr) {
        # Mit Git verwaltete Ordner ändern sich nicht von allein, dort entscheidet der Nutzer.
        if (Test-GitOrdner) { $script:handyNeuer = $true; Update-HandyOptionen; Show-HandyErgebnis (L 'Auf dem Handy ist die neuere Version {0}. Übernehmen kannst du sie in den Optionen unter »Handy«.' $h.name) 'Akzent' $true }
        else { Start-HandyLauf 'holen' $false (Join-Path $script:NeuOrdner 'Questleiste.apk') }
    }
}
function Get-Pruefsumme([byte[]]$b) { $h = [Security.Cryptography.SHA256]::Create(); try { [BitConverter]::ToString($h.ComputeHash($b)).Replace('-', '').ToLower() } finally { $h.Dispose() } }
# Prüft die App vom Handy vollständig und legt das Programm daraus in den Ordner "programm" daneben.
function Expand-Version([string]$apk, [string]$zertifikat = (Join-Path $PSScriptRoot 'handy\unterschrift.cer')) {
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    $falsch = (L 'Die neue Version vom Handy ist nicht richtig unterschrieben und wurde nicht übernommen.')
    $ziel = Join-Path (Split-Path $apk) 'programm'; if (Test-Path -LiteralPath $ziel) { Remove-Item -LiteralPath $ziel -Recurse -Force }
    $z = [IO.Compression.ZipFile]::OpenRead($apk)
    try {
        $inhalt = New-Object 'System.Collections.Generic.Dictionary[string,byte[]]' ([StringComparer]::Ordinal)
        foreach ($e in $z.Entries) {
            if ($inhalt.ContainsKey($e.FullName)) { throw $falsch }
            $s = $e.Open(); $m = New-Object IO.MemoryStream; try { $s.CopyTo($m) } finally { $s.Dispose() }; $inhalt[$e.FullName] = $m.ToArray()
        }
    } finally { $z.Dispose() }
    if (-not $inhalt.ContainsKey('assets/pc/liste.json') -or -not $inhalt.ContainsKey('assets/pc/liste.sig')) { throw $falsch }
    $c = New-Object Security.Cryptography.X509Certificates.X509Certificate2 $zertifikat
    $rsa = [Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPublicKey($c)
    if (-not $rsa.VerifyData($inhalt['assets/pc/liste.json'], $inhalt['assets/pc/liste.sig'], [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)) { throw $falsch }
    $liste = ConvertFrom-Json ($script:Utf8.GetString($inhalt['assets/pc/liste.json'])); $summen = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([StringComparer]::Ordinal)
    foreach ($e in $liste.summen) { $summen[$e.name] = $e.summe }
    foreach ($n in $inhalt.Keys) { if ($n -in 'assets/pc/liste.json', 'assets/pc/liste.sig') { continue }; if (-not $summen.ContainsKey($n) -or $summen[$n] -cne (Get-Pruefsumme $inhalt[$n])) { throw $falsch } }
    foreach ($d in $liste.dateien) {
        if ($d.ziel -notmatch '^[\w.][\w .-]*(/[\w][\w .-]*)*$' -or $d.ziel -match '\.\.|^\.git/' -or -not $inhalt.ContainsKey($d.quelle)) { throw $falsch }
        $f = Join-Path $ziel $d.ziel.Replace('/', '\'); [void][IO.Directory]::CreateDirectory((Split-Path $f)); [IO.File]::WriteAllBytes($f, $inhalt[$d.quelle])
    }
    [IO.File]::Copy($apk, (Join-Path $ziel 'handy\Questleiste.apk'), $true)
    [pscustomobject]@{ nr = [int]$liste.nr; name = [string]$liste.name; ordner = $ziel }
}
# Tauscht die Programmdateien aus. Die alten liegen danach in "vorherige-version", und klappt etwas nicht, kommen sie zurück.
function Install-Version([string]$quelle, [string]$programm = $PSScriptRoot, [string]$sicherung = $script:VorigeVersion) {
    if (Test-Path -LiteralPath $sicherung) { Remove-Item -LiteralPath $sicherung -Recurse -Force }
    $namen = @(Get-ChildItem -LiteralPath $quelle -Recurse -File -Force | ForEach-Object { $_.FullName.Substring($quelle.TrimEnd('\').Length + 1) })
    $kopiere = { param($von, $nach, $n) $f = Join-Path $nach $n; [void][IO.Directory]::CreateDirectory((Split-Path $f)); [IO.File]::Copy((Join-Path $von $n), $f, $true) }
    foreach ($n in $namen) { if (Test-Path -LiteralPath (Join-Path $programm $n)) { & $kopiere $programm $sicherung $n } }
    $neu = New-Object 'System.Collections.Generic.List[string]'
    try { foreach ($n in $namen) { $neu.Add($n); & $kopiere $quelle $programm $n } }
    catch {
        foreach ($n in $neu) { if (Test-Path -LiteralPath (Join-Path $sicherung $n)) { & $kopiere $sicherung $programm $n } else { [IO.File]::Delete((Join-Path $programm $n)) } }
        throw
    }
}
function Complete-Version($st) {
    if ($st.ergebnis -ne 'fertig') { throw (L 'Die neue Version ließ sich nicht vom Handy holen.') }
    try {
        $v = Expand-Version (Join-Path $script:NeuOrdner 'Questleiste.apk')
        if ($v.nr -le (Get-ProgrammVersion).nr) { return }
        Save-Eintrag; Install-Version $v.ordner
    } finally { if (Test-Path -LiteralPath $script:NeuOrdner) { Remove-Item -LiteralPath $script:NeuOrdner -Recurse -Force } }
    $script:neustart = 'Leiste'   # startet Questleiste.ps1 neu, sobald dieses Fenster zu ist
    $fenster.Close()
}
