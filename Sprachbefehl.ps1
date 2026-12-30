# Versteht gesprochene und getippte Befehle mit Claude (über das installierte Claude Code und dessen Anmeldung).
# Claude bekommt keine Werkzeuge und liefert nur eine Liste von Aktionen. Ausgeführt werden sie hier.

$script:befehlLauf = $null
$script:befehlSchlange = New-Object System.Collections.Queue
$script:letzterBefehl = ''
$script:rueck = $null          # Stand vor dem letzten Befehl

$script:BefehlSchema = '{"type":"object","properties":{"aktionen":{"type":"array","items":{"type":"object","properties":{"art":{"type":"string","enum":["quest_neu","quest_aendern","quest_fertig","quest_offen","quest_loeschen","glossar_neu","glossar_aendern","glossar_loeschen","kategorie","gegessen","nicht_gegessen","verfolgen","startort","zeige","design","rueckgaengig"]},"id":{"type":"string"},"titel":{"type":"string"},"datum":{"type":"string"},"zeit":{"type":"string"},"ort":{"type":"string"},"wer":{"type":"string"},"felder":{"type":"array","items":{"type":"object","properties":{"frage":{"type":"string"},"wert":{"type":"string"}},"required":["frage","wert"]}},"frage":{"type":"string"},"text":{"type":"string"},"text_dazu":{"type":"string"},"kategorie":{"type":"string"},"bonus":{"type":"boolean"},"verfolgen":{"type":"boolean"},"wiederholung":{"type":"string","enum":["taeglich","werktags","woechentlich","monatlich","jaehrlich","nachErledigung","-"]},"abstand":{"type":"integer"},"bis":{"type":"string"},"seite":{"type":"string","enum":["quests","kalender","glossar","chronik","gourmet","optionen","leiste"]},"design":{"type":"string","enum":[DESIGNS]},"muster":{"type":"string","enum":[MUSTER]}},"required":["art"]}},"antwort":{"type":"string"}},"required":["aktionen","antwort"]}'

function Get-ClaudePfad {
    $c = Get-Command claude.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { return $c.Source }
    foreach ($p in "$HOME\.local\bin\claude.exe", "$env:LOCALAPPDATA\Microsoft\WinGet\Links\claude.exe") { if (Test-Path -LiteralPath $p) { return $p } }
}

# Startet eine Anfrage an die KI. Alle Anfragen der App laufen hier durch.
function Start-KiLauf([string]$regelDatei, [string]$schema, [string]$eingabe) {
    $exe = Get-ClaudePfad
    if (-not $exe) { throw 'Claude Code ist nicht installiert.' }
    $psi = New-Object Diagnostics.ProcessStartInfo $exe
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.WorkingDirectory = [IO.Path]::GetTempPath()
    $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = $script:Utf8; $psi.StandardErrorEncoding = $script:Utf8
    $psi.Arguments = '-p --safe-mode --model sonnet --tools "" --strict-mcp-config --no-session-persistence --output-format json' +
        " --system-prompt-file `"$regelDatei`" --json-schema `"$($schema.Replace('"', '\"'))`""
    $bytes = $script:Utf8.GetBytes($eingabe)
    $p = [Diagnostics.Process]::Start($psi)
    $lauf = @{ prozess = $p; aus = $p.StandardOutput.ReadToEndAsync(); fehler = $p.StandardError.ReadToEndAsync() }
    try { $p.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length); $p.StandardInput.Close() } catch { Close-KiLauf $lauf; throw }
    $lauf
}
function Read-KiAntwort([string]$json) {
    $r = ConvertFrom-Json $json
    if ($r.is_error) { throw [string]$r.result }
    if ($r.structured_output) { $r.structured_output } else { ConvertFrom-Json $r.result }
}
function Close-KiLauf($lauf) {
    try { if (-not $lauf.prozess.HasExited) { $lauf.prozess.Kill() } } catch { }
    $lauf.prozess.Dispose()
}

function Get-GourmetKontext {
    $saison = @(Get-Saison (Get-Kalender (Get-Region)) $script:heute.Month); $gegessen = @(Get-MonatGegessen @(Get-Gegessen) $script:heute)
    "frisch: $(($saison | Where-Object art -eq 'frisch' | ForEach-Object name) -join ', '); Lager: $(($saison | Where-Object art -eq 'lager' | ForEach-Object name) -join ', '); diesen Monat gegessen: $($gegessen -join ', ')"
}
function Get-BefehlsText([string]$befehl) {
    $jetzt = Get-Date
    $tage = foreach ($i in 0..14) { $jetzt.AddDays($i).ToString('dddd yyyy-MM-dd', $script:De) }
    $grenze = ConvertTo-Tag $jetzt.AddDays(-14)
    $kurz = { param($t) $t = [string]$t; if ($t.Length -gt 300) { $t.Substring(0, 300) + ' …' } else { $t } }
    $quests = @(foreach ($q in @(Get-Quests)) {
        $getan = @(@($q.erledigtTage) + $q.erledigtAm | Where-Object { $_ -and [string]::CompareOrdinal($_, $grenze) -ge 0 } | Sort-Object -Unique)
        if (($q.erledigtAm -or $q.beendet) -and -not $getan.Count) { continue }
        $e = [ordered]@{ id = $q.id; titel = $q.titel }
        foreach ($f in 'datum', 'zeit', 'ort', 'wer', 'wiederholung', 'abstand', 'bis', 'erledigtAm') { if ($q.$f) { $e[$f] = $q.$f } }
        if (@(Get-AngabenNamen $q).Count) { $e.felder = $q.angaben }
        if ($getan.Count) { $e.erledigtAnTagen = $getan }
        if ($q.beendet) { $e.geloescht = $true }
        if ($q.bonus) { $e.bonus = $true }
        if ($q.notiz) { $e.text = & $kurz $q.notiz }
        [pscustomobject]$e
    })
    # Adressen besonderer Orte bleiben hier, Claude erfährt nur, dass es sie gibt.
    $glossar = @(foreach ($g in @(Get-Glossar)) { [pscustomobject]@{ id = $g.id; titel = $g.titel; kategorie = $g.kategorie; adresse = $(if ($g.ort) { 'hinterlegt' } else { '' }); text = (& $kurz $g.text) } })
    $kl = @(Get-Kategorien)
    $kategorien = @(foreach ($n in (Get-KategorieNamen $glossar $kl)) { [pscustomobject]@{ kategorie = $n; feld = Get-Frage $n $kl } })
    @"
JETZT: $($jetzt.ToString('dddd, yyyy-MM-dd HH:mm', $script:De))
TAGE: $($tage -join ', ')
ANGEZEIGTER TAG: $(ConvertTo-Tag $script:tag)
QUESTS: $(ConvertTo-Json -InputObject $quests -Compress)
GLOSSAR: $(ConvertTo-Json -InputObject $glossar -Compress)
KATEGORIEN: $(ConvertTo-Json -InputObject $kategorien -Compress)
GOURMET-EVENT: $(Get-GourmetKontext)
WETTER AM STARTORT: $(Get-WetterKontext)
LETZTER BEFEHL: $(if ($script:letzterBefehl) { $script:letzterBefehl } else { 'keiner' })

BEFEHL: $befehl
"@
}

function Start-Befehl([string]$befehl) {
    if ($script:befehlLauf) { $script:befehlSchlange.Enqueue($befehl); return }
    try {
        $liste = { param($werte) ($werte | ForEach-Object { "`"$_`"" }) -join ',' }
        $schema = $script:BefehlSchema.Replace('DESIGNS', (& $liste $script:Designs.Keys)).Replace('MUSTER', (& $liste $script:Muster))
        $script:befehlLauf = (Start-KiLauf (Join-Path $PSScriptRoot 'sprachbefehl.txt') $schema (Get-BefehlsText $befehl)) + @{ befehl = $befehl; ende = (Get-Date).AddSeconds(60) }
        Show-Meldung "Ich überlege: »$(Get-ErsteZeile $befehl)«" 'Leise'
        $befehlsuhr.Start()
    } catch {
        if ($script:befehlLauf) { Stop-Befehl }
        Use-Notloesung $befehl $_.Exception.Message
    }
}

function Stop-Befehl {
    $befehlsuhr.Stop()
    if ($script:befehlLauf) { Close-KiLauf $script:befehlLauf }
    $script:befehlLauf = $null
}

# Ohne Claude: einfache Einträge versteht die Satzerkennung, echte Befehle werden nicht geraten.
function Use-Notloesung([string]$befehl, [string]$grund) {
    if ($befehl -match '(?i)\b(trag|eintragen|schreib|lösch|entfern|verschieb|änder|zeig|öffne|notier|notizbuch|glossar|mach|hak|setz|verfolg|leg|füg|stell)') {
        if (-not $ui.Eingabe.Text) { $ui.Eingabe.Text = $befehl; Set-Mikro $false }
        Show-Meldung "Claude ist gerade nicht erreichbar, es wurde nichts geändert. ($grund)"
        return
    }
    $neu = @{ n = @() }
    Invoke-Aktion {
        $neu.n = @(ConvertFrom-Freitext $befehl $script:tag)
        Edit-Quests { param($l) foreach ($x in $neu.n) { $l.Add($x) } }
    }
    if ($neu.n) { Show-Meldung "Ohne Claude eingetragen: $(($neu.n | ForEach-Object titel) -join ', ')" 'Fertig' }
}

$befehlsuhr = New-Object Windows.Threading.DispatcherTimer
$befehlsuhr.Interval = [timespan]::FromMilliseconds(200)
$befehlsuhr.Add_Tick({
    $lauf = $script:befehlLauf
    if (-not $lauf) { $befehlsuhr.Stop(); return }
    $grund = ''; $antwort = $null
    if ($lauf.prozess.HasExited -and $lauf.aus.IsCompleted) {
        try {
            $antwort = Read-KiAntwort $lauf.aus.Result
            if ($null -eq $antwort.aktionen) { throw 'Unklare Antwort' }
        } catch { $antwort = $null; $grund = Get-ErsteZeile "$($_.Exception.Message)" }
    } elseif ((Get-Date) -gt $lauf.ende) { $grund = 'Zeit abgelaufen' }
    else { return }
    Stop-Befehl
    if ($antwort) { Invoke-Antwort $antwort $lauf.befehl } else { Use-Notloesung $lauf.befehl $grund }
    if ($script:befehlSchlange.Count) { Start-Befehl $script:befehlSchlange.Dequeue() }
})

function Get-AktionsDatum($wert) {
    $w = [string]$wert
    if ($w -notmatch '^\d{4}-\d\d-\d\d') { throw "Den Tag '$w' habe ich nicht verstanden." }
    try { ConvertTo-Tag (ConvertFrom-Tag $w.Substring(0, 10)) } catch { throw "Den Tag '$w' gibt es nicht." }
}
function Get-AktionsZeit($wert) {
    if ([string]$wert -notmatch '^([01]?\d|2[0-3]):([0-5]\d)') { throw "Die Uhrzeit '$wert' habe ich nicht verstanden." }
    '{0:00}:{1}' -f [int]$Matches[1], $Matches[2]
}
function Get-TagText($q) {
    if (-not $q.datum) { return 'im Notizbuch' }
    "$((ConvertFrom-Tag $q.datum).ToString('ddd, d. MMM', $script:De)) $($q.zeit)".Trim() + $(if ($q.wiederholung) { ", $(Get-WiederholText $q)" })
}

# Übernimmt die genannten Felder. Leeres heißt "nicht genannt", "-" leert ein Feld.
function Set-QuestFelder($q, $a, $gl, $kl) {
    foreach ($f in @($a.felder | Where-Object { $_.frage })) { Set-Feldwert $q (Find-Feld $f.frage $gl $kl).schluessel $(if ($f.wert -eq '-') { '' } else { $f.wert }) }
    if ($a.titel -and $a.titel -ne '-') { $q.titel = [string]$a.titel }
    if ($a.datum -eq '-') { $q.datum = ''; $q.zeit = ''; $q.wiederholung = ''; $q.bis = ''; $a = $a | Select-Object * -ExcludeProperty wiederholung } elseif ($a.datum) { $q.datum = Get-AktionsDatum $a.datum }
    if ($a.zeit -eq '-') { $q.zeit = '' } elseif ($a.zeit) { $q.zeit = Get-AktionsZeit $a.zeit }
    if ($a.bis -eq '-') { $q.bis = '' } elseif ($a.bis) { $q.bis = Get-AktionsDatum $a.bis }
    if ($a.wer -and -not $q.PSObject.Properties['wer']) { $q | Add-Member wer '' }
    foreach ($f in @('ort', 'ort'), @('wer', 'wer'), @('text', 'notiz')) {
        $w = [string]$a.($f[0]); if ($w -eq '-') { $q.($f[1]) = '' } elseif ($w) { $q.($f[1]) = $w }
    }
    # Datum steht schon fest, die Wiederholung rechnet damit. Ein genannter Tag gilt auch nach dem Umstellen.
    if ($a.wiederholung -or ($a.abstand -and $q.wiederholung)) {
        Set-Wiederholung $q $(if ($a.wiederholung -eq '-') { '' } elseif ($a.wiederholung) { $a.wiederholung } else { $q.wiederholung }) ([int]$a.abstand) $(if ($a.datum) { $q.datum })
    }
    if ($a.text_dazu) { $q.notiz = "$($q.notiz)`r`n$($a.text_dazu)".Trim() }
    if ($null -ne $a.bonus) { $q | Add-Member bonus ([bool]$a.bonus) -Force }
    if (-not $q.datum) { $q.zeit = '' }
}
function Set-GlossarFelder($g, $a, $ql, $gl, $kl) {
    $alt = $g.titel
    if ($a.titel -and $a.titel -ne '-') { $g.titel = [string]$a.titel }
    Rename-Bezug $ql $g $alt
    if ($a.kategorie -and $a.kategorie -ne '-') { Set-EintragKategorie $ql $gl $kl $g ([string]$a.kategorie) }
    if ($a.ort) {
        $adresse = switch -CaseSensitive ([string]$a.ort) { '-' { '' } 'STARTORT' { if (-not $script:einst.startort) { throw 'Dafür brauche ich erst einen Startort.' }; $script:einst.startort } default { $_ } }
        $g | Add-Member ort $adresse -Force
        if ($adresse -and $g.kategorie -eq 'Allgemein') { $g.kategorie = 'Besondere Orte' }
    }
    if ($a.text -eq '-') { $g.text = '' } elseif ($a.text) { $g.text = [string]$a.text }
    if ($a.text_dazu) { $g.text = "$($g.text)`r`n$($a.text_dazu)".Trim() }
}

function Invoke-Antwort($antwort, [string]$befehl) {
    $aktionen = @($antwort.aktionen | Where-Object { $_ })
    $bericht = New-Object 'System.Collections.Generic.List[string]'
    $status = @{ fehler = ''; tag = ''; verfolgen = $null }
    Save-Eintrag

    $datenArten = @($aktionen | Where-Object { $_.art -match '^(quest|glossar)_|^kategorie$|gegessen$' })
    $loeschen = @($aktionen | Where-Object { $_.art -match '_loeschen$' })
    if ($loeschen.Count) {
        $namen = @(@(Get-Quests) + @(Get-Glossar) | Where-Object { $_.id -in $loeschen.id })
        if ($namen.Count -gt 1 -or @($namen | Where-Object { $_.wiederholung }).Count) {
            $frage = "Wirklich löschen?`n`n" + (($namen | ForEach-Object { '• ' + $_.titel + $(if ($_.wiederholung) { ' (ganze Serie)' }) }) -join "`n")
            if ([Windows.MessageBox]::Show($frage, 'Questleiste', 'YesNo', 'Question') -ne 'Yes') { Show-Meldung 'Nichts geändert.' 'Leise'; return }
        }
    }
    if ($datenArten.Count) {
        $vorher = Get-DatenText
        try {
            # Alles oder nichts: Bei einem Fehler wird gar nichts gespeichert.
            Edit-Quests {
                param($ql, $gl, $kl, $el)
                $eintraege = { param($quest) $n = @(Add-FeldEintraege $gl $kl $quest); if ($n) { $bericht.Add("Neu im Glossar: $($n -join ', ')") } }
                # Kategorien zuerst, damit neue Felder im selben Befehl schon gelten
                foreach ($a in @($datenArten | Sort-Object { $_.art -ne 'kategorie' })) {
                    if ($a.art -eq 'kategorie') {
                        if (-not $a.kategorie) { throw 'Wie soll die Kategorie heißen?' }
                        $frage = if ($a.frage -eq '-') { '' } elseif ($a.frage) { $a.frage } else { Get-Frage $a.kategorie $kl }
                        Set-Frage $ql $gl $kl $a.kategorie $frage; $frage = Get-Frage $a.kategorie $kl
                        $bericht.Add("Kategorie $($a.kategorie)" + $(if ($frage) { ": in Quests unter »$frage«" } else { ': kein Feld in Quests' }))
                        continue
                    }
                    if ($a.art -like '*gegessen') {
                        $tagX = if ($a.datum) { ConvertFrom-Tag (Get-AktionsDatum $a.datum) } else { $script:heute }
                        if ($tagX -gt $script:heute) { throw 'Das liegt noch in der Zukunft.' }
                        $l = Get-Saison (Get-Kalender (Get-Region)) $tagX.Month | Where-Object { $_.name -eq $a.titel } | Select-Object -First 1
                        if (-not $l) { throw "»$($a.titel)« steht im $($tagX.ToString('MMMM', $script:De)) nicht im Gourmet-Event." }
                        Set-Gegessen $el $l.name ($a.art -eq 'gegessen') $tagX
                        $bericht.Add($(if ($a.art -eq 'gegessen') { "Gegessen: $($l.name)" } else { "Wieder offen: $($l.name)" }))
                        continue
                    }
                    if ($a.art -eq 'quest_neu') {
                        if (-not $a.titel) { throw 'Da fehlt noch, was zu tun ist.' }
                        $x = New-Quest -Titel $a.titel; Set-QuestFelder $x $a $gl $kl; $ql.Add($x)
                        $bericht.Add("Eingetragen: $($x.titel) ($(Get-TagText $x))"); & $eintraege $x; $status.tag = $x.datum
                        if ($a.verfolgen) { $status.verfolgen = $x.id }
                        continue
                    }
                    if ($a.art -eq 'glossar_neu') {
                        if (-not $a.titel) { throw 'Für das Glossar fehlt noch ein Name.' }
                        $x = $gl | Where-Object { $_.titel -eq $a.titel } | Select-Object -First 1
                        if ($x) { $x.text = "$($x.text)`r`n$($a.text)$($a.text_dazu)".Trim(); Set-GlossarFelder $x ([pscustomobject]@{ ort = $a.ort }) $ql $gl $kl; $bericht.Add("Im Glossar ergänzt: $($x.titel)") }
                        else { $x = New-GlossarEintrag $a.titel 'Allgemein' ''; Set-GlossarFelder $x $a $ql $gl $kl; $gl.Add($x); $bericht.Add("Ins Glossar geschrieben: $($x.titel)") }
                        continue
                    }
                    $wo = if ($a.art -like 'quest_*') { $ql } else { $gl }
                    $x = $wo | Where-Object { $a.id -and $_.id -eq $a.id } | Select-Object -First 1
                    if (-not $x) { throw 'Den passenden Eintrag habe ich nicht gefunden.' }
                    if ($x.beendet) { throw "»$($x.titel)« ist schon gelöscht." }
                    switch ($a.art) {
                        'quest_aendern' { Set-QuestFelder $x $a $gl $kl; $bericht.Add("Geändert: $($x.titel) ($(Get-TagText $x))"); & $eintraege $x; $status.tag = $x.datum }
                        'quest_loeschen' { Remove-Quest $ql $x; $bericht.Add("Gelöscht: $($x.titel)") }
                        'glossar_aendern' { Set-GlossarFelder $x $a $ql $gl $kl; $bericht.Add("Im Glossar geändert: $($x.titel)") }
                        'glossar_loeschen' { [void]$gl.Remove($x); $bericht.Add("Aus dem Glossar gelöscht: $($x.titel)") }
                        default {
                            $tagX = if ($a.datum) { ConvertFrom-Tag (Get-AktionsDatum $a.datum) } else { $script:heute }
                            Set-FertigFeld $x ($a.art -eq 'quest_fertig') $tagX
                            $bericht.Add($(if ($a.art -eq 'quest_fertig') { "Erledigt: $($x.titel)" } else { "Wieder offen: $($x.titel)" }))
                        }
                    }
                }
            }
            $script:rueck = @{ vorher = $vorher; nachher = Get-DatenText }
        } catch { $status.fehler = $_.Exception.Message; $bericht.Clear() }
    }

    if (-not $status.fehler) {
        if ($status.verfolgen) { Set-Verfolgt $status.verfolgen }
        foreach ($a in $aktionen) {
            try {
                switch ($a.art) {
                    'verfolgen' {
                        $q = Get-Quests | Where-Object { $a.id -and $_.id -eq $a.id }
                        if ($a.id -and -not $q) { throw 'Diese Quest habe ich nicht gefunden.' }
                        Set-Verfolgt ([string]$q.id)
                        $bericht.Add($(if ($q) { "Verfolgt: $($q.titel)" + $(if (-not (Get-Zielort $q)) { ' (noch ohne Ort)' }) } else { 'Keine Quest wird mehr verfolgt.' }))
                    }
                    'startort' { if ($a.ort) { Set-Startort $a.ort; $bericht.Add("Startort: $($a.ort)") } }
                    'design' {
                        $d = @{}
                        if ($a.design) { $d.design = $a.design; $d.hinten = ''; $d.schrift = ''; $d.akzent = '' }
                        if ($a.muster) { $d.muster = $a.muster }
                        if ($d.Count) { Set-Design $d; $bericht.Add("Design: $($a.design) $($a.muster)".Trim()) }
                    }
                    'zeige' {
                        $d = if ($a.datum) { ConvertFrom-Tag (Get-AktionsDatum $a.datum) }
                        if ($a.seite -eq 'leiste' -or -not $a.seite) { if ($d) { $script:tag = $d } }
                        else {
                            Show-Buch ((Get-Culture).TextInfo.ToTitleCase($a.seite))
                            if ($d) { $script:auswahl = $d; Set-Monat $d }
                        }
                    }
                    'rueckgaengig' { Undo-Befehl; $bericht.Add('Letzte Änderung zurückgenommen.') }
                }
            } catch { $status.fehler = $_.Exception.Message }
        }
        if ($status.tag -and [string]::CompareOrdinal($status.tag, (ConvertTo-Tag $script:heute)) -ge 0) {
            $script:tag = ConvertFrom-Tag $status.tag; $script:auswahl = $script:tag; Set-Monat $script:tag
        }
    }
    $script:buchStand = ''
    Update-Leiste
    $text = $bericht -join "`n"
    if ($status.fehler) { Show-Meldung "$text`n$($status.fehler)".Trim() }
    elseif ($text) { Show-Meldung $text 'Fertig' }
    elseif ($antwort.antwort) { Show-Meldung $antwort.antwort 'Akzent' }
    elseif (-not $aktionen.Count) { Show-Meldung 'Das habe ich nicht verstanden, es wurde nichts geändert.' }
    else { Show-Meldung '' }
    if ($datenArten.Count -and -not $status.fehler) { $ui.Rueck.Visibility = 'Visible' }
    $script:letzterBefehl = "$befehl => $(("$text $($status.fehler) $($antwort.antwort)").Trim())"
}

function Undo-Befehl {
    if (-not $script:rueck) { throw 'Es gibt nichts zurückzunehmen.' }
    Restore-Daten $script:rueck.vorher $script:rueck.nachher
    $script:rueck = $null
}
