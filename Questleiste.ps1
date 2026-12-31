# Das Fenster auf dem Desktop. -Bild <pfad.png> speichert nur eine Ansicht und beendet sich.
param([string]$Bild, [ValidateSet('Leiste', 'Quests', 'Kalender', 'Karte', 'Glossar', 'Chronik', 'Gourmet', 'Optionen')][string]$Ansicht = 'Leiste', [switch]$Optionen)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
. (Join-Path $PSScriptRoot 'questlib.ps1')
# Die Sprache muss feststehen, bevor die anderen Dateien ihre Texte anlegen.
$einstDatei = Join-Path (Split-Path $script:QuestDatei) 'einstellungen.json'
$gewaehlt = ''; try { $gewaehlt = [string](ConvertFrom-Json ([IO.File]::ReadAllText($einstDatei))).sprache } catch { }
Set-Sprache $gewaehlt
. (Join-Path $PSScriptRoot 'Design.ps1')
. (Join-Path $PSScriptRoot 'Karte.ps1')
. (Join-Path $PSScriptRoot 'Weltkarte.ps1')
. (Join-Path $PSScriptRoot 'Wetter.ps1')
. (Join-Path $PSScriptRoot 'Questbuch.ps1')
. (Join-Path $PSScriptRoot 'Zeiten.ps1')
. (Join-Path $PSScriptRoot 'Wiederholung.ps1')
. (Join-Path $PSScriptRoot 'Kategorien.ps1')
. (Join-Path $PSScriptRoot 'Gourmet.ps1')
. (Join-Path $PSScriptRoot 'Gourmetspiel.ps1')
. (Join-Path $PSScriptRoot 'Foto.ps1')
. (Join-Path $PSScriptRoot 'Ki.ps1')
. (Join-Path $PSScriptRoot 'Questbild.ps1')
. (Join-Path $PSScriptRoot 'Bildauswahl.ps1')
. (Join-Path $PSScriptRoot 'Sprachbefehl.ps1')
. (Join-Path $PSScriptRoot 'Diktat.ps1')
. (Join-Path $PSScriptRoot 'Rezension.ps1')
. (Join-Path $PSScriptRoot 'Handy.ps1')
. (Join-Path $PSScriptRoot 'Handyapp.ps1')

# Nur eine Leiste gleichzeitig: ein zweiter Start holt die laufende nach vorn.
$neuErstellt = $false
$name = if ($env:QUEST_DATEI) { 'Local\QuestleisteTest' } else { 'Local\QuestleisteFenster' }
$signal = New-Object System.Threading.EventWaitHandle($false, 'AutoReset', $name, [ref]$neuErstellt)
if (-not $neuErstellt -and -not $Bild) { [void]$signal.Set(); return }

$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="RL Menu" Width="360" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True"
        Background="Transparent" ShowInTaskbar="False" ResizeMode="NoResize" FontFamily="Segoe UI" FontSize="14"
        Foreground="{DynamicResource Schrift}" UseLayoutRounding="True">
  <Window.Resources>
    <Style x:Key="Knopf" TargetType="Button">
      <Setter Property="Foreground" Value="{DynamicResource Leise}"/>
      <Setter Property="Width" Value="28"/><Setter Property="Height" Value="28"/>
      <Setter Property="FontFamily" Value="Segoe MDL2 Assets"/><Setter Property="FontSize" Value="11"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="b" Background="Transparent" CornerRadius="4">
            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center" Margin="{TemplateBinding Padding}"/>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="Quest" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/><Setter Property="VerticalAlignment" Value="Top"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="CheckBox">
          <Border x:Name="feld" Background="Transparent" CornerRadius="4" Width="32" Height="32">
            <Grid>
              <Border x:Name="raute" Width="13" Height="13" BorderBrush="{DynamicResource Akzent}" BorderThickness="1.5" Background="Transparent"
                      HorizontalAlignment="Left" VerticalAlignment="Top" Margin="9,10,0,0" RenderTransformOrigin="0.5,0.5">
                <Border.RenderTransform><RotateTransform Angle="45"/></Border.RenderTransform>
              </Border>
              <TextBlock x:Name="haken" Text="&#xE73E;" FontFamily="Segoe MDL2 Assets" FontSize="15" Foreground="{DynamicResource Fertig}"
                         Margin="8,9,0,0" Visibility="Collapsed"/>
            </Grid>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="feld" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="feld" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
            <Trigger Property="IsChecked" Value="True">
              <Setter TargetName="raute" Property="Visibility" Value="Collapsed"/>
              <Setter TargetName="haken" Property="Visibility" Value="Visible"/>
            </Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="QuestText" TargetType="Button">
      <Setter Property="Foreground" Value="{DynamicResource Schrift}"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="feld" Background="Transparent" CornerRadius="4" Padding="4,6,6,6"><ContentPresenter/></Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="feld" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="feld" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
  </Window.Resources>
  <Border Background="{DynamicResource Hinter}" BorderBrush="{DynamicResource Rand}" BorderThickness="1" CornerRadius="8">
  <Border Background="{DynamicResource Muster}" CornerRadius="8">
    <DockPanel Margin="14,12,14,14">
      <Grid x:Name="Kopf" DockPanel.Dock="Top" Background="Transparent" Cursor="SizeAll">
        <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <StackPanel Margin="6,0,0,0">
          <TextBlock x:Name="TagName" FontFamily="{DynamicResource Zier}" FontSize="21" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}"/>
          <TextBlock x:Name="TagDatum" Foreground="{DynamicResource Leise}" FontSize="13"/>
        </StackPanel>
        <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Top">
          <Button x:Name="Zurueck" Style="{StaticResource Knopf}" Content="&#xE76B;" ToolTip="Tag zurück"/>
          <Button x:Name="Heute" Style="{StaticResource Knopf}" Content="&#xE80F;" FontSize="13" ToolTip="Zurück zu heute"/>
          <Button x:Name="Vor" Style="{StaticResource Knopf}" Content="&#xE76C;" ToolTip="Tag vor"/>
          <Button x:Name="Kalender" Style="{StaticResource Knopf}" Content="&#xE787;" FontSize="13" ToolTip="Kalender"/>
          <Button x:Name="Quests" Style="{StaticResource Knopf}" Content="&#xE82D;" FontSize="13" ToolTip="Questbuch und Glossar"/>
          <Button x:Name="Pin" Style="{StaticResource Knopf}" Content="&#xE718;" FontSize="13" ToolTip="Immer im Vordergrund"/>
          <Button x:Name="Zu" Style="{StaticResource Knopf}" Content="&#xE8BB;" ToolTip="Schließen"/>
        </StackPanel>
      </Grid>
      <Grid DockPanel.Dock="Top" Margin="6,10,6,4">
        <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <ProgressBar x:Name="Balken" Height="4" Minimum="0" Background="{DynamicResource Rand}" Foreground="{DynamicResource Fertig}" BorderThickness="0" VerticalAlignment="Center"/>
        <TextBlock x:Name="Stand" Grid.Column="1" Margin="10,0,0,0" FontSize="12" Foreground="{DynamicResource Leise}"/>
      </Grid>
      <DockPanel DockPanel.Dock="Bottom" Margin="6,0,6,0">
        <Button x:Name="Rueck" DockPanel.Dock="Right" Style="{StaticResource Knopf}" Content="&#xE7A7;" FontSize="13" VerticalAlignment="Top" Margin="6,4,3,0" ToolTip="Rückgängig" AutomationProperties.Name="Rückgängig" Visibility="Collapsed"/>
        <TextBlock x:Name="Meldung" Foreground="{DynamicResource Fehler}" FontSize="12.5" TextWrapping="Wrap" Margin="0,8,0,0" Visibility="Collapsed"/>
      </DockPanel>
      <StackPanel x:Name="Wetter" DockPanel.Dock="Top" Margin="6,8,6,0" Visibility="Collapsed">
        <DockPanel x:Name="WetterKopf" Background="Transparent">
          <TextBlock x:Name="WetterBild" FontFamily="Segoe UI Symbol" FontSize="25" Foreground="{DynamicResource Akzent}" VerticalAlignment="Center" Margin="0,0,8,0"/>
          <TextBlock x:Name="WetterGrad" FontFamily="{DynamicResource Zier}" FontSize="25" VerticalAlignment="Center" Margin="0,0,12,0"/>
          <StackPanel VerticalAlignment="Center">
            <TextBlock x:Name="WetterText" FontSize="13" TextWrapping="Wrap"/>
            <TextBlock x:Name="WetterWerte" FontSize="12.5" TextWrapping="Wrap" Foreground="{DynamicResource Leise}"/>
          </StackPanel>
        </DockPanel>
        <TextBlock x:Name="WetterAnziehen" FontSize="12.5" TextWrapping="Wrap" Margin="0,6,0,0" ToolTip="Kleidung für die nächsten acht Stunden"/>
        <StackPanel x:Name="WetterHinweise"/>
      </StackPanel>
      <StackPanel x:Name="Karte" DockPanel.Dock="Top" Margin="6,10,6,0">
        <Grid x:Name="KarteFeld" HorizontalAlignment="Center">
          <Grid.ColumnDefinitions><ColumnDefinition Width="34"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="34"/></Grid.ColumnDefinitions>
          <Grid x:Name="KarteKnopf" Grid.Column="1" Width="188" Height="188" Background="Transparent" Cursor="Hand" AutomationProperties.Name="Große Karte öffnen">
            <Ellipse Fill="{DynamicResource Feld}" Margin="4"/>
            <Canvas x:Name="KarteBild" Width="176" Height="176" ClipToBounds="False">
              <Canvas.Clip><EllipseGeometry Center="88,88" RadiusX="88" RadiusY="88"/></Canvas.Clip>
            </Canvas>
            <Ellipse Stroke="{DynamicResource HinterFest}" StrokeThickness="8"/>
            <Ellipse Stroke="{DynamicResource Akzent}" StrokeThickness="2.5" Margin="2"/>
            <Canvas Width="176" Height="176">
              <Grid x:Name="KarteNord" Width="20" Height="20" Margin="-10,-10,0,0">
                <Ellipse Fill="{DynamicResource HinterFest}" Stroke="{DynamicResource Akzent}" StrokeThickness="1.5"/>
                <TextBlock Text="N" FontSize="11" FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
              </Grid>
            </Canvas>
          </Grid>
          <StackPanel Grid.Column="2" VerticalAlignment="Bottom">
            <Button x:Name="Naeher" Style="{StaticResource Knopf}" Content="&#xE710;" ToolTip="Näher ran" AutomationProperties.Name="Näher ran"/>
            <Button x:Name="Weiter" Style="{StaticResource Knopf}" Content="&#xE738;" ToolTip="Weiter weg" AutomationProperties.Name="Weiter weg"/>
          </StackPanel>
          <TextBlock Grid.ColumnSpan="3" Text="© OpenMapTiles © OpenStreetMap" FontSize="10" Foreground="{DynamicResource Leise}" HorizontalAlignment="Center" VerticalAlignment="Bottom" Margin="0,0,0,-14"/>
        </Grid>
        <TextBlock x:Name="KarteInfo" FontSize="12.5" TextAlignment="Center" TextWrapping="Wrap" Margin="0,16,0,0"/>
        <Button x:Name="KarteEinrichten" Style="{StaticResource Knopf}" FontFamily="Segoe UI" FontSize="12.5" Width="Auto" Content="Minimap: Startort festlegen" Foreground="{DynamicResource Akzent}"/>
      </StackPanel>
      <Border x:Name="Lauf" DockPanel.Dock="Top" Margin="6,12,6,0" Padding="12,8,8,6" BorderBrush="{DynamicResource Akzent}" BorderThickness="1" CornerRadius="5" Background="{DynamicResource Feld}" Visibility="Collapsed">
        <StackPanel>
          <DockPanel>
            <TextBlock x:Name="LaufZeit" DockPanel.Dock="Right" FontFamily="{DynamicResource Zier}" FontSize="19" Margin="10,0,4,0" VerticalAlignment="Center"/>
            <StackPanel>
              <TextBlock x:Name="LaufTitel" TextTrimming="CharacterEllipsis" FontWeight="SemiBold" Cursor="Hand"/>
              <TextBlock x:Name="LaufStand" FontSize="12.5" Foreground="{DynamicResource Leise}"/>
            </StackPanel>
          </DockPanel>
          <WrapPanel Margin="-8,4,0,0">
            <Button x:Name="LaufPause" Style="{StaticResource Knopf}" FontFamily="Segoe UI" FontSize="13" Width="Auto" Padding="8,0" Foreground="{DynamicResource Akzent}"/>
            <Button x:Name="LaufFertig" Style="{StaticResource Knopf}" FontFamily="Segoe UI" FontSize="13" Width="Auto" Padding="8,0" Content="Beenden" Foreground="{DynamicResource Fertig}"/>
            <Button x:Name="LaufWeg" Style="{StaticResource Knopf}" FontFamily="Segoe UI" FontSize="13" Width="Auto" Padding="8,0" Content="Abbrechen"/>
          </WrapPanel>
        </StackPanel>
      </Border>
      <Grid DockPanel.Dock="Bottom" Margin="6,10,6,0">
        <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <Button x:Name="Mikro" Grid.Column="1" Style="{StaticResource Knopf}" Content="&#xE720;" FontSize="16" Foreground="{DynamicResource Akzent}"
                Width="34" Height="34" Margin="6,0,0,0" ToolTip="Befehl sprechen" AutomationProperties.Name="Befehl sprechen"/>
        <TextBox x:Name="Eingabe" Background="{DynamicResource Feld}" Foreground="{DynamicResource Schrift}" CaretBrush="{DynamicResource Schrift}" BorderBrush="{DynamicResource Rand}" Padding="7,6"
                 AutomationProperties.Name="Neue Quest"/>
        <TextBlock x:Name="Hinweis" Text="Sag oder schreib, was ich tun soll" Foreground="{DynamicResource Leise}" Margin="11,0,0,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
      </Grid>
      <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="Liste"/></ScrollViewer>
    </DockPanel>
  </Border>
  </Border>
</Window>
'@
$fenster = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml](Convert-Xaml $xaml))))
# Das Zauberbuch erscheint in der Taskleiste und beim Wechseln der Fenster.
$script:zeichen = try { [Windows.Media.Imaging.BitmapFrame]::Create([Uri](Join-Path $PSScriptRoot 'zeichen.ico'), 'None', 'OnLoad') } catch { $null }
if ($script:zeichen) { $fenster.Icon = $script:zeichen }
Read-Einstellungen
Update-Farben
$fenster.Resources.MergedDictionaries.Add($script:farben)
$ui = @{}
foreach ($n in 'Kopf', 'TagName', 'TagDatum', 'Zurueck', 'Heute', 'Vor', 'Kalender', 'Quests', 'Rueck', 'Wetter', 'WetterKopf', 'WetterBild', 'WetterGrad', 'WetterText', 'WetterWerte', 'WetterAnziehen', 'WetterHinweise', 'Karte', 'KarteKnopf', 'KarteFeld', 'KarteBild', 'KarteNord', 'KarteInfo', 'KarteEinrichten', 'Naeher', 'Weiter', 'Pin', 'Zu', 'Balken', 'Stand', 'Meldung', 'Eingabe', 'Hinweis', 'Liste', 'Mikro', 'Lauf', 'LaufTitel', 'LaufStand', 'LaufZeit', 'LaufPause', 'LaufFertig', 'LaufWeg') { $ui[$n] = $fenster.FindName($n) }

$script:heute = (Get-Date).Date
$script:tag = $script:heute
$script:stempel = $null
$script:minute = -1
$script:meldungBis = [datetime]::MinValue

function New-Text([string]$text, [string]$farbe, [double]$groesse = 14) {
    $t = New-Object Windows.Controls.TextBlock
    $t.Text = $text; $t.TextWrapping = 'Wrap'; $t.FontSize = $groesse
    if ($farbe) { Set-Farbe $t $farbe }
    $t
}

function Show-Meldung([string]$text, [string]$farbe = 'Fehler') {
    Set-Farbe $ui.Meldung $farbe
    $ui.Rueck.Visibility = 'Collapsed'
    if ($text) { $script:meldungBis = (Get-Date).AddSeconds(60) }
    $ui.Meldung.Text = $text
    $ui.Meldung.Visibility = if ($text) { 'Visible' } else { 'Collapsed' }
    if ($script:buch) { $bu.Meldung.Text = $text; Set-Farbe $bu.Meldung $farbe; $bu.Meldung.Visibility = $ui.Meldung.Visibility }
}

# Führt eine Aktion aus, zeigt Fehler im Fenster statt abzustürzen und zeichnet neu.
function Invoke-Aktion([scriptblock]$aktion) {
    $fehler = ''
    Show-Meldung ''
    try { & $aktion } catch { $fehler = $_.Exception.Message }
    $script:buchStand = ''
    Update-Leiste
    if ($fehler) { Show-Meldung $fehler }
}

function Get-Dauertext([timespan]$s) {
    if ($s.TotalMinutes -lt 60) { return (L "in {0} Min." $([Math]::Ceiling($s.TotalMinutes))) }
    (L "in {0} Std. {1} Min." $([Math]::Floor($s.TotalHours)) $($s.Minutes))
}

function New-Menuepunkt($menue, [string]$text, $daten, [scriptblock]$klick) {
    $p = New-Object Windows.Controls.MenuItem
    $p.Header = $text; $p.Tag = $daten; $p.Add_Click($klick)
    [void]$menue.Items.Add($p)
}

function Switch-Termin([string]$id, [bool]$an) { Invoke-Aktion { Edit-Quests { param($l) Set-Termin ($l | Where-Object { $_.id -eq $id }) $an } } }
# Aufgabe oder Termin? Nach dem Abhaken neu fällige Quests und das Notizbuch haben keinen festen Tag.
function Test-ArtWaehlbar($q) { [bool]($q.datum -and $q.wiederholung -ne 'nachErledigung') }
function Add-ArtMenue($menue, $q) {
    $ist = Test-Termin $q
    foreach ($wahl in @($false, $(if ($q.wiederholung) { (L 'Aufgabe: an jedem ihrer Tage') } else { (L 'Aufgabe: bleibt stehen bis zum Abhaken') })), @($true, (L 'Termin: gilt nur an seinem Tag'))) {
        New-Menuepunkt $menue $wahl[1] @($q.id, $wahl[0]) { Switch-Termin $this.Tag[0] $this.Tag[1] }
        $menue.Items[$menue.Items.Count - 1].IsChecked = $wahl[0] -eq $ist
    }
}
function Set-QuestDatum([string]$id, [string]$datum) {
    Edit-Quests {
        param($l)
        $q = $l | Where-Object { $_.id -eq $id }
        if (-not $q) { throw (L 'Diese Quest gibt es nicht mehr.') }
        $q.datum = $datum
        if (-not $datum) { $q.zeit = '' }   # im Notizbuch ergibt eine Uhrzeit keinen Sinn
    }
}

function Remove-MitFrage([string]$id, [string]$titel) {
    if ([Windows.MessageBox]::Show((L "»{0}« löschen?" $titel), 'Real Life Menu', 'YesNo', 'Question') -eq 'Yes') {
        Invoke-Aktion { Edit-Quests { param($ql, $gl) $x = $ql | Where-Object { $_.id -eq $id }; if ($x) { Remove-Quest $ql $x } else { [void]$gl.Remove(($gl | Where-Object { $_.id -eq $id })) } } }
    }
}

function Get-ErsteZeile([string]$text) {
    $z = ($text.Trim() -split "\r?\n")[0]
    if ($z.Length -gt 80) { $z.Substring(0, 78).TrimEnd() + ' …' } elseif ($z -ne $text.Trim()) { "$z …" } else { $z }
}

# Auswahl der Wiederholung, für Rechtsklick-Menü und Questbuch
function Add-WiederholMenue($menue, $q) {
    $wahl = { $id = $this.Tag[0]; $art = $this.Tag[1]; $ab = $this.Tag[2]
        Invoke-Aktion { Edit-Quests { param($l) $x = $l | Where-Object { $_.id -eq $id }; if (Test-Zeitraum $x) { $x.bis = '' }; Set-Wiederholung $x $art $ab } } }
    foreach ($w in @((L 'Einmalig'), ''), @((L 'Täglich'), 'taeglich'), @((L 'Werktags'), 'werktags'), @((L 'Wöchentlich'), 'woechentlich'), @((L 'Monatlich'), 'monatlich'), @((L 'Jährlich, z. B. Geburtstage'), 'jaehrlich')) {
        New-Menuepunkt $menue $w[0] @($q.id, $w[1], 0) $wahl
        $menue.Items[$menue.Items.Count - 1].IsChecked = [string]$q.wiederholung -eq $w[1] -and [int]$q.abstand -le 1 -and -not (Test-Zeitraum $q)
    }
    New-Menuepunkt $menue (L 'Über mehrere Tage …') $q.id { Show-Wiederholung $this.Tag $true }
    $menue.Items[$menue.Items.Count - 1].IsChecked = Test-Zeitraum $q
    $nach = New-Object Windows.Controls.MenuItem; $nach.Header = (L 'Nach dem Abhaken wieder in'); $nach.IsChecked = $q.wiederholung -eq 'nachErledigung'
    foreach ($n in 1, 2, 3, 4, 5, 7, 10, 14, 30) {
        New-Menuepunkt $nach $(if ($n -eq 1) { (L '1 Tag') } else { (L "{0} Tagen" $n) }) @($q.id, 'nachErledigung', $n) $wahl
        $nach.Items[$nach.Items.Count - 1].IsChecked = $q.wiederholung -eq 'nachErledigung' -and $q.abstand -eq $n
    }
    [void]$menue.Items.Add($nach)
    New-Menuepunkt $menue (L 'Eigener Abstand, z. B. alle 3 Wochen …') $q.id { Show-Wiederholung $this.Tag }
    $menue.Items[$menue.Items.Count - 1].IsChecked = (Test-FesteSerie $q) -and $q.abstand -gt 1
}

function New-Zeile($e, [bool]$naechster, [datetime]$zeilenTag) {
    $q = $e.quest
    $box = New-Object Windows.Controls.CheckBox
    $box.Style = $fenster.FindResource('Quest'); $box.IsChecked = $e.fertig; $box.Tag = @($q.id, $zeilenTag)
    [Windows.Automation.AutomationProperties]::SetName($box, "$($q.zeit) $($q.titel)".Trim())

    $inhalt = New-Object Windows.Controls.StackPanel
    $kopf = New-Text '' 'Schrift'
    if ($q.zeit) {
        $z = New-Object Windows.Documents.Run "$($q.zeit)  "
        Set-Farbe $z 'Akzent'; $z.FontWeight = 'SemiBold'
        $kopf.Inlines.Add($z)
    }
    if ($q.id -eq $script:einst.verfolgt -and -not $e.fertig) {
        $v = New-Object Windows.Documents.Run ([string][char]0xE707 + ' ')
        $v.FontFamily = 'Segoe MDL2 Assets'; $v.FontSize = 12; Set-Farbe $v 'Akzent'; $kopf.Inlines.Add($v)
    }
    $r = New-Object Windows.Documents.Run $q.titel
    if ($e.fertig) { $r.TextDecorations = [Windows.TextDecorations]::Strikethrough }
    $kopf.Inlines.Add($r)
    [void]$inhalt.Children.Add($kopf)

    $unten = @()
    if ($naechster) { $unten += Get-Dauertext ((Get-Date).Date + [timespan]$q.zeit - (Get-Date)) }
    if ($q.wiederholung -eq 'nachErledigung' -and $e.fertig -and [string]::CompareOrdinal($q.datum, (ConvertTo-Tag $script:heute)) -gt 0) { $unten += (L 'wieder am ') + (ConvertFrom-Tag $q.datum).ToString((L 'ddd, d. MMM'), $script:Kultur) }
    if (-not $e.fertig -and -not $q.wiederholung -and $q.datum -and [string]::CompareOrdinal($q.datum, (ConvertTo-Tag $script:heute)) -lt 0 -and -not (Test-Termin $q)) { $unten += (L 'seit ') + (ConvertFrom-Tag $q.datum).ToString((L 'ddd, d. MMM'), $script:Kultur) }
    $offeneZeit = Get-OffeneZeit $script:zeiten $q.id; if ($offeneZeit.stand -eq 'pause') { $unten += (L 'pausiert bei {0}' (Get-Zeittext (Get-Zeitsumme $offeneZeit 0))) }
    $unten += @(Get-AngabenTexte $q | Where-Object { $_ })
    if ($q.notiz) { $unten += Get-ErsteZeile $q.notiz }
    if ($unten) { [void]$inhalt.Children.Add((New-Text ($unten -join ' · ') 'Leise' 12.5)) }
    # Nur das Symbol hakt ab, der Text öffnet die Quest im Questbuch.
    $oeffnen = New-Object Windows.Controls.Button
    $oeffnen.Style = $fenster.FindResource('QuestText'); $oeffnen.Content = $inhalt; $oeffnen.Tag = $q.id
    if ($e.fertig) { $oeffnen.Opacity = 0.55 }
    [Windows.Automation.AutomationProperties]::SetName($oeffnen, (L "{0} öffnen" $($q.titel)))
    $oeffnen.Add_Click({ Show-Quest $this.Tag })
    $zeile = New-Object Windows.Controls.DockPanel
    [void]$zeile.Children.Add($box)
    if ($e.bereich -ne 'Termine' -and -not $e.fertig -and $zeilenTag -eq $script:heute -and $q.id -ne $script:laufZeit.quest) { $start = New-Startknopf $q; [Windows.Controls.DockPanel]::SetDock($start, 'Right'); [void]$zeile.Children.Add($start) }
    [void]$zeile.Children.Add($oeffnen)

    $umschalten = {
        $id = $this.Tag[0]; $am = $this.Tag[1]; $fertig = [bool]$this.IsChecked
        Invoke-Aktion { Set-QuestFertig $id $fertig $am }
    }
    $box.Add_Checked($umschalten); $box.Add_Unchecked($umschalten)

    $menue = New-Object Windows.Controls.ContextMenu
    if (-not $q.erledigtAm -and -not $q.beendet) {
        if ($offeneZeit.stand -eq 'laeuft') { New-Menuepunkt $menue (L 'Pausieren') $q.id { Switch-Zeit $this.Tag 'pause' } } else { New-Menuepunkt $menue $(if ($offeneZeit) { (L 'Weitermachen') } else { (L 'Zeit messen') }) $q.id { Switch-Zeit $this.Tag 'start' } }
        if ($offeneZeit) { New-Menuepunkt $menue (L 'Beenden') $q.id { Stop-Zeit $this.Tag }; New-Menuepunkt $menue (L 'Zeitmessung abbrechen') $q.id { Remove-Zeit $this.Tag } }
    }
    if (-not (Test-FesteSerie $q) -and -not $e.fertig) {
        foreach ($ziel in @(@((L 'Auf heute legen'), 0), @((L 'Auf morgen verschieben'), 1), @((L 'Um eine Woche verschieben'), 7))) {
            New-Menuepunkt $menue $ziel[0] @($q.id, $ziel[1]) {
                $id = $this.Tag[0]; $neu = ConvertTo-Tag ($script:heute.AddDays($this.Tag[1]))
                Invoke-Aktion { Set-QuestDatum $id $neu }
            }
        }
        $folgt = $q.id -eq $script:einst.verfolgt
        New-Menuepunkt $menue $(if ($folgt) { (L 'Nicht mehr verfolgen') } else { (L 'Auf der Minimap verfolgen') }) $(if ($folgt) { '' } else { $q.id }) { Set-Verfolgt $this.Tag; Update-Leiste }
        New-Menuepunkt $menue (L 'Tag im Kalender wählen') $q.id { Start-Planung $this.Tag }
        if (-not $q.wiederholung) { New-Menuepunkt $menue (L 'Ins Notizbuch legen') $q.id { $id = $this.Tag; Invoke-Aktion { Set-QuestDatum $id '' } } }
    }
    if (-not $e.fertig -and (Test-ArtWaehlbar $q)) {
        $art = New-Object Windows.Controls.MenuItem; $art.Header = (L 'Art'); Add-ArtMenue $art $q; [void]$menue.Items.Add($art)
    }
    $wieder = New-Object Windows.Controls.MenuItem; $wieder.Header = (L 'Wiederholen')
    Add-WiederholMenue $wieder $q
    [void]$menue.Items.Add($wieder)
    New-Menuepunkt $menue $(if ($q.bonus) { (L 'Zur normalen Quest machen') } else { (L 'Zur Bonusquest machen') }) @($q.id, (-not $q.bonus)) {
        $id = $this.Tag[0]; $bonus = $this.Tag[1]
        Invoke-Aktion { Edit-Quests { param($l) $l | Where-Object { $_.id -eq $id } | Add-Member bonus $bonus -Force } }
    }
    New-Menuepunkt $menue $(if ($q.wiederholung) { (L 'Quest mit Wiederholung löschen') } else { (L 'Löschen') }) @($q.id, $q.titel) {
        Remove-MitFrage $this.Tag[0] $this.Tag[1]
    }
    $zeile.ContextMenu = $menue
    $zeile
}

function Add-TagesListe($ziel, $eintraege, [datetime]$tag, [string]$naechsteId) {
    $ziel.Children.Clear()
    $bereich = ''
    foreach ($e in $eintraege) {
        if ($e.bereich -ne $bereich) {
            $bereich = $e.bereich
            $u = New-Text (L $bereich) $(if ($bereich -eq 'Bonusquests') { 'Bonus' } else { 'Leise' }) 12.5; $u.FontWeight = 'SemiBold'; $u.Margin = '6,12,0,2'
            [void]$ziel.Children.Add($u)
        }
        [void]$ziel.Children.Add((New-Zeile $e ($naechsteId -and $e.quest.id -eq $naechsteId) $tag))
    }
    if (-not $eintraege) {
        $leer = New-Text (L 'Nichts geplant.') 'Leise'; $leer.Margin = '6,12,0,4'
        [void]$ziel.Children.Add($leer)
    }
}

function Update-Leiste {
    $jetzt = Get-Date
    if ($script:heute -ne $jetzt.Date) {
        # Neuer Tag: wer auf "heute" stand, rückt mit.
        if ($script:tag -eq $script:heute) { $script:tag = $jetzt.Date }
        $script:heute = $jetzt.Date
    }
    $script:minute = $jetzt.Minute
    $script:stempel = [IO.File]::GetLastWriteTimeUtc($script:QuestDatei)
    try { $alle = @(Get-Quests); $script:zeiten = @(Get-Zeiten) } catch { Show-Meldung (L "Aufgaben nicht lesbar: {0}" $($_.Exception.Message)); return }
    if ($jetzt -gt $script:meldungBis) { Show-Meldung '' }
    Update-NeueLogos $alle
    Update-Lauf $alle

    $abstand = ($script:tag - $script:heute).Days
    $ui.TagName.Text = switch ($abstand) { 0 { (L 'Heute') } 1 { (L 'Morgen') } -1 { (L 'Gestern') } default { $script:tag.ToString('dddd', $script:Kultur) } }
    $ui.TagDatum.Text = $script:tag.ToString($(if ([Math]::Abs($abstand) -le 1) { (L 'dddd, d. MMMM') } else { (L 'd. MMMM yyyy') }), $script:Kultur)
    $ui.Heute.Visibility = if ($abstand -eq 0) { 'Collapsed' } else { 'Visible' }

    $eintraege = @(Get-TagesQuests $alle $script:tag $script:heute -MitOffenen)
    $uhr = $jetzt.ToString('HH:mm', $script:Inv)
    $naechster = if ($abstand -eq 0) { $eintraege | Where-Object { $_.bereich -eq 'Termine' -and -not $_.fertig -and $_.quest.zeit -gt $uhr } | Select-Object -First 1 }
    Add-TagesListe $ui.Liste $eintraege $script:tag $naechster.quest.id

    $script:kartenQuests = @(Get-Glossarziel) + @($alle | Where-Object { $_.id -eq $script:einst.verfolgt -and -not $_.erledigtAm -and -not $_.beendet -and (Get-Zielort $_) }) +
        @($eintraege | Where-Object { -not $_.fertig -and $_.quest.id -ne $script:einst.verfolgt -and (Get-Zielort $_.quest) } | ForEach-Object { $_.quest })
    Update-Karte
    Update-Wetter

    # Ausblick: die nächsten drei Termine nach dem angezeigten Tag
    if ($abstand -eq 0) {
        Add-GourmetZeile $ui.Liste
        $bald = @(foreach ($i in 1..14) {
            $d = $script:heute.AddDays($i)
            foreach ($e in @(Get-TagesQuests $alle $d $script:heute)) {
                if (-not $e.fertig -and (Test-Ausblick $e.quest $d)) { "$($d.ToString((L 'ddd, d. MMM'), $script:Kultur))  $($e.quest.zeit) $($e.quest.titel)" -replace '\s{3,}', '  ' }
            }
        }) | Select-Object -First 3
        if ($bald) {
            $u = New-Text (L 'Demnächst') 'Leise' 12.5; $u.FontWeight = 'SemiBold'; $u.Margin = '6,14,0,4'
            [void]$ui.Liste.Children.Add($u)
            foreach ($b in $bald) { $t = New-Text $b 'Schrift' 12.5; $t.Margin = '6,1,0,2'; [void]$ui.Liste.Children.Add($t) }
        }
    }

    $zaehlen = @($eintraege | Where-Object { $_.bereich -ne 'Bonusquests' })
    $bonus = @($eintraege | Where-Object { $_.bereich -eq 'Bonusquests' -and $_.fertig }).Count
    $fertige = @($zaehlen | Where-Object { $_.fertig }).Count
    $ui.Balken.Maximum = [Math]::Max(1, $zaehlen.Count); $ui.Balken.Value = $fertige
    $ui.Stand.Text = (L "{0} von {1} erledigt" $fertige $($zaehlen.Count)) + $(if ($bonus) { (L " · +{0} Bonus" $bonus) })
    Update-Buch
}

function Set-Pin([bool]$an) {
    $fenster.Topmost = $an
    $script:einst.vorn = $an
    Set-Farbe $ui.Pin $(if ($an) { 'Akzent' } else { 'Leise' })
    $ui.Pin.Content = [string][char]$(if ($an) { 0xE840 } else { 0xE718 })
    $ui.Pin.ToolTip = if ($an) { (L 'Lösen: wieder verschiebbar') } else { (L 'Anpinnen: immer im Vordergrund und nicht verschiebbar') }
    $ui.Kopf.Cursor = if ($an) { 'Arrow' } else { 'SizeAll' }
}

$ui.Kopf.Add_MouseLeftButtonDown({ if (-not $script:einst.vorn) { $fenster.DragMove() } })
$ui.Zurueck.Add_Click({ $script:tag = $script:tag.AddDays(-1); Update-Leiste })
$ui.Vor.Add_Click({ $script:tag = $script:tag.AddDays(1); Update-Leiste })
$ui.Heute.Add_Click({ $script:tag = (Get-Date).Date; Update-Leiste })
$ui.Kalender.Add_Click({ Show-Buch 'Kalender' })
$ui.Quests.Add_Click({ Show-Buch 'Quests' })
$ui.KarteEinrichten.Add_Click({ Show-Buch 'Optionen'; [void]$bu.Startort.Focus() })
$ui.KarteKnopf.Add_MouseLeftButtonUp({ Show-Weltkarte $script:einst.verfolgt })
$ui.Naeher.Add_Click({ $script:einst.zoom = [Math]::Min(17, $script:einst.zoom + 1); Update-Karte })
$ui.Weiter.Add_Click({ $script:einst.zoom = [Math]::Max(9, $script:einst.zoom - 1); Update-Karte })
$ui.Rueck.Add_Click({ Invoke-Aktion { Undo-Befehl }; if (-not $script:rueck) { Show-Meldung (L 'Zurückgenommen.') 'Fertig' } })
$ui.Pin.Add_Click({ Set-Pin (-not $script:einst.vorn) })
$ui.Zu.Add_Click({ $fenster.Close() })
function Submit-Eingabe {
    $befehl = $ui.Eingabe.Text.Trim()
    $ui.Eingabe.Text = ''
    Start-Befehl $befehl
}
Register-Diktat
Register-Laufklicks
$ui.Eingabe.Add_TextChanged({
    $script:letzteEingabe = Get-Date
    $ui.Hinweis.Visibility = if ($ui.Eingabe.Text) { 'Collapsed' } else { 'Visible' }
})
$ui.Eingabe.Add_KeyDown({ if ($_.Key -eq 'Return' -and $ui.Eingabe.Text.Trim()) { Submit-Eingabe } })

# Position merken; liegt sie außerhalb der Bildschirme, zurück nach oben rechts.
$bereichW = [Windows.SystemParameters]::WorkArea
$fenster.MaxHeight = $bereichW.Height - 40
$fenster.Left = $bereichW.Right - 380; $fenster.Top = $bereichW.Top + 20
$s = $script:einst
$vl = [Windows.SystemParameters]::VirtualScreenLeft; $vt = [Windows.SystemParameters]::VirtualScreenTop
if ($null -ne $s.links -and $null -ne $s.oben -and
    $s.links -ge $vl -and $s.links -le $vl + [Windows.SystemParameters]::VirtualScreenWidth - 100 -and
    $s.oben -ge $vt -and $s.oben -le $vt + [Windows.SystemParameters]::VirtualScreenHeight - 100) {
    $fenster.Left = $s.links; $fenster.Top = $s.oben
}
Set-Pin ([bool]$s.vorn)

$fenster.Add_Closing({
    if ($script:buch) { $script:buch.Close() }
    Stop-Befehl; Stop-Pruefung; Stop-Kalender; Stop-Zeichnung; Stop-Handy; $sprechuhr.Stop(); $laufuhr.Stop(); $kartenuhr.Stop(); $paketuhr.Stop()
    $script:einst.links = $fenster.Left; $script:einst.oben = $fenster.Top
    Save-Einstellungen
})

Update-Leiste

function Save-Bild($von) {
    $b = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]($von.ActualWidth * 1.5)), ([int]($von.ActualHeight * 1.5)), 144, 144, ([Windows.Media.PixelFormats]::Pbgra32)
    $b.Render($von)
    $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($b))
    $d = [IO.File]::Create($Bild); $enc.Save($d); $d.Close()
}
if ($Bild) {
    $fenster.Add_ContentRendered({
        if ($Ansicht -in 'Leiste', 'Karte') {
            if ($Ansicht -eq 'Karte') { Show-Weltkarte $script:einst.verfolgt }
            # Karte fertig laden lassen, höchstens 20 Sekunden
            $script:bildEnde = (Get-Date).AddSeconds(20)
            $w = New-Object Windows.Threading.DispatcherTimer; $w.Interval = [timespan]::FromMilliseconds(700)
            $w.Add_Tick({ if ((Get-Date) -gt $script:bildEnde -or -not ($script:abrufe.Count + $script:ortSchlange.Count)) { $this.Stop(); Save-Bild $(if ($Ansicht -eq 'Karte') { $script:buch } else { $fenster }); $fenster.Close() } })
            $w.Start(); return
        }
        Show-Buch $Ansicht
        $erster = switch ($Ansicht) { 'Quests' { Get-Quests } 'Glossar' { Get-Glossar } }
        if ($erster) { Open-Eintrag (@($erster)[0].id) }
        $script:buch.Add_ContentRendered({ Save-Bild $script:buch; $fenster.Close() })    })
}

$uhrwerk = New-Object Windows.Threading.DispatcherTimer
$uhrwerk.Interval = [timespan]::FromSeconds(2)
$uhrwerk.Add_Tick({
    if ($signal.WaitOne(0)) { $fenster.WindowState = 'Normal'; [void]$fenster.Activate() }
    Test-Handy
    # Nicht neu zeichnen, solange ein Rechtsklick-Menü offen ist.
    $zeilen = @($ui.Liste.Children) + @(if ($script:buch) { $bu.TagListe.Children })
    if ($zeilen | Where-Object { $_.ContextMenu -and $_.ContextMenu.IsOpen }) { return }
    if ((Get-Date).Minute -ne $script:minute -or [IO.File]::GetLastWriteTimeUtc($script:QuestDatei) -ne $script:stempel) { Update-Leiste }
})
$uhrwerk.Start()
if (-not $Bild) { try { Clear-Fotos } catch { }; Register-Handy; if ($script:einst.handy) { $fenster.Add_ContentRendered({ Start-Handy }) } }
if ($Optionen) { $fenster.Add_ContentRendered({ Show-Buch 'Optionen' }) }
[void]$fenster.ShowDialog()
$uhrwerk.Stop()
$signal.Dispose()
if ($script:neustart) {
    Start-Process "$env:SystemRoot\System32\conhost.exe" "--headless `"$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe`" -NoProfile -ExecutionPolicy Bypass -STA -File `"$PSCommandPath`"$(if ([string]$script:neustart -ne 'Leiste') { ' -Optionen' })" -WorkingDirectory $PSScriptRoot
}
