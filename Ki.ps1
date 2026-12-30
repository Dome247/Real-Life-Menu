# Anfragen an die KI und die Wahl des Anbieters. Alle Anfragen der App laufen über Start-KiLauf.
# Claude läuft ohne Schlüssel über das installierte Claude Code. Sonst fragt die App den Anbieter direkt, mit dem Schlüssel des Nutzers.
# Schlüssel liegen verschlüsselt bei den persönlichen Daten. Nur dasselbe Windows-Konto kann sie lesen.

$script:Anbieter = [ordered]@{
    'Claude'   = @{ url = 'https://api.anthropic.com/v1'; frage = '/messages'; liste = '/models?limit=1000'; seite = 'https://platform.claude.com/settings/keys'
        modelle = 'claude-sonnet-5-6', 'claude-haiku-5-5', 'claude-opus-5-6'
        info = (L 'Ohne Schlüssel läuft Claude über das installierte Claude Code und dessen Konto. Mit eigenem Schlüssel geht es auch ohne Claude Code, dann rechnet Anthropic nach Verbrauch ab.') }
    'ChatGPT'  = @{ url = 'https://api.openai.com/v1'; frage = '/chat/completions'; liste = '/models'; seite = 'https://platform.openai.com/settings/organization/api-keys'
        modelle = 'gpt-6.1-terra', 'gpt-6-luna', 'gpt-6.2-sol'
        info = (L 'Braucht einen eigenen Schlüssel von OpenAI mit Guthaben und wird nach Verbrauch abgerechnet. Ein ChatGPT-Abo reicht dafür nicht.') }
    'DeepSeek' = @{ url = 'https://api.deepseek.com'; frage = '/chat/completions'; liste = '/models'; seite = 'https://platform.deepseek.com/api_keys'
        modelle = 'deepseek-flash', 'deepseek-v4-pro'
        info = (L 'Braucht einen eigenen Schlüssel von DeepSeek mit Guthaben und wird nach Verbrauch abgerechnet. Laut Datenschutzerklärung speichert DeepSeek Daten in China.') }
}
$script:SchluesselDatei = Join-Path (Split-Path $script:QuestDatei) 'schluessel.json'
$script:pruefLauf = $null
$script:kiStatus = @{ text = ''; farbe = 'Leise' }

# Deutscher Name der eingestellten Sprache, für die Regeln an die KI
function Get-SprachName { if ($script:sprachDaten) { [string]$script:sprachDaten['deutsch'] } else { 'Deutsch' } }
function Get-KiName { if ($script:Anbieter.Contains([string]$script:einst.kiAnbieter)) { [string]$script:einst.kiAnbieter } else { 'Claude' } }
function Get-KiModell([string]$name) { $m = [string]$script:einst["modell$name"]; if ($m -match '^[\w.:/-]+$') { $m } else { $script:Anbieter[$name].modelle[0] } }

# --- Schlüssel --------------------------------------------------------------------------------------
Add-Type -AssemblyName System.Security
function Read-SchluesselDatei {
    $alle = @{}
    if (Test-Path -LiteralPath $script:SchluesselDatei) {
        try { foreach ($p in (ConvertFrom-Json ([IO.File]::ReadAllText($script:SchluesselDatei))).PSObject.Properties) { $alle[$p.Name] = [string]$p.Value } } catch { }
    }
    $alle
}
function Get-Schluessel([string]$name) {
    $s = (Read-SchluesselDatei)[$name]
    if (-not $s) { return '' }
    # Auf einem anderen PC oder unter einem anderen Konto lässt er sich nicht entschlüsseln und zählt als fehlend.
    try { $script:Utf8.GetString([Security.Cryptography.ProtectedData]::Unprotect([Convert]::FromBase64String($s), $null, 'CurrentUser')) } catch { '' }
}
function Set-Schluessel([string]$name, [string]$schluessel) {
    $alle = Read-SchluesselDatei; $schluessel = $schluessel.Trim()
    if ($schluessel) {
        if ($schluessel -notmatch '^[\x21-\x7E]{10,500}$') { throw (L 'Das sieht nicht wie ein Schlüssel aus. Kopier ihn bitte vollständig und ohne Leerzeichen.') }
        $alle[$name] = [Convert]::ToBase64String([Security.Cryptography.ProtectedData]::Protect($script:Utf8.GetBytes($schluessel), $null, 'CurrentUser'))
    } else { $alle.Remove($name) }
    if ($alle.Count) { [IO.File]::WriteAllText($script:SchluesselDatei, (ConvertTo-Json $alle)) }
    elseif (Test-Path -LiteralPath $script:SchluesselDatei) { Remove-Item -LiteralPath $script:SchluesselDatei }
}

# --- Anfragen ---------------------------------------------------------------------------------------
function Get-ClaudePfad {
    $c = Get-Command claude.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { return $c.Source }
    foreach ($p in "$HOME\.local\bin\claude.exe", "$env:LOCALAPPDATA\Microsoft\WinGet\Links\claude.exe") { if (Test-Path -LiteralPath $p) { return $p } }
}

# Die Regeln, dazu das verlangte Format: Direkt angesprochene Anbieter bekommen das Schema als Text.
function Get-KiRegeln([string]$regeln, [string]$schema) {
    $felder = foreach ($p in (ConvertFrom-Json $schema).properties.PSObject.Properties) { "`"$($p.Name)`":" + $(switch ($p.Value.type) { 'array' { '[]' } 'boolean' { 'true' } default { '""' } }) }
    "$($regeln.Trim())`n`nAUSGABE`nAntworte nur mit einem einzigen JSON-Objekt, ohne Text davor oder danach. Grundform: {$($felder -join ',')}`n" +
    "Es muss zu diesem JSON-Schema passen. Werte aus enum genau übernehmen, Felder ohne Angabe weglassen:`n$schema"
}
function Get-KiKoerper([string]$name, [string]$modell, [string]$regeln, [string]$eingabe) {
    $frage = @{ role = 'user'; content = $eingabe }
    $k = switch ($name) {
        'Claude' {
            $c = @{ model = $modell; max_tokens = 16000; system = $regeln; messages = @($frage) }
            if ($modell -match '^claude-[a-z]+-5') { $c.output_config = @{ effort = 'low' } }
            $c
        }
        'ChatGPT' {
            $c = @{ model = $modell; max_completion_tokens = 16000; store = $false; response_format = @{ type = 'json_object' }; messages = @(@{ role = 'developer'; content = $regeln }, $frage) }
            if ($modell -like 'gpt-6*') { $c.reasoning_effort = 'low' }
            $c
        }
        'DeepSeek' { @{ model = $modell; max_tokens = 16000; thinking = @{ type = 'disabled' }; response_format = @{ type = 'json_object' }; messages = @(@{ role = 'system'; content = $regeln }, $frage) } }
    }
    ConvertTo-Json $k -Depth 6 -Compress
}
function Start-Netzfrage([string]$name, [string]$schluessel, [string]$pfad, [string]$koerper) {
    if (-not $script:kiNetz) {
        [void](Get-Netz)     # lädt die Bibliothek und stellt TLS ein
        # Keine Weiterleitungen: Der Schlüssel geht nur an die feste Adresse des Anbieters.
        $h = New-Object System.Net.Http.HttpClientHandler; $h.AllowAutoRedirect = $false
        $script:kiNetz = New-Object System.Net.Http.HttpClient $h
        $script:kiNetz.Timeout = [timespan]::FromMinutes(6)
    }
    $r = New-Object System.Net.Http.HttpRequestMessage $(if ($koerper) { [Net.Http.HttpMethod]::Post } else { [Net.Http.HttpMethod]::Get }), ($script:Anbieter[$name].url + $pfad)
    if ($name -eq 'Claude') { [void]$r.Headers.TryAddWithoutValidation('x-api-key', $schluessel); $r.Headers.Add('anthropic-version', '2026-10-21') }
    else { [void]$r.Headers.TryAddWithoutValidation('Authorization', "Bearer $schluessel") }
    if ($koerper) { $r.Content = New-Object System.Net.Http.StringContent $koerper, $script:Utf8, 'application/json' }
    $abbruch = New-Object Threading.CancellationTokenSource
    @{ name = $name; abbruch = $abbruch; aufgabe = $script:kiNetz.SendAsync($r, $abbruch.Token) }
}
# Liest die Antwort oder wirft einen Fehler in verständlichen Worten.
function Read-Netzfrage($lauf) {
    if ($lauf.aufgabe.Status -ne 'RanToCompletion') { throw (L 'Keine Verbindung. Bist du online?') }
    $r = $lauf.aufgabe.Result; $status = [int]$r.StatusCode
    $j = $null; try { $j = ConvertFrom-Json $script:Utf8.GetString($r.Content.ReadAsByteArrayAsync().Result) } catch { }
    if ($status -eq 200 -and $j) { return $j }
    $guthaben = (L 'Das Guthaben beim Anbieter ist aufgebraucht oder ein Ausgabenlimit ist erreicht.')
    if ($status -eq 401) { throw (L 'Der Schlüssel wird nicht angenommen. Bitte in den Optionen prüfen.') }
    if ($status -eq 402 -or $j.error.type -eq 'insufficient_quota' -or [string]$j.error.code -match 'quota|credit|spend_limit|usage_limit') { throw $guthaben }
    if ($status -eq 403) { throw (L 'Der Schlüssel hat dafür keine Berechtigung.') }
    if ($status -eq 404) { throw (L "Das Modell »{0}« gibt es dort nicht. Bitte in den Optionen prüfen." $(if ($lauf.modell) { $lauf.modell } else { Get-KiModell $lauf.name })) }
    if ($status -eq 429) { throw (L 'Zu viele Anfragen, bitte gleich nochmal versuchen.') }
    if ($status -ge 500) { throw (L 'Der Dienst ist gerade überlastet oder gestört.') }
    if ([string]$j.error.code -match 'moderation|content_policy') { throw "$($lauf.name) hat die Anfrage abgelehnt." }
    $text = [string]$j.error.message; if ($text.Length -gt 160) { $text = $text.Substring(0, 160) + ' …' }
    throw (L "Fehler {0}. {1}" $status $text).Trim()
}

function Start-KiLauf([string]$regelDatei, [string]$schema, [string]$eingabe) {
    $name = Get-KiName; $modell = Get-KiModell $name; $schluessel = Get-Schluessel $name
    if ($schluessel) {
        $regeln = Get-KiRegeln ([IO.File]::ReadAllText($regelDatei, $script:Utf8)) $schema
        return Start-Netzfrage $name $schluessel $script:Anbieter[$name].frage (Get-KiKoerper $name $modell $regeln $eingabe)
    }
    if ($name -ne 'Claude') { throw (L "Für {0} fehlt noch der Schlüssel. Du kannst ihn in den Optionen eintragen." $name) }
    $exe = Get-ClaudePfad
    if (-not $exe) { throw (L 'Claude Code ist nicht installiert. In den Optionen kannst du stattdessen einen eigenen Schlüssel eintragen.') }
    $psi = New-Object Diagnostics.ProcessStartInfo $exe
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true; $psi.WorkingDirectory = [IO.Path]::GetTempPath()
    $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = $script:Utf8; $psi.StandardErrorEncoding = $script:Utf8
    $psi.Arguments = "-p --safe-mode --model $(if ($script:einst.modellClaude) { $modell } else { 'sonnet' }) --tools `"`" --strict-mcp-config --no-session-persistence --output-format json" +
        " --system-prompt-file `"$regelDatei`" --json-schema `"$($schema.Replace('"', '\"'))`""
    $bytes = $script:Utf8.GetBytes($eingabe)
    $p = [Diagnostics.Process]::Start($psi)
    $lauf = @{ name = $name; prozess = $p; aus = $p.StandardOutput.ReadToEndAsync(); fehler = $p.StandardError.ReadToEndAsync() }
    try { $p.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length); $p.StandardInput.Close() } catch { Close-KiLauf $lauf; throw }
    $lauf
}
function Test-KiFertig($lauf) { if ($lauf.prozess) { $lauf.prozess.HasExited -and $lauf.aus.IsCompleted } else { $lauf.aufgabe.IsCompleted } }
function Read-KiAntwort($lauf) {
    if ($lauf.prozess) {
        $r = ConvertFrom-Json $lauf.aus.Result
        if ($r.is_error) { throw [string]$r.result }
        if ($r.structured_output) { return $r.structured_output }
        return ConvertFrom-Json $r.result
    }
    $j = Read-Netzfrage $lauf
    $abgelehnt = $false
    if ($lauf.name -eq 'Claude') { $ende = $j.stop_reason; $text = @($j.content | Where-Object type -eq 'text' | ForEach-Object text) -join '' }
    else { $ende = $j.choices[0].finish_reason; $text = [string]$j.choices[0].message.content; $abgelehnt = [bool]$j.choices[0].message.refusal }
    if ($ende -in 'length', 'max_tokens') { throw (L 'Die Antwort wurde zu lang und ist abgeschnitten.') }
    if ($ende -in 'refusal', 'content_filter' -or $abgelehnt) { throw (L "{0} hat die Anfrage abgelehnt." $($lauf.name)) }
    # Manche Modelle rahmen das JSON trotz Anweisung ein.
    $von = $text.IndexOf('{'); $bis = $text.LastIndexOf('}')
    if ($von -lt 0 -or $bis -lt $von) { throw (L 'Es kam keine brauchbare Antwort. Bitte nochmal versuchen.') }
    try { ConvertFrom-Json $text.Substring($von, $bis - $von + 1) } catch { throw (L 'Es kam keine brauchbare Antwort. Bitte nochmal versuchen.') }
}
function Close-KiLauf($lauf) {
    if ($lauf.prozess) {
        try { if (-not $lauf.prozess.HasExited) { $lauf.prozess.Kill() } } catch { }
        $lauf.prozess.Dispose()
    } else { try { $lauf.abbruch.Cancel() } catch { } }
}

# --- Optionen ---------------------------------------------------------------------------------------
function Set-KiStatus([string]$text, [string]$farbe = 'Leise') { $script:kiStatus = @{ text = $text; farbe = $farbe }; if ($script:buch) { Update-KiFeld } }
function Update-KiFeld {
    $name = Get-KiName; $a = $script:Anbieter[$name]; $da = [bool](Get-Schluessel $name)
    $bu.KiListe.Children.Clear()
    foreach ($n in $script:Anbieter.Keys) {
        $k = New-FlachKnopf $n $n { Set-KiAnbieter $this.Tag }
        Set-Rahmen $k ($n -eq $name)
        [Windows.Automation.AutomationProperties]::SetName($k, (L "KI-Anbieter {0}{1}" $n $(if ($n -eq $name) { (L ', gewählt') })))
        [void]$bu.KiListe.Children.Add($k)
    }
    $bu.KiInfo.Text = $a.info
    $bu.KiSchluesselInfo.Text = if ($da) { (L 'Schlüssel ist gespeichert') } elseif ($name -eq 'Claude') { (L 'Eigener Schlüssel (freiwillig)') } else { (L 'Eigener Schlüssel') }
    $bu.KiSchluessel.Visibility = if ($da) { 'Collapsed' } else { 'Visible' }
    $bu.KiSpeichern.Visibility = $bu.KiSchluessel.Visibility; $bu.KiHolen.Visibility = $bu.KiSchluessel.Visibility
    $bu.KiEntfernen.Visibility = if ($da) { 'Visible' } else { 'Collapsed' }
    if (-not $bu.KiModell.IsKeyboardFocused) { $bu.KiModell.Text = Get-KiModell $name }
    $bu.KiStatus.Text = $script:kiStatus.text; Set-Farbe $bu.KiStatus $script:kiStatus.farbe
    $bu.KiPruefen.IsEnabled = -not $script:pruefLauf
}
function Set-KiAnbieter([string]$name) {
    if ($name -eq (Get-KiName)) { return }
    Stop-Pruefung
    $script:einst.kiAnbieter = $name; Save-Einstellungen
    $bu.KiSchluessel.Clear(); Set-KiStatus ''
}
function Set-KiModell([string]$modell) {
    $name = Get-KiName; $modell = $modell.Trim()
    if ($modell -and $modell -notmatch '^[\w.:/-]+$') { Set-KiStatus (L 'So heißt kein Modell. Erlaubt sind Buchstaben, Ziffern und Striche.') 'Fehler'; return }
    if ($modell -eq (Get-KiModell $name)) { return }
    # Das Vorgeschlagene bleibt leer gespeichert, damit neue Versionen der App es anpassen können.
    $script:einst["modell$name"] = if ($modell -eq $script:Anbieter[$name].modelle[0]) { '' } else { $modell }
    Save-Einstellungen; Set-KiStatus ''
}
function Save-Schluessel {
    try { Set-Schluessel (Get-KiName) $bu.KiSchluessel.Password } catch { Set-KiStatus $_.Exception.Message 'Fehler'; return }
    if (-not $bu.KiSchluessel.Password.Trim()) { Set-KiStatus (L 'Füg zuerst deinen Schlüssel ein.') 'Fehler'; return }
    $bu.KiSchluessel.Clear(); Start-Pruefung
}

# Fragt nur die Liste der Modelle ab, das kostet nichts.
function Start-Pruefung {
    Stop-Pruefung
    $name = Get-KiName; $s = Get-Schluessel $name
    if (-not $s) {
        if ($name -ne 'Claude') { Set-KiStatus (L "Für {0} fehlt noch der Schlüssel." $name) 'Fehler' }
        elseif (Get-ClaudePfad) { Set-KiStatus (L 'Claude Code ist installiert und wird benutzt.') 'Fertig' }
        else { Set-KiStatus (L 'Claude Code ist nicht installiert. Trag einen eigenen Schlüssel ein.') 'Fehler' }
        return
    }
    try { $script:pruefLauf = (Start-Netzfrage $name $s $script:Anbieter[$name].liste '') + @{ ende = (Get-Date).AddSeconds(20) } } catch { Set-KiStatus $_.Exception.Message 'Fehler'; return }
    $pruefuhr.Start(); Set-KiStatus (L 'Verbindung wird geprüft …')
}
function Stop-Pruefung {
    $pruefuhr.Stop()
    if ($script:pruefLauf) { Close-KiLauf $script:pruefLauf; $script:pruefLauf = $null }
}
$pruefuhr = New-Object Windows.Threading.DispatcherTimer
$pruefuhr.Interval = [timespan]::FromMilliseconds(200)
$pruefuhr.Add_Tick({
    $lauf = $script:pruefLauf
    if (-not $lauf) { $pruefuhr.Stop(); return }
    $spaet = (Get-Date) -gt $lauf.ende
    if (-not (Test-KiFertig $lauf) -and -not $spaet) { return }
    try {
        if (-not (Test-KiFertig $lauf)) { throw (L 'Es hat zu lange gedauert.') }
        $j = Read-Netzfrage $lauf; $modell = Get-KiModell $lauf.name
        Stop-Pruefung
        if ($modell -in @($j.data | ForEach-Object id)) { Set-KiStatus (L "Verbindung zu {0} steht." $($lauf.name)) 'Fertig' }
        else { Set-KiStatus (L "Der Schlüssel stimmt, aber das Modell »{0}« steht nicht in der Liste des Anbieters." $modell) 'Fehler' }
    } catch { $text = Get-ErsteZeile $_.Exception.Message; Stop-Pruefung; Set-KiStatus $text 'Fehler' }
})

function Register-KiKlicks {
    $bu.KiSpeichern.Add_Click({ Save-Schluessel })
    $bu.KiSchluessel.Add_KeyDown({ if ($_.Key -eq 'Return') { Save-Schluessel } })
    $bu.KiEntfernen.Add_Click({ Stop-Pruefung; Set-Schluessel (Get-KiName) ''; Set-KiStatus (L 'Der Schlüssel ist von diesem PC gelöscht. Beim Anbieter gilt er weiter, bis du ihn dort löschst.') })
    $bu.KiHolen.Add_Click({ Start-Process $script:Anbieter[(Get-KiName)].seite })
    $bu.KiPruefen.Add_Click({ Set-KiModell $bu.KiModell.Text; if ($script:kiStatus.farbe -ne 'Fehler' -or $bu.KiModell.Text -eq (Get-KiModell (Get-KiName))) { Start-Pruefung } })
    $bu.KiModell.Add_LostFocus({ if ($script:buch) { Set-KiModell $bu.KiModell.Text } })
    $bu.KiModell.Add_KeyDown({ if ($_.Key -eq 'Return') { Set-KiModell $bu.KiModell.Text } })
    $bu.KiModellWahl.Add_Click({
        $m = New-Object Windows.Controls.ContextMenu; $i = 0
        foreach ($n in $script:Anbieter[(Get-KiName)].modelle) { New-Menuepunkt $m $(if ($i++) { $n } else { (L "{0} (empfohlen)" $n) }) $n { Set-KiModell $this.Tag; Update-KiFeld } }
        $m.PlacementTarget = $bu.KiModellWahl; $m.Placement = 'Bottom'; $m.IsOpen = $true
    })
}
