# Prüft die Sprachdateien: Ist jeder Text der App übersetzt, und stimmen Platzhalter und Leerzeichen am Rand?
# -Liste gibt nur alle deutschen Texte als JSON aus, zum Übersetzen neuer Texte oder einer weiteren Sprache.
param([switch]$Liste)
$ErrorActionPreference = 'Stop'; [Console]::OutputEncoding = [Text.Encoding]::UTF8
$app = Split-Path $PSScriptRoot
. (Join-Path $app 'questlib.ps1')

$texte = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($f in Get-ChildItem $app -Filter *.ps1) {
    $quelltext = [IO.File]::ReadAllText($f.FullName)
    $baum = [Management.Automation.Language.Parser]::ParseInput($quelltext, [ref]$null, [ref]$null)
    foreach ($c in $baum.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] -and $n.GetCommandName() -ceq 'L' }, $true)) {
        if ($c.CommandElements[1] -is [Management.Automation.Language.StringConstantExpressionAst]) { [void]$texte.Add($c.CommandElements[1].Value) }
    }
    foreach ($m in [regex]::Matches($quelltext, $script:XamlTexte)) { $t = [Net.WebUtility]::HtmlDecode($m.Groups[2].Value); if ($t -match '\p{L}{2}') { [void]$texte.Add($t) } }
}
. (Join-Path $app 'handy\texte.ps1'); foreach ($t in Get-HandyTexte) { [void]$texte.Add($t) }
# Namen, die im Code nur als Kennung stehen
$feste = $script:FesteNamen + @('Aktive Quests', 'Geplant', 'Wiederkehrend', 'Notizbuch', 'Vergangene Termine', 'Erledigt', 'Termine', 'Aufgaben', 'Bonusquests',
    'Hexer', 'Nacht', 'Pergament', 'Wald', 'Ozean', 'Abendrot', 'Hell', 'Keins', 'Punkte', 'Linien', 'Karo', 'Sterne', 'Gemüse', 'Salate', 'Obst', 'Kräuter', 'Weiteres')
foreach ($n in $feste) { [void]$texte.Add($n) }
foreach ($n in 'Real Life Menu', 'RL Menu') { [void]$texte.Remove($n) }   # der Name bleibt
$essen = @(foreach ($f in Get-ChildItem (Join-Path $app 'saison') -Filter *.json) { (ConvertFrom-Json ([IO.File]::ReadAllText($f.FullName))).lebensmittel | ForEach-Object name }) | Sort-Object -Unique
$symbole = @((ConvertFrom-Json ([IO.File]::ReadAllText((Join-Path $app 'symbole\stichworte.json')))).PSObject.Properties | ForEach-Object Name)

if ($Liste) { ConvertTo-Json @{ texte = @($texte); lebensmittel = $essen; symbole = $symbole } -Depth 4; return }
$fehler = 0
foreach ($k in $script:Sprachen.Keys) {
    if ($k -eq 'de') { continue }
    $d = Read-Sprachdatei $k; $m = New-Object 'System.Collections.Generic.List[string]'
    if (-not $d) { "${k}: Datei fehlt oder ist kein gültiges JSON"; $fehler++; continue }
    foreach ($n in 'kultur', 'deutsch', 'und', 'befehle') { if (-not $d[$n]) { $m.Add("Angabe fehlt: $n") } }
    try { [void][Globalization.CultureInfo]::GetCultureInfo($d['kultur']); [void]('x' -match $d['befehle']); [void]('x' -match $d['und']) } catch { $m.Add($_.Exception.Message) }
    foreach ($t in $texte) {
        if (-not $d['texte'].ContainsKey($t) -or -not $d['texte'][$t]) { $m.Add("fehlt: $t"); continue }
        $u = [string]$d['texte'][$t]
        $a = @([regex]::Matches($t, '\{\d\}') | ForEach-Object Value | Sort-Object -Unique) -join ''; $b = @([regex]::Matches($u, '\{\d\}') | ForEach-Object Value | Sort-Object -Unique) -join ''
        if ($a -ne $b) { $m.Add("Platzhalter: $t -> $u") }
        if ($k -ne 'zh' -and (($t -match '^\s') -ne ($u -match '^\s') -or ($t -match '\s$') -ne ($u -match '\s$'))) { $m.Add("Leerzeichen am Rand: '$t' -> '$u'") }
    }
    foreach ($t in $d['texte'].Keys) { if (-not $texte.Contains($t)) { $m.Add("wird nicht mehr gebraucht: $t") } }
    foreach ($t in $essen) { if (-not $d['lebensmittel'][$t]) { $m.Add("Lebensmittel fehlt: $t") } }
    foreach ($t in $symbole) { if (-not @($d['symbole'][$t]).Count) { $m.Add("Stichworte fehlen: $t") } }
    # Zurückführen geht nur, wenn jeder Name einmalig ist.
    foreach ($g in @($script:FesteNamen | Group-Object { $d['texte'][$_] }) + @($essen | Group-Object { $d['lebensmittel'][$_] })) { if ($g.Count -gt 1) { $m.Add("doppelt: $($g.Name) für $($g.Group -join ', ')") } }
    "${k}: $($d['texte'].Count) Texte, $($m.Count) Auffälligkeiten"; $m | ForEach-Object { "   $_" }; $fehler += $m.Count
}
if ($fehler) { exit 1 }