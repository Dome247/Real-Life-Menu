# Farben, fertige Designs und Hintergrundmuster. Alle Fenster teilen sich $script:farben,
# deshalb wirkt jede Änderung sofort überall.

$script:Designs = [ordered]@{
    'Hexer'     = @{ hinten = @('#241C16', '#0E0B09'); schrift = '#E6DAC2'; akzent = '#CDA55A'; zier = 'Palatino Linotype' }
    'Nacht'     = @{ hinten = @('#1B2026'); schrift = '#F1EBDD'; akzent = '#E3B341' }
    'Pergament' = @{ hinten = @('#F3E6C4', '#E2CC98'); schrift = '#3B2A16'; akzent = '#8A3B12'; zier = 'Palatino Linotype' }
    'Wald'      = @{ hinten = @('#1F3A2A', '#0F1C15'); schrift = '#EAF0E2'; akzent = '#D9B85C' }
    'Ozean'     = @{ hinten = @('#12384F', '#0B1726'); schrift = '#E6F0F5'; akzent = '#5EC8D8' }
    'Abendrot'  = @{ hinten = @('#552540', '#1E1426'); schrift = '#F7E9E4'; akzent = '#F2A65A' }
    'Hell'      = @{ hinten = @('#FAFAF8'); schrift = '#22262B'; akzent = '#2F6FB5' }
}
$script:Muster = 'Keins', 'Punkte', 'Linien', 'Karo', 'Sterne'
# Enthält auch den schlanken Scrollbalken, der für beide Fenster gilt.
$script:farben = [Windows.Markup.XamlReader]::Parse(@"
<ResourceDictionary xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml">
  <Style TargetType="ScrollBar">
    <Setter Property="Width" Value="10"/><Setter Property="MinWidth" Value="10"/>
    <Setter Property="Template"><Setter.Value>
      <ControlTemplate TargetType="ScrollBar">
        <Track x:Name="PART_Track" IsDirectionReversed="True">
          <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb">
            <Border Background="{DynamicResource Rand}" CornerRadius="3" Margin="3,0,1,0"/>
          </ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
        </Track>
      </ControlTemplate>
    </Setter.Value></Setter>
  </Style>
  <Style x:Key="Balken" TargetType="ProgressBar">
    <Setter Property="Background" Value="{DynamicResource Rand}"/><Setter Property="Foreground" Value="{DynamicResource Fertig}"/>
    <Setter Property="Template"><Setter.Value>
      <ControlTemplate TargetType="ProgressBar">
        <Grid><Border x:Name="PART_Track" Background="{TemplateBinding Background}" CornerRadius="3"/>
          <Border x:Name="PART_Indicator" Background="{TemplateBinding Foreground}" CornerRadius="3" HorizontalAlignment="Left"/></Grid>
      </ControlTemplate>
    </Setter.Value></Setter>
  </Style>
</ResourceDictionary>
"@)

$script:einst = @{ links = $null; oben = $null; vorn = $false; design = 'Nacht'; muster = 'Keins'; hinten = ''; schrift = ''; akzent = ''; deckkraft = 94; karte = $true; wetter = $true; startort = ''; zoom = 14; verfolgt = ''; gourmet = $true; gourmetRegion = ''; kiAnbieter = 'Claude'; modellClaude = ''; modellChatGPT = ''; modellDeepSeek = ''; logoAuto = $false; sprache = ''; handy = $false; handyKalender = @(); karteAus = @(); karteWeg = @(); karteAuf = @() }
$script:EinstDatei = Join-Path (Split-Path $script:QuestDatei) 'einstellungen.json'

function Read-Einstellungen {
    try { $s = ConvertFrom-Json ([IO.File]::ReadAllText($script:EinstDatei)) } catch { return }
    foreach ($p in $s.PSObject.Properties) { if ($script:einst.ContainsKey($p.Name)) { $script:einst[$p.Name] = $p.Value } }
    if (-not $script:Designs.Contains([string]$script:einst.design)) { $script:einst.design = 'Nacht' }
    if ($script:einst.muster -notin $script:Muster) { $script:einst.muster = 'Keins' }
    foreach ($k in 'hinten', 'schrift', 'akzent') { if ($script:einst[$k] -notmatch '^#[0-9A-Fa-f]{6}$') { $script:einst[$k] = '' } }
    $d = 0; if (-not [int]::TryParse([string]$script:einst.deckkraft, [ref]$d)) { $d = 94 }
    $z = 0; if (-not [int]::TryParse([string]$script:einst.zoom, [ref]$z)) { $z = 14 }
    $script:einst.zoom = [Math]::Min(17, [Math]::Max(9, $z)); $script:einst.startort = [string]$script:einst.startort
    $script:einst.deckkraft = [Math]::Min(100, [Math]::Max(50, $d))
}
function Save-Einstellungen {
    try { [IO.File]::WriteAllText($script:EinstDatei, (ConvertTo-Json $script:einst)) } catch { }
}

function ConvertTo-Farbe([string]$hex) { [Windows.Media.ColorConverter]::ConvertFromString($hex) }
function Merge-Farbe($a, $b, [double]$anteilB) {
    $m = foreach ($k in 'R', 'G', 'B') { [byte][Math]::Round($a.$k * (1 - $anteilB) + $b.$k * $anteilB) }
    [Windows.Media.Color]::FromRgb($m[0], $m[1], $m[2])
}
function Get-Helligkeit($f) {
    $w = foreach ($k in 'R', 'G', 'B') { $c = $f.$k / 255; if ($c -le 0.04045) { $c / 12.92 } else { [Math]::Pow(($c + 0.055) / 1.055, 2.4) } }
    0.2126 * $w[0] + 0.7152 * $w[1] + 0.0722 * $w[2]
}
function Get-Kontrast($a, $b) {
    $x = Get-Helligkeit $a; $y = Get-Helligkeit $b
    ([Math]::Max($x, $y) + 0.05) / ([Math]::Min($x, $y) + 0.05)
}
function New-Pinsel($farbe, [byte]$alpha = 255) {
    New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromArgb($alpha, $farbe.R, $farbe.G, $farbe.B))
}
function New-Hintergrund([string[]]$hex, [double]$deckkraft = 1) {
    $p = if ($hex.Count -gt 1) { New-Object Windows.Media.LinearGradientBrush (ConvertTo-Farbe $hex[0]), (ConvertTo-Farbe $hex[1]), 70.0 }
    else { New-Pinsel (ConvertTo-Farbe $hex[0]) }
    $p.Opacity = $deckkraft
    $p
}
function New-Musterpinsel([string]$art, $farbe) {
    $formen = switch ($art) {
        'Punkte' { 20, 'M9,10 a1,1 0 1 0 2,0 a1,1 0 1 0 -2,0', '#38' }
        'Linien' { 26, 'M0,25 H26 V26 H0 Z', '#20' }
        'Karo'   { 22, 'M0,21 H22 V22 H0 Z M21,0 H22 V21 H21 Z', '#18' }
        'Sterne' { 90, 'M14,10 L15,13 L18,14 L15,15 L14,18 L13,15 L10,14 L13,13 Z M62,38 L63.4,42.6 L68,44 L63.4,45.4 L62,50 L60.6,45.4 L56,44 L60.6,42.6 Z M30,66 a1,1 0 1 0 2,0 a1,1 0 1 0 -2,0 M80,8 a1,1 0 1 0 2,0 a1,1 0 1 0 -2,0 M78,76 L79,78 L81,79 L79,80 L78,82 L77,80 L75,79 L77,78 Z', '#38' }
        default  { return [Windows.Media.Brushes]::Transparent }
    }
    $g = New-Object Windows.Media.GeometryDrawing (New-Pinsel $farbe ([Convert]::ToByte($formen[2].Substring(1), 16))), $null, ([Windows.Media.Geometry]::Parse($formen[1]))
    $p = New-Object Windows.Media.DrawingBrush $g
    $r = New-Object Windows.Rect 0, 0, $formen[0], $formen[0]
    $p.TileMode = 'Tile'; $p.ViewportUnits = 'Absolute'; $p.Viewport = $r; $p.ViewboxUnits = 'Absolute'; $p.Viewbox = $r
    $p
}

# Aktuelle Farben: Design, überschrieben von selbst gewählten.
function Get-Palette {
    $d = $script:Designs[[string]$script:einst.design]
    @{
        hinten  = [string[]]$(if ($script:einst.hinten) { $script:einst.hinten } else { $d.hinten })
        schrift = [string]$(if ($script:einst.schrift) { $script:einst.schrift } else { $d.schrift })
        akzent  = [string]$(if ($script:einst.akzent) { $script:einst.akzent } else { $d.akzent })
    }
}

# PSObject.BaseObject: WPF nimmt in Ressourcen nur das reine Objekt, nicht die PowerShell-Hülle.
function Set-Ressource([string]$name, $wert) { $script:farben[$name] = $wert.PSObject.BaseObject }

function Update-Farben {
    $p = Get-Palette
    $h = ConvertTo-Farbe $p.hinten[0]
    if ($p.hinten.Count -gt 1) { $h = Merge-Farbe $h (ConvertTo-Farbe $p.hinten[1]) 0.5 }
    $s = ConvertTo-Farbe $p.schrift; $a = ConvertTo-Farbe $p.akzent
    $dunkel = (Get-Helligkeit $h) -lt 0.18
    Set-Ressource 'Hinter' (New-Hintergrund $p.hinten ($script:einst.deckkraft / 100))
    Set-Ressource 'HinterFest' (New-Hintergrund $p.hinten)
    Set-Ressource 'Muster' (New-Musterpinsel $script:einst.muster $s)
    Set-Ressource 'Schrift' (New-Pinsel $s)
    Set-Ressource 'Leise' (New-Pinsel (Merge-Farbe $s $h 0.25))
    Set-Ressource 'Akzent' (New-Pinsel $a)
    Set-Ressource 'Feld' (New-Pinsel (Merge-Farbe $h $s 0.08))
    Set-Ressource 'Rand' (New-Pinsel (Merge-Farbe $h $s 0.28))
    Set-Ressource 'Hover' (New-Pinsel $s 34)
    Set-Ressource 'Fertig' (New-Pinsel (ConvertTo-Farbe $(if ($dunkel) { '#8FBF7A' } else { '#3A6E27' })))
    Set-Ressource 'Bonus' (New-Pinsel (ConvertTo-Farbe $(if ($dunkel) { '#8EC5E8' } else { '#1B557D' })))
    Set-Ressource 'Fehler' (New-Pinsel (ConvertTo-Farbe $(if ($dunkel) { '#F0907F' } else { '#A32A18' })))
    Set-Ressource 'Kartenton' (New-Pinsel $h $(if ($dunkel) { 40 } else { 15 }))
    $zier = $script:Designs[[string]$script:einst.design].zier
    Set-Ressource 'Zier' (New-Object Windows.Media.FontFamily $(if ($zier) { "$zier, Georgia" } else { 'Segoe UI' }))
    $script:lesbar = (Get-Kontrast $s $h) -ge 4.5 -and (Get-Kontrast $a $h) -ge 3
}

function Set-Farbe($element, [string]$schluessel) {
    $element.SetResourceReference([Windows.Documents.TextElement]::ForegroundProperty, $schluessel)
}

function Select-EigeneFarbe([string]$start) {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $d = New-Object System.Windows.Forms.ColorDialog
    $d.FullOpen = $true; $d.Color = [System.Drawing.ColorTranslator]::FromHtml($start)
    if ($d.ShowDialog() -eq 'OK') { '#{0:X2}{1:X2}{2:X2}' -f $d.Color.R, $d.Color.G, $d.Color.B }
}
