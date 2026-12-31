# Sprache der Oberfläche. Jeder Text im Fenster läuft über L, der deutsche Text ist dabei der Schlüssel.
# Die Übersetzungen stehen in sprachen\<Kürzel>.json. Fehlt eine, erscheint Englisch, sonst Deutsch.
# Gespeichert wird immer die deutsche Kennung (Kategorien, Designs, Lebensmittel), übersetzt nur die Anzeige.

$script:SprachOrdner = Join-Path $PSScriptRoot 'sprachen'
$script:Sprachen = [ordered]@{ de = 'Deutsch'; en = 'English'; fr = 'Français'; zh = '中文'; es = 'Español'; it = 'Italiano'; pl = 'Polski'; ru = 'Русский' }
$script:sprachSpeicher = @{}
$script:FesteNamen = 'Besondere Orte', 'Besondere Personen', 'Orte', 'Personen', 'Allgemein', 'Dinge', 'Wo', 'Wer', 'Deutschland'

# Der Leser aus .NET unterscheidet Groß- und Kleinschreibung ("Morgen" und "morgen"), ConvertFrom-Json nicht.
function Read-Sprachdatei([string]$kuerzel) {
    if (-not $script:sprachSpeicher.ContainsKey($kuerzel)) {
        $daten = $null
        if ($kuerzel -ne 'de') {
            Add-Type -AssemblyName System.Web.Extensions
            $leser = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $leser.MaxJsonLength = 20MB
            try { $daten = $leser.DeserializeObject([IO.File]::ReadAllText((Join-Path $script:SprachOrdner "$kuerzel.json"))) } catch { }
        }
        $script:sprachSpeicher[$kuerzel] = $daten
    }
    $script:sprachSpeicher[$kuerzel]
}
# Leer heißt: Anzeigesprache von Windows, wenn es sie hier gibt, sonst Englisch.
function Set-Sprache([string]$kuerzel) {
    if (-not $script:Sprachen.Contains($kuerzel)) { $kuerzel = [Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName }
    if (-not $script:Sprachen.Contains($kuerzel)) { $kuerzel = 'en' }
    $script:sprache = $kuerzel
    $script:sprachDaten = Read-Sprachdatei $kuerzel
    $script:Kultur = [Globalization.CultureInfo]::GetCultureInfo($(if ($script:sprachDaten) { [string]$script:sprachDaten['kultur'] } else { 'de-DE' }))
    # Bindewörter zwischen Namen: "Lisa und Tom"
    $script:UndMuster = '\s*[,;&、，；]\s*|\s+' + $(if ($script:sprachDaten) { [string]$script:sprachDaten['und'] } else { 'und' }) + '\s+'
    if ($kuerzel -eq 'zh') { $script:UndMuster += '|(?<=\p{IsCJKUnifiedIdeographs})[和与](?=\p{IsCJKUnifiedIdeographs})' }
    $script:kennungen = $null; $script:lebensmittelKennungen = $null
}
function Find-Uebersetzung([string]$bereich, [string]$text) {
    if ($script:sprache -eq 'de') { return $text }
    foreach ($d in $script:sprachDaten, $(if ($script:sprache -ne 'en') { Read-Sprachdatei 'en' })) {
        if ($d -and $d.ContainsKey($bereich) -and $d[$bereich].ContainsKey($text)) { return [string]$d[$bereich][$text] }
    }
    $text
}
# L "Noch {0} Tage" 3
function L([string]$text) {
    $t = Find-Uebersetzung 'texte' $text
    if (-not $args.Count) { return $t }
    $werte = @($args | ForEach-Object { "$_" })
    $teile = [regex]::Split($t, '\{(\d)\}')   # in einem Durchgang, damit Klammern in den Werten nichts auslösen
    for ($i = 1; $i -lt $teile.Count; $i += 2) { $teile[$i] = $werte[[int]$teile[$i]] }
    -join $teile
}

# Feste Namen in den Daten: anzeigen und beim Eintippen wieder zurückführen
function Get-Anzeige([string]$name) { if ($name -in $script:FesteNamen) { L $name } else { $name } }
function Get-Kennung([string]$text) {
    if ($script:sprache -eq 'de' -or -not $text) { return $text }
    if ($null -eq $script:kennungen) { $script:kennungen = @{}; foreach ($n in $script:FesteNamen) { $script:kennungen[(L $n)] = $n } }
    if ($script:kennungen.ContainsKey($text)) { $script:kennungen[$text] } else { $text }
}
function Get-LebensmittelName([string]$name) { Find-Uebersetzung 'lebensmittel' $name }
function Get-LebensmittelKennung([string]$text) {
    if ($script:sprache -eq 'de' -or -not $text) { return $text }
    if ($null -eq $script:lebensmittelKennungen) {
        $script:lebensmittelKennungen = @{}
        if ($script:sprachDaten) { foreach ($n in $script:sprachDaten['lebensmittel'].Keys) { $script:lebensmittelKennungen[[string]$script:sprachDaten['lebensmittel'][$n]] = $n } }
    }
    if ($script:lebensmittelKennungen.ContainsKey($text)) { $script:lebensmittelKennungen[$text] } else { $text }
}
# Übersetzt die Beschriftungen in einer Fensterbeschreibung.
$script:XamlTexte = '(?<=\s)(Text|Content|Header|ToolTip|Title|AutomationProperties\.Name)="([^"{][^"]*)"'
function Convert-Xaml([string]$xaml) {
    if ($script:sprache -eq 'de') { return $xaml }
    [regex]::Replace($xaml, $script:XamlTexte, {
        param($m)
        $t = [Net.WebUtility]::HtmlDecode($m.Groups[2].Value)
        if ($t -notmatch '\p{L}{2}') { return $m.Value }
        "$($m.Groups[1].Value)=`"$([Security.SecurityElement]::Escape((L $t)))`""
    })
}
# "Hund & Katze" -> " hund katze ": Vergleichsform für Stichworte, ohne Akzente, Umlaute ausgeschrieben
function ConvertTo-Suchform([string]$text) {
    $t = $text.ToLower().Replace('ä', 'ae').Replace('ö', 'oe').Replace('ü', 'ue').Replace('ß', 'ss').Replace('ł', 'l').Normalize('FormD') -replace '\p{Mn}', ''
    ' ' + ($t -replace '[^\p{L}\p{Nd}]+', ' ').Trim() + ' '
}
function Test-Schriftzeichen([string]$text) { $text -match '\p{IsCJKUnifiedIdeographs}' }

Set-Sprache 'de'