# Verbindung zu einem Android-Handy per Kabel: übernimmt Einträge aus dessen Kalender und gleicht mit der Handy-App ab (Handyapp.ps1).
# Wird von Questleiste.ps1 geladen. Der Kalender wird nur gelesen. Zuständig ist das Programm adb von Google, das auf Knopfdruck geladen wird und nicht im Repo liegt.

$script:HandyOrdner = Join-Path (Split-Path $script:QuestDatei) 'platform-tools'
$script:HandyDatei = Join-Path (Split-Path $script:QuestDatei) 'handy.json'   # Kalendernamen und was schon übernommen oder abgelehnt ist
$script:HandyRueckblick = 14   # So viele Tage zurück kommen ganztägige Einträge noch als Aufgabe
$script:handyLauf = $null; $script:handyLaden = $null; $script:handyZuletzt = [datetime]::MinValue; $script:handyText = ''; $script:handyFarbe = 'Leise'; $script:hd = $null; $script:handyApp = $false

function Get-AdbPfad {
    if ($env:QUEST_ADB) { return $env:QUEST_ADB }   # für Tests
    $eigen = Join-Path $script:HandyOrdner 'adb.exe'
    if (Test-Path -LiteralPath $eigen) { return $eigen }
    (Get-Command adb.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
}

# --- Gemerktes ---
function Read-HandyStand {
    $s = @{ kalender = @(); eintraege = @(); versuch = '' }
    if (Test-Path -LiteralPath $script:HandyDatei) {
        try { $j = ConvertFrom-Json ([IO.File]::ReadAllText($script:HandyDatei, $script:Utf8)); $s.kalender = @($j.kalender | Where-Object { $_ }); $s.eintraege = @($j.eintraege | Where-Object { $_ }); $s.versuch = [string]$j.versuch } catch { }
    }
    $s
}
function Save-HandyStand($s) { [IO.File]::WriteAllText($script:HandyDatei, (ConvertTo-Json @{ kalender = @($s.kalender); eintraege = @($s.eintraege); versuch = [string]$s.versuch } -Depth 4), $script:Utf8) }

# --- Umwandeln ---
# "Row: 0 _id=5, title=Kino" -> @{ _id = '5'; title = 'Kino' }. Werte dürfen Kommas und Zeilenumbrüche enthalten, deshalb zählt die Reihenfolge der Spalten.
function ConvertFrom-HandyZeilen([string]$text, [string[]]$spalten) {
    $muster = '(?s)^Row: \d+ ' + (($spalten | ForEach-Object { "$_=(.*?)" }) -join ', ') + '\s*$'
    foreach ($teil in [regex]::Split($text.Replace("`r`n", "`n"), "(?m)^(?=Row: \d+ $($spalten[0])=)")) {
        $m = [regex]::Match($teil, $muster); if (-not $m.Success) { continue }
        $z = @{}; for ($i = 0; $i -lt $spalten.Count; $i++) { $w = $m.Groups[$i + 1].Value; $z[$spalten[$i]] = if ($w -ceq 'NULL') { '' } else { $w } }
        $z
    }
}
$script:HandySpalten = '_id', '_sync_id', 'original_id', 'allDay', 'dtstart', 'dtend', 'eventStatus', 'lastDate', 'deleted', 'rrule', 'calendar_access_level', 'eventLocation', 'title', 'description'

function ConvertFrom-HandyZeit([string]$ms, [bool]$ganztags) {
    $t = [DateTimeOffset]::FromUnixTimeMilliseconds([long]$ms)
    if ($ganztags) { $t.UtcDateTime } else { $t.LocalDateTime }
}
# Notizen aus Kalendern enthalten manchmal HTML.
function ConvertFrom-HandyNotiz([string]$text) {
    if ($text -match '</?[a-zA-Z][^>]*>') { $text = [Net.WebUtility]::HtmlDecode((($text -replace '(?i)<br\s*/?>|</p>|</li>', "`n") -replace '<[^>]+>', '')) }
    (($text -replace '\r', '') -replace '\n{3,}', "`n`n").Trim() -replace '\n', "`r`n"
}
# Wiederholung des Kalenders in die der Questleiste übersetzen. Ein Eintrag je Wochentag, $null heißt: kennt Real Life Menu nicht.
function ConvertFrom-Regel([string]$regel, [datetime]$start) {
    $r = @{}; foreach ($t in ($regel -split ';')) { $n, $w = $t -split '=', 2; $r[$n] = $w }
    $abstand = if ($r.INTERVAL) { [int]$r.INTERVAL } else { 1 }
    $kuerzel = 'SU', 'MO', 'TU', 'WE', 'TH', 'FR', 'SA'; $tage = @($r.BYDAY -split ',' | Where-Object { $_ })
    if ($r.BYSETPOS -or $r.BYWEEKNO -or $r.BYYEARDAY -or $abstand -gt 999) { return }
    $eins = { param($art, $tag, $n) @{ art = $art; abstand = $(if ($n -gt 1) { $n } else { 0 }); start = $tag } }
    switch ($r.FREQ) {
        'DAILY' { if (-not $tage -and -not $r.BYMONTH) { & $eins 'taeglich' $start $abstand } }
        'WEEKLY' {
            if ($abstand -eq 1 -and ((@($tage | Sort-Object) -join ',') -eq 'FR,MO,TH,TU,WE')) { return (& $eins 'werktags' $start 1) }
            if ($tage | Where-Object { $_ -notin $kuerzel }) { return }
            if (-not $tage) { $tage = @($kuerzel[[int]$start.DayOfWeek]) }
            # Wochen zählen ab dem Montag der ersten Woche, bei WKST=SU ab dem Sonntag.
            $versatz = if ($r.WKST -eq 'SU') { [int]$start.DayOfWeek } else { ([int]$start.DayOfWeek + 6) % 7 }
            foreach ($t in $tage) {
                $i = [array]::IndexOf($kuerzel, $t); if ($r.WKST -ne 'SU') { $i = ($i + 6) % 7 }
                $tag = $start.AddDays($i - $versatz); if ($tag -lt $start) { $tag = $tag.AddDays(7 * $abstand) }
                & $eins 'woechentlich' $tag $abstand
            }
        }
        'MONTHLY' { if (-not $tage -and (-not $r.BYMONTHDAY -or $r.BYMONTHDAY -eq [string]$start.Day)) { & $eins 'monatlich' $start $abstand } }
        'YEARLY' { if (-not $tage -and (-not $r.BYMONTH -or $r.BYMONTH -eq [string]$start.Month) -and (-not $r.BYMONTHDAY -or $r.BYMONTHDAY -eq [string]$start.Day)) { & $eins 'jaehrlich' $start $abstand } }
    }
}

# Kalenderzeilen -> Einträge mit id, sync, art (quest/glossar), stand (Inhalt), datum (nächster Tag), hinweis
function ConvertTo-HandyEintraege($zeilen, $folgen, [string]$geraet, [datetime]$heute) {
    $vorsilben = @{}
    foreach ($v in 'Person:', 'Ort:') { foreach ($x in $v, (L $v)) { $vorsilben[$x.TrimEnd(':', [char]0xFF1A, ' ', [char]0xA0).ToLower()] = $v } }
    foreach ($z in $zeilen) {
        $titel = ($z.title -replace '\s+', ' ').Trim()
        if (-not $titel -or -not $z.dtstart -or $z.deleted -eq '1' -or $z.eventStatus -eq '2') { continue }
        $abo = $z.calendar_access_level -and [int]$z.calendar_access_level -lt 500   # abonniert, zum Beispiel Feiertage
        $ort = ($z.eventLocation -replace '\s+', ' ').Trim(); $notiz = ConvertFrom-HandyNotiz $z.description
        $neu = { param($zusatz, $art, $stand, $datum, $hinweis)
            [pscustomobject]@{ id = "${geraet}:$($z._id)$zusatz"; sync = $(if ($z._sync_id) { "$($z._sync_id)$zusatz" } else { '' }); art = $art; stand = $stand; datum = $datum; hinweis = $hinweis; abo = $abo } }
        $m = [regex]::Match($titel, '^([^:\uFF1A]{2,20})\s*[:\uFF1A]\s*(\S.*)$')
        $vorsilbe = if ($m.Success) { $vorsilben[$m.Groups[1].Value.Trim().ToLower()] }
        if ($vorsilbe) {
            $kategorie = if ($vorsilbe -eq 'Person:') { 'Besondere Personen' } elseif ($ort) { 'Besondere Orte' } else { 'Orte' }
            & $neu '' 'glossar' ([pscustomobject]@{ titel = $m.Groups[2].Value.Trim(); kategorie = $kategorie; text = $notiz; ort = $ort }) '' ''; continue
        }
        $ganz = $z.allDay -eq '1'; $start = ConvertFrom-HandyZeit $z.dtstart $ganz; $zeit = if ($ganz) { '' } else { $start.ToString('HH:mm', $script:Inv) }
        $bau = { param([datetime]$tag, $art, $abstand, $bis) [pscustomobject]@{ titel = $titel; datum = ConvertTo-Tag $tag; zeit = $zeit; ort = $ort; notiz = $notiz; wiederholung = [string]$art; abstand = [int]$abstand; bis = [string]$bis } }
        if ($z.rrule) {
            $bis = if ($z.rrule -match 'UNTIL|COUNT' -and $z.lastDate) { ConvertTo-Tag (ConvertFrom-HandyZeit ([string]([long]$z.lastDate - 1)) $ganz) } else { '' }
            $serien = @(ConvertFrom-Regel $z.rrule $start.Date)
            foreach ($s in $serien) {
                $stand = & $bau $s.start $s.art $s.abstand $bis; $naechster = Get-NaechsterTermin $stand $heute
                if ($naechster) { & $neu $(if ($serien.Count -gt 1) { "/$([int]$s.start.DayOfWeek)" }) 'quest' $stand (ConvertTo-Tag $naechster) '' }
            }
            if (-not $serien.Count) {
                $f = $folgen | Where-Object { $_.event_id -eq $z._id } | ForEach-Object { (ConvertFrom-HandyZeit $_.begin $ganz).Date } | Where-Object { $_ -ge $heute } | Sort-Object | Select-Object -First 1
                if ($f) { $t = ConvertTo-Tag $f; & $neu "/$t" 'quest' (& $bau $f '' 0 '') $t (L 'Nur der nächste Tag, diese Wiederholung kennt Real Life Menu nicht') }
            }
            continue
        }
        # Vergangene Termine sind vorbei, eine Aufgabe von gestern ist aber noch zu erledigen.
        if ($start.Date -lt $heute -and (-not $ganz -or $start.Date -lt $heute.AddDays(-$script:HandyRueckblick))) { continue }
        if ($ganz -and $z.dtend) {
            $ende = (ConvertFrom-HandyZeit ([string]([long]$z.dtend - 1)) $true).Date
            if ($ende -gt $start.Date) { $notiz = "$(L "Bis {0}" $ende.ToString((L 'ddd, d. MMM yyyy'), $script:Kultur))`r`n$notiz".Trim() }
        }
        & $neu '' 'quest' (& $bau $start.Date '' 0 '') (ConvertTo-Tag $start) ''
    }
}

# Quest zum selben Titel aus einem abonnierten Kalender, zum Beispiel der Feiertag vom letzten Jahr. Wie "vorgaenger" in Umwandler.java.
function Get-HandyVorgaenger($e, $gemerkt, $quests) {
    $frueher = @($gemerkt | Where-Object { $_.ziel } | ForEach-Object { $s = ConvertFrom-Json $_.stand; if ($s.titel -ceq $e.stand.titel -and -not $s.kategorie) { @{ ziel = $_.ziel; datum = [string]$s.datum } } } | Sort-Object { $_.datum } -Descending)
    foreach ($f in $frueher) { $q = $quests | Where-Object { $_.id -eq $f.ziel } | Select-Object -First 1; if ($q) { return @{ quest = $q } } }
    if ($frueher.Count) { @{ quest = $null } }
}
# Einträge aus abonnierten Kalendern gelten nur an ihrem Tag. Eigener Titel, Stern und Bild vom letzten Mal bleiben.
function Set-WieFrueher($q, $v) {
    Set-Termin $q $true
    if (-not $v) { return }
    foreach ($f in 'titel', 'symbol', 'feiertag', 'termin') { if ($null -ne $v.$f -and '' -ne [string]$v.$f) { $q | Add-Member $f $v.$f -Force } }
    $q | Add-Member wie $(if ($v.wie) { $v.wie } else { $v.id }) -Force
}
# Was davon ist neu oder geändert? Abgelehntes und hier Gelöschtes kommt nicht wieder, solange es am Handy gleich bleibt.
function Get-HandyNeues($eintraege, $gemerkt, $quests, $glossar) {
    $nachId = @{}; $nachSync = @{}
    foreach ($g in $gemerkt) { if ($g.id) { $nachId[[string]$g.id] = $g }; if ($g.sync) { $nachSync[[string]$g.sync] = $g } }
    foreach ($e in $eintraege) {
        $alt = if ($e.sync -and $nachSync[$e.sync]) { $nachSync[$e.sync] } else { $nachId[$e.id] }
        # Dieselbe Nummer kann später ein anderer Termin tragen.
        if ($alt -and $alt.sync -and $e.sync -and $alt.sync -ne $e.sync) { $alt = $null }
        $text = ConvertTo-Json $e.stand -Compress
        if ($alt -and $alt.stand -ceq $text) { continue }
        if ($e.abo -and -not $alt -and ($v = Get-HandyVorgaenger $e $gemerkt $quests) -and (-not $v.quest -or $v.quest.wiederholung)) { continue }   # letztes Jahr gelöscht oder kommt schon von selbst jedes Jahr
        $r = [pscustomobject]@{ eintrag = $e; alt = $alt; text = $text; ziel = $null; an = $true; hinweis = $e.hinweis }
        if ($alt -and $alt.ziel) { $r.ziel = @($(if ($e.art -eq 'quest') { $quests } else { $glossar }) | Where-Object { $_.id -eq $alt.ziel }) | Select-Object -First 1 }
        if ($r.ziel) { $r.hinweis = (L 'Am Handy geändert') }
        elseif ($e.art -eq 'quest' -and ($quests | Where-Object { $_.titel -eq $e.stand.titel -and $_.zeit -eq $e.stand.zeit -and ($_.datum -eq $e.datum -or ($_.wiederholung -and $_.wiederholung -eq $e.stand.wiederholung)) })) { $r.an = $false; $r.hinweis = (L 'Gibt es schon') }
        elseif ($e.art -eq 'glossar') {
            $da = @($glossar | Where-Object { $_.titel -eq $e.stand.titel }) | Select-Object -First 1
            if ($da) { $r.ziel = $da; $r.hinweis = (L 'Ergänzt den Eintrag im Glossar') }
        }
        $r
    }
}

function Set-HandyQuest($q, $e, $altText) {
    $alt = if ($altText) { ConvertFrom-Json $altText }
    foreach ($f in 'titel', 'zeit', 'ort', 'notiz', 'wiederholung', 'abstand', 'bis') { if (-not $alt -or [string]$alt.$f -cne [string]$e.stand.$f) { $q.$f = $e.stand.$f } }
    if (-not $alt -or $alt.datum -cne $e.stand.datum) { $q.datum = $e.datum; $q.erledigtAm = '' }
}
function Set-HandyGlossar($g, $e, $altText) {
    $alt = if ($altText) { ConvertFrom-Json $altText }; $s = $e.stand
    if ($alt) { $g.titel = $s.titel }
    if ($alt.text -and ([string]$g.text).Contains($alt.text)) { $g.text = $g.text.Replace($alt.text, $s.text).Trim() }
    elseif ($s.text -and -not ([string]$g.text).Contains($s.text)) { $g.text = "$($g.text)`r`n$($s.text)".Trim() }
    if ($s.ort -and (-not $g.ort -or ($alt -and $g.ort -eq $alt.ort))) { $g | Add-Member ort $s.ort -Force }
}
# $zeilen aus Get-HandyNeues: an = übernehmen, sonst merken, dass es nicht gewünscht ist.
function Save-HandyAuswahl($zeilen) {
    $zaehler = @{ quests = 0; glossar = 0 }; $merkListe = (Read-HandyStand).eintraege
    $vorher = Get-DatenText; $merkVorher = if (Test-Path -LiteralPath $script:HandyDatei) { [IO.File]::ReadAllText($script:HandyDatei, $script:Utf8) } else { '' }
    if (@($zeilen | Where-Object an).Count) {
        Edit-Quests {
            param($ql, $gl)
            foreach ($r in @($zeilen | Where-Object an)) {
                $e = $r.eintrag; $s = $e.stand; $alt = if ($r.alt -and $r.alt.ziel -and $r.ziel) { $r.alt.stand } else { '' }
                if ($e.art -eq 'quest') {
                    $q = if ($r.ziel) { $ql | Where-Object { $_.id -eq $r.ziel.id } | Select-Object -First 1 }
                    if ($q) { Set-HandyQuest $q $e $alt } else { $q = New-Quest -Titel $s.titel -Datum $e.datum -Zeit $s.zeit -Ort $s.ort -Notiz $s.notiz -Wiederholung $s.wiederholung -Bis $s.bis -Abstand $s.abstand; if ($e.abo) { Set-WieFrueher $q (Get-HandyVorgaenger $e $merkListe $ql).quest }; $ql.Add($q) }
                    $r.ziel = $q; $zaehler.quests++
                } else {
                    # Zwei Einträge zur selben Person landen in einem.
                    $g = $gl | Where-Object { ($r.ziel -and $_.id -eq $r.ziel.id) -or (-not $r.ziel -and $_.titel -eq $s.titel) } | Select-Object -First 1
                    if ($g) { Set-HandyGlossar $g $e $alt } else { $g = New-GlossarEintrag $s.titel $s.kategorie $s.text $s.ort; $gl.Add($g) }
                    $r.ziel = $g; $zaehler.glossar++
                }
            }
        }
    }
    $m = Read-HandyStand; $ersetzt = @($zeilen | ForEach-Object { if ($_.alt) { $_.alt.id } })
    $m.eintraege = @($m.eintraege | Where-Object { $_.id -notin $ersetzt }) + @(foreach ($r in $zeilen) {
        # Abgelehnte Änderung: Die Quest bleibt verknüpft, spätere Änderungen werden wieder angeboten.
        [pscustomobject]@{ id = $r.eintrag.id; sync = $r.eintrag.sync; ziel = $(if ($r.an) { $r.ziel.id } elseif ($r.alt) { [string]$r.alt.ziel } else { '' }); stand = $r.text }
    })
    Save-HandyStand $m
    if ($zaehler.quests + $zaehler.glossar) { $script:rueck = @{ vorher = $vorher; nachher = Get-DatenText; handy = $merkVorher } }
    $zaehler
}

# --- Handy lesen, im Hintergrund ---
$script:HandyLesen = @'
param($adb, $gewaehlt, $geduld, $spalten, $st, $modus, $daten)
$quelle = "content://org.questleiste.handy.abgleich/daten"
function Adb([string]$befehl, [int]$ms, [string]$ein, [switch]$nurAus) {
    $psi = New-Object Diagnostics.ProcessStartInfo $adb, "-P 5038 $befehl"   # eigener Anschluss, stört Android Studio nicht
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = New-Object Text.UTF8Encoding($false); $psi.RedirectStandardInput = [bool]$ein
    $p = [Diagnostics.Process]::Start($psi); $aus = $p.StandardOutput.ReadToEndAsync(); $err = $p.StandardError.ReadToEndAsync()
    if ($ein) { $y = [Text.Encoding]::ASCII.GetBytes($ein); $p.StandardInput.BaseStream.Write($y, 0, $y.Length); $p.StandardInput.Close() }
    if (-not $p.WaitForExit($ms)) { try { $p.Kill() } catch { }; throw 'zeit' }
    if ($nurAus) { $aus.Result } else { $aus.Result + $err.Result }
}
function Rohdaten([string]$befehl, [int]$ms) {   # unverändert, für Bilder
    $psi = New-Object Diagnostics.ProcessStartInfo $adb, "-P 5038 $befehl"; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true
    $p = [Diagnostics.Process]::Start($psi); $m = New-Object IO.MemoryStream; $l = $p.StandardOutput.BaseStream.CopyToAsync($m)
    if (-not $l.Wait($ms)) { try { $p.Kill() } catch { }; throw 'zeit' }
    , $m.ToArray()
}
function Dienst([string]$befehl) {   # ohne Umleitung: der Dienst würde die Ausgabe sonst offen halten
    $psi = New-Object Diagnostics.ProcessStartInfo $adb, "-P 5038 $befehl"; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $p = [Diagnostics.Process]::Start($psi); if (-not $p.WaitForExit(12000)) { try { $p.Kill() } catch { } }
}
try {
    Dienst 'start-server'
    $uhr = [Diagnostics.Stopwatch]::StartNew(); $nummer = ''
    while (-not $nummer) {
        $liste = Adb 'devices' 8000
        if ($liste -match '(?m)^(\S+)\tdevice\s*$') { $nummer = $Matches[1]; break }
        if ($liste -match '(?m)^\S+\tunauthorized') { $st.status = 'erlauben'; if ($uhr.Elapsed.TotalSeconds -gt 60) { $st.ergebnis = 'verweigert'; return } }
        elseif ($liste -match '(?m)^\S+\toffline') {
            if (-not $geweckt -and $uhr.Elapsed.TotalSeconds -gt 3) { $geweckt = $true; [void](Adb 'reconnect offline' 5000) }
            if ($uhr.Elapsed.TotalSeconds -gt 15) { $st.ergebnis = 'offline'; return }
        }
        elseif ($uhr.Elapsed.TotalSeconds -gt $geduld) { $st.ergebnis = 'keins'; return }
        Start-Sleep -Milliseconds 700
    }
    if ($modus -eq 'horchen') {
        $st.status = 'horchen'
        $psi = New-Object Diagnostics.ProcessStartInfo $adb, "-P 5038 -s $nummer logcat -v raw -T 1 -s QuestleisteNeu:W"; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.RedirectStandardOutput = $true
        $p = [Diagnostics.Process]::Start($psi); $zeile = $p.StandardOutput.ReadLineAsync(); $ruhe = if ($daten.gleich) { [Diagnostics.Stopwatch]::StartNew() }; $n = 0
        try {
            while (-not $st.halt) {
                if ($zeile.Wait(400)) {
                    if ($null -eq $zeile.Result) { $st.ergebnis = 'weg'; return }
                    if ($zeile.Result -match '^neu (\d+) (\w+)' -and $Matches[2] -eq $daten.kennung -and [int]$Matches[1] -gt $daten.nummer) { $ruhe = [Diagnostics.Stopwatch]::StartNew() }
                    $zeile = $p.StandardOutput.ReadLineAsync(); continue
                }
                if ($ruhe -and $ruhe.Elapsed.TotalSeconds -gt 3) { $st.ergebnis = 'neu'; return }   # erst, wenn kurz nichts mehr kommt
                if (++$n % 12 -eq 0 -and @([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object { $_.Port -eq 5037 }).Count) { $st.ergebnis = 'belegt'; return }
            }
        } finally { try { $p.Kill() } catch { } }
        return
    }
    if ($modus -eq 'installieren') {
        $st.status = 'installieren'; $st.meldung = Adb "-s $nummer install -r `"$daten`"" 120000
        $st.ergebnis = if ($st.meldung -match '(?m)^Success') { 'fertig' } else { 'abgelehnt' }
        # Manche Handys installieren nichts per Kabel. Dann liegt die Datei zum Antippen bei den Downloads.
        if ($st.meldung -match 'USER_RESTRICTED|canceled by user') { $st.abgelegt = (Adb "-s $nummer push `"$daten`" /sdcard/Download/Real-Life-Menu.apk" 60000) -match '1 file pushed' }
        return
    }
    if ($modus -eq 'holen') {
        $st.status = 'holen'; $wo = [regex]::Match((Adb "-s $nummer shell pm path org.questleiste.handy" 15000), '(?m)^package:(/\S+\.apk)\s*$').Groups[1].Value
        if (-not $wo) { $st.ergebnis = 'abgelehnt'; return }
        [void][IO.Directory]::CreateDirectory((Split-Path $daten)); [IO.File]::Delete($daten)
        [void](Adb "-s $nummer pull $wo `"$daten`"" 120000); $st.ergebnis = if ([IO.File]::Exists($daten)) { 'fertig' } else { 'abgelehnt' }; return
    }
    if ($modus -eq 'schreiben') {
        $st.status = 'schreiben'; [void](Adb "-s $nummer shell -T `"content write --uri $quelle`"" 30000 $daten.json)
        # Angekommen ist es erst, wenn das Handy es genauso zurückgibt.
        foreach ($i in 1..12) {
            $dort = Adb "-s $nummer exec-out content read --uri $quelle" 15000 -nurAus
            if ($dort.Contains("`"abgeglichen`":`"$($daten.abgeglichen)`"")) { $st.ergebnis = 'fertig'; break }
            # Am Handy wurde inzwischen weitergearbeitet, dann nimmt es den älteren Stand zu Recht nicht an.
            if ($dort -match '"version":(\d+)' -and [int]$Matches[1] -gt $daten.version) { $st.ergebnis = 'neuer'; return }
            Start-Sleep -Milliseconds 400
        }
        if ($st.ergebnis -ne 'fertig') { $st.ergebnis = 'abgelehnt'; return }
        if ($daten.fotosHin.Count + $daten.fotosHer.Count) {
            $st.status = 'fotos'; $st.fotos = 'fehlt'; $ablage = '/data/local/tmp/questleiste-fotos.zip'; $paket = Join-Path $daten.fotoOrdner 'senden.zip'
            try {
                [void][IO.Directory]::CreateDirectory($daten.fotoOrdner); Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
                $fehlt = 0
                foreach ($n in $daten.fotosHer) {
                    $y = Rohdaten "-s $nummer exec-out content read --uri $($quelle.Replace('/daten', "/foto/$n"))" 30000; $e = $y.Length
                    # Anfang und Ende eines JPEG, sonst ist es abgerissen
                    if ($e -lt 100 -or $y[0] -ne 0xFF -or $y[1] -ne 0xD8 -or $y[$e - 2] -ne 0xFF -or $y[$e - 1] -ne 0xD9) { $fehlt++; continue }
                    $d = Join-Path $daten.fotoOrdner "$n.jpg"; [IO.File]::WriteAllBytes("$d.neu", $y); if ([IO.File]::Exists($d)) { [IO.File]::Delete($d) }; [IO.File]::Move("$d.neu", $d)
                }
                for ($i = 0; $i -lt $daten.fotosHin.Count; $i += 40) {
                    $teil = @($daten.fotosHin | Select-Object -Skip $i -First 40); [IO.File]::Delete($paket); $z = [IO.Compression.ZipFile]::Open($paket, 'Create')
                    try { foreach ($n in $teil) { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, (Join-Path $daten.fotoOrdner "$n.jpg"), $n, 'NoCompression') } } finally { $z.Dispose() }
                    [void](Adb "-s $nummer push `"$paket`" $ablage" 180000); [void](Adb "-s $nummer shell `"content write --uri $($quelle.Replace('/daten', '/fotos')) < $ablage`"" 120000)
                    $da = $false
                    foreach ($v in 1..20) {
                        $dort = [regex]::Match((Adb "-s $nummer exec-out content read --uri $quelle" 15000 -nurAus), '"fotos":\[([^\]]*)\]').Groups[1].Value
                        if (-not @($teil | Where-Object { -not $dort.Contains("`"$_`"") }).Count) { $da = $true; break }; Start-Sleep -Milliseconds 500
                    }
                    if (-not $da) { $fehlt++; break }
                }
                if (-not $fehlt) { $st.fotos = 'da' }
            } catch { } finally { try { [IO.File]::Delete($paket); [void](Adb "-s $nummer shell rm -f $ablage" 15000) } catch { } }
        }
        # Die Karte ist groß und geht nur hinüber, wenn das Handy eine andere hat.
        # Nie über die Eingabe von adb: Unter Windows bricht sie beim ersten Byte 26 ab. Deshalb als Datei ablegen, von dort lesen, wieder löschen.
        if ($daten.karte) {
            $st.status = 'karte'; $st.karte = 'fehlt'; $ablage = '/data/local/tmp/questleiste-karte.zip'
            try {
                [void](Adb "-s $nummer push `"$($daten.karte)`" $ablage" 180000); [void](Adb "-s $nummer shell `"content write --uri $($quelle.Replace('/daten', '/karte')) < $ablage`"" 120000)
                foreach ($i in 1..20) { if ((Adb "-s $nummer exec-out content read --uri $quelle" 15000 -nurAus).Contains("`"karte`":`"$($daten.kartenstand)`"")) { $st.karte = 'da'; break }; Start-Sleep -Milliseconds 500 }
            } catch { } finally { try { [void](Adb "-s $nummer shell rm -f $ablage" 15000) } catch { } }
        }
        return
    }
    $st.status = 'lesen'; $st.geraet = $nummer
    $app = Adb "-s $nummer exec-out content read --uri $quelle" 20000 -nurAus
    $st.app = if ($app.TrimStart().StartsWith('{')) { $app } else { '' }
    if ($st.app -match '"kalenderAn":true') { $st.kalender = ''; $st.termine = ''; $st.folgen = ''; $st.ergebnis = 'fertig'; return }   # den Kalender übernimmt die App selbst
    $st.kalender = Adb "-s $nummer shell `"content query --uri content://com.android.calendar/calendars --projection _id:calendar_displayName`"" 20000
    if ($st.kalender -match 'SecurityException|Error while accessing') { $st.ergebnis = 'gesperrt'; return }
    $st.belegt = Adb "-s $nummer shell `"content query --uri content://com.android.calendar/events --projection calendar_id:deleted`"" 40000
    $st.termine = ''; $st.folgen = ''
    foreach ($m in [regex]::Matches($st.kalender.Replace("`r", ''), '(?m)^Row: \d+ _id=(\d+), calendar_displayName=(.*)$')) {
        if ($m.Groups[2].Value.Trim() -notin $gewaehlt) { continue }
        $st.termine += (Adb "-s $nummer shell `"content query --uri content://com.android.calendar/events --projection $($spalten -join ':') --where calendar_id=$($m.Groups[1].Value)`"" 40000) + "`n"
    }
    if ($st.termine -match 'rrule=FREQ') {
        $jetzt = [DateTimeOffset]::Now
        $st.folgen = Adb "-s $nummer shell `"content query --uri content://com.android.calendar/instances/when/$($jetzt.AddDays(-1).ToUnixTimeMilliseconds())/$($jetzt.AddDays(400).ToUnixTimeMilliseconds()) --projection event_id:begin`"" 40000
    }
    $st.ergebnis = if ($st.termine -match '(?m)^Error while accessing|SecurityException') { 'gesperrt' } else { 'fertig' }
} catch { $st.fehler = $_.Exception.Message; $st.ergebnis = 'fehler' }
'@

function Start-Handy([switch]$vonHand) { Start-HandyLauf 'lesen' ([bool]$vonHand) $null }
function Start-HandyLauf([string]$modus, [bool]$vonHand, $daten) {
    if ($script:handyLauf) {
        # Mithören macht Platz: Der neue Lauf beginnt, sobald es beendet ist.
        if ($script:handyLauf.modus -eq 'horchen' -and $modus -ne 'horchen') { $script:handyDanach = @{ modus = $modus; vonHand = $vonHand; daten = $daten }; $script:handyLauf.st.halt = $true; if ($vonHand) { Set-HandyStatus (L 'Handy wird gesucht …') 'Leise' } }
        return
    }
    $adb = Get-AdbPfad; if (-not $adb) { return }
    $st = [hashtable]::Synchronized(@{ status = 'suchen'; ergebnis = '' })
    $ps = [powershell]::Create()
    [void]$ps.AddScript($script:HandyLesen).AddArgument($adb).AddArgument([string[]]@($script:einst.handyKalender)).AddArgument($(if ($vonHand) { 12 } else { 8 })).AddArgument([string[]]$script:HandySpalten).AddArgument($st).AddArgument($modus).AddArgument($daten)
    $script:handyLauf = @{ ps = $ps; st = $st; vonHand = $vonHand; modus = $modus; daten = $daten; zeigt = ''; lauf = $ps.BeginInvoke() }
    $script:handyZuletzt = Get-Date
    if ($vonHand -and $modus -ne 'schreiben') { Set-HandyStatus (L 'Handy wird gesucht …') 'Leise' }
    $handyuhr.Start()
}
# Solange das Handy angesteckt ist, hört die Leiste mit, ob in der App etwas gespeichert wird, und gleicht dann sofort ab.
# Die App schreibt dafür nur die Nummer ihres Standes ins Protokoll von Android. Braucht ein anderes Programm das Handy, lässt die Leiste es los.
function Start-HandyHorchen($lauf) {
    if (-not $script:einst.handy -or -not $script:handyApp -or $script:handyVersion.nr -lt 17 -or (Test-HandyBelegt)) { return }
    if ($lauf.modus -eq 'schreiben') { $script:handyNummer = [int]$lauf.daten.version + [int]($lauf.st.ergebnis -eq 'fertig') }
    Start-HandyLauf 'horchen' $false @{ kennung = $script:handyVersion.kennung.Substring(0, 6); nummer = [int]$script:handyNummer; gleich = $lauf.st.ergebnis -eq 'neuer' }
}
function Set-HandyStatus([string]$text, [string]$farbe) {
    $script:handyText = $text; $script:handyFarbe = $farbe
    if ($script:buch) { $bu.HandyStatus.Text = $text; Set-Farbe $bu.HandyStatus $farbe }
}
# Von Hand gestartet steht das Ergebnis in den Optionen, sonst als Meldung in der Leiste.
function Show-HandyErgebnis([string]$text, [string]$farbe, [bool]$auchLeiste) { Set-HandyStatus $text $farbe; if ($auchLeiste) { Show-Meldung $text $farbe } }

$handyuhr = New-Object Windows.Threading.DispatcherTimer
$handyuhr.Interval = [timespan]::FromMilliseconds(300)
$handyuhr.Add_Tick({
    $l = $script:handyLauf; if (-not $l) { $handyuhr.Stop(); return }
    $st = $l.st
    if ($st.status -ne $l.zeigt) {
        $l.zeigt = $st.status
        if ($st.status -eq 'erlauben') { Show-HandyErgebnis (L 'Tipp am Handy auf »Zulassen« und kreuz »Von diesem Computer immer zulassen« an.') 'Akzent' (-not $l.vonHand) }
        elseif ($st.status -eq 'installieren') { Set-HandyStatus (L 'App wird installiert. Bestätige es am Handy, falls es fragt …') 'Leise' }
        elseif ($st.status -eq 'fotos') { Set-HandyStatus (L 'Fotos werden übertragen …') 'Leise' }
        elseif ($st.status -eq 'karte') { Set-HandyStatus (L 'Karte wird übertragen …') 'Leise' }
        elseif ($st.status -eq 'holen') { Set-HandyStatus (L 'Neue Version wird vom Handy geholt …') 'Leise' }
        elseif ($st.status -in 'lesen', 'schreiben') { Set-HandyStatus (L 'Handy wird abgeglichen …') 'Leise' }
    }
    if (-not $l.lauf.IsCompleted) { return }
    $handyuhr.Stop(); $script:handyLauf = $null
    try { [void]$l.ps.EndInvoke($l.lauf) } catch { }; $l.ps.Dispose()
    if ($l.modus -eq 'horchen') {
        $d = $script:handyDanach; $script:handyDanach = $null
        if ($d) { Start-HandyLauf $d.modus $d.vonHand $d.daten } elseif ($st.ergebnis -eq 'neu') { Start-Handy }
        if (-not $script:handyLauf) { Stop-HandyDienst }; return
    }
    try { Complete-Handy $st $l } catch { Show-HandyErgebnis (L "Handy nicht abgeglichen: {0}" $_.Exception.Message) 'Fehler' (-not $l.vonHand) }
    if ($script:handyNochmal -and -not $script:handyLauf) { $script:handyNochmal = $false; Start-Handy }   # inzwischen fertige Bilder
    if (-not $script:handyLauf -and $st.ergebnis -in 'fertig', 'abgelehnt', 'neuer') { Start-HandyHorchen $l }
    # Der Dienst bleibt an, solange es weitergeht. Ständiges Beenden und Starten lässt manche Handys auf »offline« hängen.
    if (-not $script:handyLauf) { Stop-HandyDienst }
})
# Nur ein Programm auf einmal bekommt die Verbindung. Andere benutzen adb am üblichen Anschluss 5037.
function Test-HandyBelegt { [bool]@([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object Port -eq 5037).Count }
function Complete-Handy($st, $lauf) {
    $vonHand = $lauf.vonHand
    switch ($st.ergebnis) {
        'keins' { if ($vonHand -and (Test-HandyBelegt)) { Set-HandyStatus (L 'Ein anderes Programm benutzt das Handy gerade, zum Beispiel ASUS GlideX oder Android Studio. Beende es und versuch es nochmal.') 'Fehler' } elseif ($vonHand) { Set-HandyStatus (L 'Kein Handy gefunden. Ist es entsperrt, per Kabel verbunden und das USB-Debugging an?') 'Fehler' }; return }
        'offline' { Show-HandyErgebnis (L 'Dein Handy steckt, antwortet aber nicht. Schalte dort in den Entwickleroptionen »USB-Debugging« aus und wieder ein.') 'Fehler' (-not $vonHand); return }
        'verweigert' { Show-HandyErgebnis (L 'Das Handy hat den Zugriff nicht erlaubt.') 'Fehler' (-not $vonHand); return }
        'gesperrt' { Show-HandyErgebnis (L 'Dieses Handy gibt seinen Kalender nicht frei.') 'Fehler' (-not $vonHand); return }
        { $_ -in 'fertig', 'abgelehnt', 'neuer' } { }
        default { throw $(if ($st.fehler -and $st.fehler -ne 'zeit') { $st.fehler } else { (L 'Zeit abgelaufen') }) }
    }
    if ($lauf.modus -eq 'schreiben') { Complete-HandyApp $st $lauf.daten $vonHand; return }
    if ($lauf.modus -eq 'installieren') { Complete-HandyInstallation $st $vonHand; return }
    if ($lauf.modus -eq 'holen') { Complete-Version $st; return }
    $script:handyApp = [bool]$st.app
    # Apps vor Version 1.2 nennen ihre Version noch nicht.
    if ($st.app) { $j = ConvertFrom-Json $st.app; $script:handyVersion = [pscustomobject]@{ kennung = [string]$j.kennung; nr = [int]$j.app.nr; name = [string]$j.app.name }; Sync-HandyApp $st.app $vonHand } else { $script:handyVersion = $null }
    # Übernimmt die App den Kalender schon selbst, wird hier nicht doppelt gefragt.
    if ($st.app -and (ConvertFrom-Json $st.app).quellen.kalenderAn) { return }
    if (-not $st.kalender) { return }
    # Nur Kalender mit Terminen stehen zur Wahl, leere und die internen von Android bewirken nichts.
    $belegt = @([regex]::Matches([string]$st.belegt, 'calendar_id=(\d+), deleted=0') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
    $namen = @(ConvertFrom-HandyZeilen $st.kalender @('_id', 'calendar_displayName') | Where-Object { $_._id -in $belegt } | ForEach-Object { $_.calendar_displayName.Trim() } | Where-Object { $_ } | Sort-Object -Unique)
    $gemerkt = Read-HandyStand; $gemerkt.kalender = $namen; Save-HandyStand $gemerkt
    if ($script:buch) { Update-HandyOptionen }
    if (-not @($namen | Where-Object { $_ -in $script:einst.handyKalender }).Count) { if ($st.app) { return }; Show-HandyErgebnis (L 'Verbunden. Bring in den Optionen die App aufs Handy oder wähl Kalender aus.') 'Akzent' (-not $vonHand); return }
    $folgen = @(ConvertFrom-HandyZeilen $st.folgen @('event_id', 'begin'))
    $eintraege = @(ConvertTo-HandyEintraege @(ConvertFrom-HandyZeilen $st.termine $script:HandySpalten) $folgen (Get-HandyKennung $st.geraet) (Get-Date).Date)
    $neues = @(Get-HandyNeues $eintraege $gemerkt.eintraege @(Get-Quests) @(Get-Glossar))
    if (-not $neues.Count) { if ($st.app) { return }; Set-HandyStatus (L 'Alles schon übernommen, nichts Neues am Handy.') 'Fertig'; return }
    Set-HandyStatus (L "Neu am Handy: {0}" $neues.Count) 'Akzent'
    Show-HandyListe $neues
}
# Die Seriennummer selbst wird nicht gespeichert.
function Get-HandyKennung([string]$nummer) {
    $h = [Security.Cryptography.SHA256]::Create(); try { [BitConverter]::ToString($h.ComputeHash([Text.Encoding]::UTF8.GetBytes($nummer)), 0, 4).Replace('-', '').ToLower() } finally { $h.Dispose() }
}

# --- Bestätigungsliste ---
$script:HandyXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Vom Handy übernehmen" Width="560" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True" ShowInTaskbar="False"
        Background="Transparent" ResizeMode="NoResize" WindowStartupLocation="CenterScreen" FontFamily="Segoe UI" FontSize="14"
        Foreground="{DynamicResource Schrift}" UseLayoutRounding="True">
  RESSOURCEN
  </Window.Resources>
  <Border Background="{DynamicResource HinterFest}" BorderBrush="{DynamicResource Akzent}" BorderThickness="1" CornerRadius="8">
    <StackPanel Margin="22,18,22,20">
      <TextBlock Text="Vom Handy übernehmen" FontFamily="{DynamicResource Zier}" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}"/>
      <TextBlock Text="Angehakte Einträge werden übernommen. Was du abwählst, wird erst wieder angeboten, wenn du es am Handy änderst." FontSize="12.5" Foreground="{DynamicResource Leise}" TextWrapping="Wrap" Margin="0,6,0,8"/>
      <ScrollViewer VerticalScrollBarVisibility="Auto" MaxHeight="430"><StackPanel x:Name="Zeilen" Margin="0,0,8,0"/></ScrollViewer>
      <TextBlock x:Name="Fehler" Foreground="{DynamicResource Fehler}" FontSize="12.5" TextWrapping="Wrap" Margin="0,8,0,0"/>
      <DockPanel Margin="0,8,0,0" LastChildFill="False">
        <Button x:Name="Alle" DockPanel.Dock="Left" Style="{StaticResource Flach}" Content="Alle an- oder abwählen"/>
        <Button x:Name="Uebernehmen" DockPanel.Dock="Right" Style="{StaticResource Flach}" Content="Übernehmen" Margin="0"/>
        <Button x:Name="Spaeter" DockPanel.Dock="Right" Style="{StaticResource Flach}" Content="Später" IsCancel="True"/>
      </DockPanel>
    </StackPanel>
  </Border>
</Window>
'@
function Get-HandyBereich($r) { if ($r.eintrag.art -eq 'glossar') { 'Glossar' } elseif (Test-Termin $r.eintrag.stand) { 'Termine' } else { 'Aufgaben' } }
function Get-HandyZeile($r) {
    $s = $r.eintrag.stand
    $t = if ($r.eintrag.art -eq 'glossar') { @((Get-Anzeige $s.kategorie), $s.ort, ($s.text -split "`r`n")[0]) }
    else { @("$((ConvertFrom-Tag $r.eintrag.datum).ToString((L 'ddd, d. MMM yyyy'), $script:Kultur)) $($s.zeit)".Trim(), $(if ($s.wiederholung) { Get-WiederholText $s }), $s.ort) }
    (@($t | Where-Object { $_ }) -join ' · ')
}
function Show-HandyListe($neues) {
    if ($script:hd) { $script:hd.fenster.Close() }
    $stile = [regex]::Match($script:BuchXaml, '(?s)<Window\.Resources>.*?(?=</Window\.Resources>)').Value
    $dialog = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml](Convert-Xaml $script:HandyXaml).Replace('RESSOURCEN', $stile))))
    $dialog.Resources.MergedDictionaries.Add($script:farben)
    $script:hd = @{ fenster = $dialog; zeilen = @($neues); haken = New-Object 'System.Collections.Generic.List[object]'; Fehler = $dialog.FindName('Fehler') }
    $ziel = $dialog.FindName('Zeilen')
    foreach ($bereich in 'Termine', 'Aufgaben', 'Glossar') {
        $teil = @($neues | Where-Object { (Get-HandyBereich $_) -eq $bereich } | Sort-Object { $_.eintrag.datum }, { $_.eintrag.stand.zeit }, { $_.eintrag.stand.titel })
        if (-not $teil.Count) { continue }
        $k = New-Text (L $bereich) 'Leise' 12.5; $k.FontWeight = 'SemiBold'; $k.Margin = '0,8,0,2'; [void]$ziel.Children.Add($k)
        foreach ($r in $teil) {
            $z = New-Object Windows.Controls.DockPanel
            $c = New-Object Windows.Controls.CheckBox; $c.Style = $fenster.FindResource('Quest'); $c.Tag = $r; $c.IsChecked = $r.an
            [Windows.Automation.AutomationProperties]::SetName($c, $r.eintrag.stand.titel)
            $c.Add_Checked({ $this.Tag.an = $true }); $c.Add_Unchecked({ $this.Tag.an = $false }); $script:hd.haken.Add($c); [void]$z.Children.Add($c)
            $s = New-Object Windows.Controls.StackPanel; $s.Margin = '4,5,0,6'
            [void]$s.Children.Add((New-Text $r.eintrag.stand.titel 'Schrift'))
            $d = Get-HandyZeile $r; if ($d) { [void]$s.Children.Add((New-Text $d 'Leise' 12.5)) }
            if ($r.hinweis) { [void]$s.Children.Add((New-Text $r.hinweis 'Akzent' 12.5)) }
            [void]$z.Children.Add($s); [void]$ziel.Children.Add($z)
        }
    }
    $dialog.FindName('Alle').Add_Click({ $an = [bool]@($script:hd.zeilen | Where-Object { -not $_.an }).Count; foreach ($c in $script:hd.haken) { $c.IsChecked = $an; $c.Tag.an = $an } })
    $dialog.FindName('Spaeter').Add_Click({ $script:hd.fenster.Close() })
    $dialog.FindName('Uebernehmen').Add_Click({
        Save-Eintrag
        try { $z = Save-HandyAuswahl $script:hd.zeilen } catch { $script:hd.Fehler.Text = $_.Exception.Message; return }
        $script:hd.fenster.Close()
        $script:buchStand = ''; Update-Leiste
        if ($z.quests + $z.glossar) {
            Show-HandyErgebnis (L "Vom Handy übernommen: Quests {0}, Glossar {1}" $z.quests $z.glossar) 'Fertig' $true; $ui.Rueck.Visibility = 'Visible'
            if ($script:handyApp) { Start-Handy }   # damit das Neue auch in der App steht
        } else { Set-HandyStatus (L 'Nichts übernommen.') 'Leise' }
    })
    $dialog.Add_Closed({ $script:hd = $null })
    $dialog.Add_MouseLeftButtonDown({ $script:hd.fenster.DragMove() })
    $dialog.Owner = $fenster
    $dialog.Show()
}

# --- Programm von Google laden ---
function Start-HandyLaden {
    if ($script:handyLaden) { return }
    [void][IO.Directory]::CreateDirectory($script:HandyOrdner)
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $zip = Join-Path $script:HandyOrdner 'laden.zip'; $netz = New-Object Net.WebClient
    $script:handyLaden = @{ zip = $zip; netz = $netz; lauf = $netz.DownloadFileTaskAsync('https://dl.google.com/android/repository/platform-tools-latest-windows.zip', $zip) }
    Set-HandyStatus (L 'Programm wird geladen …') 'Leise'; $ladeuhr.Start()
}
$ladeuhr = New-Object Windows.Threading.DispatcherTimer
$ladeuhr.Interval = [timespan]::FromMilliseconds(300)
$ladeuhr.Add_Tick({
    $l = $script:handyLaden; if ($l -and -not $l.lauf.IsCompleted) { return }
    $ladeuhr.Stop(); if (-not $l) { return }
    $script:handyLaden = $null; $l.netz.Dispose()
    try {
        if ($l.lauf.IsFaulted) { throw $l.lauf.Exception.GetBaseException().Message }
        Expand-HandyProgramm $l.zip
        Update-HandyOptionen; Start-Handy -vonHand
    } catch { Set-HandyStatus (L "Programm nicht geladen: {0}" $_.Exception.Message) 'Fehler' }
})
# Behält nur, was gebraucht wird, und nur mit gültiger Unterschrift von Google.
function Expand-HandyProgramm([string]$zip) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $a = [IO.Compression.ZipFile]::OpenRead($zip); $dateien = @()
    try {
        foreach ($n in 'AdbWinApi.dll', 'AdbWinUsbApi.dll', 'NOTICE.txt', 'adb.exe') {
            $e = $a.GetEntry("platform-tools/$n"); if (-not $e) { throw (L 'Die Datei ist unvollständig.') }
            $ziel = Join-Path $script:HandyOrdner "neu_$n"; [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $ziel, $true); $dateien += $n
        }
    } finally { $a.Dispose(); [IO.File]::Delete($zip) }
    foreach ($n in $dateien) {
        if ($n -notmatch '\.(exe|dll)$') { continue }
        $s = Get-AuthenticodeSignature -LiteralPath (Join-Path $script:HandyOrdner "neu_$n")
        if ($s.Status -ne 'Valid' -or $s.SignerCertificate.Subject -notmatch '(^|, )O=Google LLC(,|$)') {
            foreach ($x in $dateien) { [IO.File]::Delete((Join-Path $script:HandyOrdner "neu_$x")) }
            throw (L 'Die Unterschrift von Google fehlt oder ist ungültig.')
        }
    }
    foreach ($n in $dateien) { Move-Item -LiteralPath (Join-Path $script:HandyOrdner "neu_$n") (Join-Path $script:HandyOrdner $n) -Force }
}

function Complete-HandyInstallation($st, [bool]$vonHand) {
    if ($st.ergebnis -eq 'fertig') { $script:handyApp = $true; Update-HandyOptionen; Show-HandyErgebnis (L 'Version {0} der App ist auf dem Handy.' (Get-ProgrammVersion).name) 'Fertig' (-not $vonHand); Start-Handy; return }
    Show-HandyErgebnis $(if ($st.abgelegt) { (L 'Dein Handy installiert nichts per Kabel. Version {0} der App liegt dort jetzt bei den Downloads: Tipp auf Real-Life-Menu.apk, um sie zu installieren.' (Get-ProgrammVersion).name) }
        elseif ($st.meldung -match 'USER_RESTRICTED|canceled by user') { (L 'Das Handy hat die Installation abgelehnt. Bei Xiaomi zuerst in den Entwickleroptionen »Installieren über USB« erlauben.') }
        elseif ($st.meldung -match 'UPDATE_INCOMPATIBLE') { (L 'Auf dem Handy ist die App mit einer anderen Unterschrift. Gleich sie erst ab und lösch sie dann am Handy.') }
        else { (L "App nicht installiert: {0}" $(if ($st.meldung -match 'INSTALL_\w+') { $Matches[0] } else { @($st.meldung -split '\r?\n' | Where-Object { $_.Trim() })[-1] })) }) $(if ($st.abgelegt) { 'Akzent' } else { 'Fehler' }) (-not $vonHand)
}

function Stop-HandyDienst([switch]$warten) {
    try { $psi = New-Object Diagnostics.ProcessStartInfo (Get-AdbPfad), '-P 5038 kill-server'; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $x = [Diagnostics.Process]::Start($psi); if ($warten) { [void]$x.WaitForExit(3000) } } catch { }
}
# Beim Schließen: laufendes Lesen abbrechen, den Dienst von Google nicht zurücklassen
function Stop-Handy {
    $handyuhr.Stop(); $ladeuhr.Stop(); if ($script:handyLaden) { $script:handyLaden.netz.CancelAsync() }
    if (-not $script:handyLauf) { return }
    $script:handyLauf = $null; Stop-HandyDienst -warten
}

# --- Optionen ---
function Update-HandyOptionen {
    if (-not $script:buch) { return }
    $an = [bool]$script:einst.handy; $da = [bool](Get-AdbPfad)
    $bu.HandyAn.Content = if ($an) { (L 'Verbindung mit dem Handy ausschalten') } else { (L 'Verbindung mit dem Handy einschalten') }
    $bu.HandyKalenderInfo.Text = (L 'Kalender auf dem Handy: Termine mit Uhrzeit werden Termine, ganztägige werden Aufgaben. Beginnt der Titel mit »{0}« oder »{1}«, kommt er ins Glossar. Am Kalender selbst ändert sich nichts.' (L 'Person:') (L 'Ort:'))
    $bu.HandyAppFeld.Visibility = if ($da -and (Test-Path -LiteralPath $script:HandyApk)) { 'Visible' } else { 'Collapsed' }
    $bu.HandyApp.Content = if ($script:handyApp) { (L 'App auf dem Handy aktualisieren') } else { (L 'App aufs Handy bringen') }
    $bu.HandyNeu.Visibility = if ($script:handyNeuer) { 'Visible' } else { 'Collapsed' }
    $bu.HandyFeld.Visibility = if ($an) { 'Visible' } else { 'Collapsed' }
    $bu.HandyLadenFeld.Visibility = if ($da) { 'Collapsed' } else { 'Visible' }; $bu.HandyLesen.Visibility = if ($da) { 'Visible' } else { 'Collapsed' }
    $bu.HandyStatus.Text = $script:handyText; Set-Farbe $bu.HandyStatus $script:handyFarbe
    $namen = @((Read-HandyStand).kalender)
    $bu.HandyKalender.Children.Clear(); $bu.HandyWahl.Visibility = if ($da -and $namen.Count) { 'Visible' } else { 'Collapsed' }
    foreach ($n in $namen) {
        $k = New-FlachKnopf $n $n {
            $w = @($script:einst.handyKalender); $script:einst.handyKalender = [string[]]@(if ($this.Tag -in $w) { $w | Where-Object { $_ -ne $this.Tag } } else { $w + $this.Tag })
            Save-Einstellungen; Update-HandyOptionen
        }
        $gewaehlt = $n -in $script:einst.handyKalender; Set-Rahmen $k $gewaehlt
        [Windows.Automation.AutomationProperties]::SetName($k, $(if ($gewaehlt) { $n + (L ', gewählt') } else { $n }))
        [void]$bu.HandyKalender.Children.Add($k)
    }
}
function Register-HandyKlicks {
    $bu.HandyAn.Add_Click({
        $script:einst.handy = -not $script:einst.handy; Save-Einstellungen; Set-HandyStatus '' 'Leise'; Update-HandyOptionen; Register-Handy
        if (-not $script:einst.handy -and $script:handyLauf.modus -eq 'horchen') { $script:handyLauf.st.halt = $true }
        if ($script:einst.handy) { Start-Handy -vonHand }
    })
    $bu.HandyLaden.Add_Click({ Start-HandyLaden })
    $bu.HandyBedingungen.Add_Click({ Start-Process 'https://developer.android.com/studio/releases/platform-tools' })
    $bu.HandyApp.Add_Click({ Start-HandyLauf 'installieren' $true $script:HandyApk })
    $bu.HandyNeu.Add_Click({ Start-HandyLauf 'holen' $true (Join-Path $script:NeuOrdner 'Questleiste.apk') })
    $bu.HandyLesen.Add_Click({ Start-Handy -vonHand })
}

# --- Anstecken bemerken ---
# Windows meldet jede Geräteänderung, das Uhrwerk der Leiste sieht alle zwei Sekunden nach.
function Register-Handy {
    $da = [bool](Get-EventSubscriber -SourceIdentifier 'QuestHandy' -ErrorAction SilentlyContinue)
    if ($script:einst.handy -and -not $da) { try { Register-CimIndicationEvent -ClassName Win32_DeviceChangeEvent -SourceIdentifier 'QuestHandy' | Out-Null } catch { } }
    elseif (-not $script:einst.handy -and $da) { Unregister-Event -SourceIdentifier 'QuestHandy' }
}
function Test-Handy {
    if (-not $script:einst.handy) { return }
    $neu = @(Get-Event -SourceIdentifier 'QuestHandy' -ErrorAction SilentlyContinue); if (-not $neu.Count) { return }
    if ($script:handyFragt) { return }
    if ($script:handyLauf -or $script:hd -or ((Get-Date) - $script:handyZuletzt).TotalSeconds -lt 10) { if ($script:handyLauf -or $script:hd) { $neu | Remove-Event }; return }
    $neu | Remove-Event; Start-Handy
}
