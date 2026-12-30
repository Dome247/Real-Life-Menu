# Das Fenster auf dem Desktop. -Bild <pfad.png> speichert nur eine Ansicht und beendet sich.
param([string]$Bild, [ValidateSet('Leiste', 'Kalender', 'Notizbuch', 'Design')][string]$Ansicht = 'Leiste')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
. (Join-Path $PSScriptRoot 'questlib.ps1')
. (Join-Path $PSScriptRoot 'Design.ps1')
. (Join-Path $PSScriptRoot 'Questbuch.ps1')

# Nur eine Leiste gleichzeitig: ein zweiter Start holt die laufende nach vorn.
$neuErstellt = $false
$name = if ($env:QUEST_DATEI) { 'Local\QuestleisteTest' } else { 'Local\QuestleisteFenster' }
$signal = New-Object System.Threading.EventWaitHandle($false, 'AutoReset', $name, [ref]$neuErstellt)
if (-not $neuErstellt -and -not $Bild) { [void]$signal.Set(); return }

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Questleiste" Width="360" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True"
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
            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="Quest" TargetType="CheckBox">
      <Setter Property="Foreground" Value="{DynamicResource Schrift}"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="CheckBox">
          <Border x:Name="zeile" Background="Transparent" CornerRadius="4" Padding="6,6">
            <Grid>
              <Grid.ColumnDefinitions><ColumnDefinition Width="28"/><ColumnDefinition/></Grid.ColumnDefinitions>
              <Border x:Name="raute" Width="13" Height="13" BorderBrush="{DynamicResource Akzent}" BorderThickness="1.5" Background="Transparent"
                      HorizontalAlignment="Left" VerticalAlignment="Top" Margin="3,4,0,0" RenderTransformOrigin="0.5,0.5">
                <Border.RenderTransform><RotateTransform Angle="45"/></Border.RenderTransform>
              </Border>
              <TextBlock x:Name="haken" Text="&#xE73E;" FontFamily="Segoe MDL2 Assets" FontSize="15" Foreground="{DynamicResource Fertig}"
                         Margin="2,3,0,0" Visibility="Collapsed"/>
              <ContentPresenter x:Name="inhalt" Grid.Column="1"/>
            </Grid>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="zeile" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="zeile" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
            <Trigger Property="IsChecked" Value="True">
              <Setter TargetName="raute" Property="Visibility" Value="Collapsed"/>
              <Setter TargetName="haken" Property="Visibility" Value="Visible"/>
              <Setter TargetName="inhalt" Property="Opacity" Value="0.55"/>
            </Trigger>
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
          <TextBlock x:Name="TagName" FontSize="21" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}"/>
          <TextBlock x:Name="TagDatum" Foreground="{DynamicResource Leise}" FontSize="13"/>
        </StackPanel>
        <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Top">
          <Button x:Name="Zurueck" Style="{StaticResource Knopf}" Content="&#xE76B;" ToolTip="Tag zurück"/>
          <Button x:Name="Heute" Style="{StaticResource Knopf}" Content="&#xE80F;" FontSize="13" ToolTip="Zurück zu heute"/>
          <Button x:Name="Vor" Style="{StaticResource Knopf}" Content="&#xE76C;" ToolTip="Tag vor"/>
          <Button x:Name="Kalender" Style="{StaticResource Knopf}" Content="&#xE787;" FontSize="13" ToolTip="Kalender"/>
          <Button x:Name="Notizbuch" Style="{StaticResource Knopf}" Content="&#xE82D;" FontSize="13" ToolTip="Notizbuch"/>
          <Button x:Name="Pin" Style="{StaticResource Knopf}" Content="&#xE718;" FontSize="13" ToolTip="Immer im Vordergrund"/>
          <Button x:Name="Zu" Style="{StaticResource Knopf}" Content="&#xE8BB;" ToolTip="Schließen"/>
        </StackPanel>
      </Grid>
      <Grid DockPanel.Dock="Top" Margin="6,10,6,4">
        <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <ProgressBar x:Name="Balken" Height="4" Minimum="0" Background="{DynamicResource Rand}" Foreground="{DynamicResource Fertig}" BorderThickness="0" VerticalAlignment="Center"/>
        <TextBlock x:Name="Stand" Grid.Column="1" Margin="10,0,0,0" FontSize="12" Foreground="{DynamicResource Leise}"/>
      </Grid>
      <TextBlock x:Name="Meldung" DockPanel.Dock="Bottom" Foreground="{DynamicResource Fehler}" FontSize="12" TextWrapping="Wrap" Margin="6,6,6,0" Visibility="Collapsed"/>
      <Grid DockPanel.Dock="Bottom" Margin="6,10,6,0">
        <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <Button x:Name="Mikro" Grid.Column="1" Style="{StaticResource Knopf}" Content="&#xE720;" FontSize="16" Foreground="{DynamicResource Akzent}"
                Width="34" Height="34" Margin="6,0,0,0" ToolTip="Quests einsprechen" AutomationProperties.Name="Quests einsprechen"/>
        <TextBox x:Name="Eingabe" Background="{DynamicResource Feld}" Foreground="{DynamicResource Schrift}" CaretBrush="{DynamicResource Schrift}" BorderBrush="{DynamicResource Rand}" Padding="7,6"
                 AutomationProperties.Name="Neue Quest"/>
        <TextBlock x:Name="Hinweis" Text="z. B. morgen 14:30 Zahnarzt @ Praxis" Foreground="{DynamicResource Leise}" Margin="11,0,0,0" VerticalAlignment="Center" IsHitTestVisible="False"/>
      </Grid>
      <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="Liste"/></ScrollViewer>
    </DockPanel>
  </Border>
  </Border>
</Window>
'@
$fenster = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
Read-Einstellungen
Update-Farben
$fenster.Resources.MergedDictionaries.Add($script:farben)
$ui = @{}
foreach ($n in 'Kopf', 'TagName', 'TagDatum', 'Zurueck', 'Heute', 'Vor', 'Kalender', 'Notizbuch', 'Pin', 'Zu', 'Balken', 'Stand', 'Meldung', 'Eingabe', 'Hinweis', 'Liste', 'Mikro') { $ui[$n] = $fenster.FindName($n) }

$script:heute = (Get-Date).Date
$script:tag = $script:heute
$script:stempel = $null
$script:minute = -1

function New-Text([string]$text, [string]$farbe, [double]$groesse = 14) {
    $t = New-Object Windows.Controls.TextBlock
    $t.Text = $text; $t.TextWrapping = 'Wrap'; $t.FontSize = $groesse
    if ($farbe) { Set-Farbe $t $farbe }
    $t
}

function Show-Meldung([string]$text, [string]$farbe = 'Fehler') {
    Set-Farbe $ui.Meldung $farbe
    $ui.Meldung.Text = $text
    $ui.Meldung.Visibility = if ($text) { 'Visible' } else { 'Collapsed' }
    if ($script:buch) { $bu.Meldung.Text = $text; Set-Farbe $bu.Meldung $farbe; $bu.Meldung.Visibility = $ui.Meldung.Visibility }
}

# Führt eine Aktion aus, zeigt Fehler im Fenster statt abzustürzen und zeichnet neu.
function Invoke-Aktion([scriptblock]$aktion) {
    $fehler = ''
    try { & $aktion } catch { $fehler = $_.Exception.Message }
    $script:buchStand = ''
    Update-Leiste
    if ($fehler) { Show-Meldung $fehler }
}

function Get-Dauertext([timespan]$s) {
    if ($s.TotalMinutes -lt 60) { return "in $([Math]::Ceiling($s.TotalMinutes)) Min." }
    "in $([Math]::Floor($s.TotalHours)) Std. $($s.Minutes) Min."
}

function New-Menuepunkt($menue, [string]$text, $daten, [scriptblock]$klick) {
    $p = New-Object Windows.Controls.MenuItem
    $p.Header = $text; $p.Tag = $daten; $p.Add_Click($klick)
    [void]$menue.Items.Add($p)
}

function Set-QuestDatum([string]$id, [string]$datum) {
    Edit-Quests {
        param($l)
        $q = $l | Where-Object { $_.id -eq $id }
        if (-not $q) { throw 'Diese Quest gibt es nicht mehr.' }
        $q.datum = $datum
        if (-not $datum) { $q.zeit = '' }   # im Notizbuch ergibt eine Uhrzeit keinen Sinn
    }
}

function Remove-MitFrage([string]$id, [string]$titel) {
    if ([Windows.MessageBox]::Show("»$titel« löschen?", 'Questleiste', 'YesNo', 'Question') -eq 'Yes') {
        Invoke-Aktion { Edit-Quests { param($l) [void]$l.RemoveAll([Predicate[object]] { param($x) $x.id -eq $id }) } }
    }
}

function Get-ErsteZeile([string]$text) {
    $z = ($text.Trim() -split "\r?\n")[0]
    if ($z.Length -gt 80) { $z.Substring(0, 78).TrimEnd() + ' …' } elseif ($z -ne $text.Trim()) { "$z …" } else { $z }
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
    $r = New-Object Windows.Documents.Run $q.titel
    if ($e.fertig) { $r.TextDecorations = [Windows.TextDecorations]::Strikethrough }
    $kopf.Inlines.Add($r)
    [void]$inhalt.Children.Add($kopf)

    $unten = @()
    if ($naechster) { $unten += Get-Dauertext ((Get-Date).Date + [timespan]$q.zeit - (Get-Date)) }
    if (-not $e.fertig -and -not $q.wiederholung -and $q.datum -and [string]::CompareOrdinal($q.datum, (ConvertTo-Tag $script:heute)) -lt 0) { $unten += 'von ' + (ConvertFrom-Tag $q.datum).ToString('ddd, d. MMM', $script:De) }
    if ($q.ort) { $unten += $q.ort }
    if ($q.notiz) { $unten += Get-ErsteZeile $q.notiz; $box.ToolTip = $q.notiz }
    if ($unten) { [void]$inhalt.Children.Add((New-Text ($unten -join ' · ') 'Leise' 12.5)) }
    $box.Content = $inhalt

    $umschalten = {
        $id = $this.Tag[0]; $am = $this.Tag[1]; $fertig = [bool]$this.IsChecked
        Invoke-Aktion { Set-QuestFertig $id $fertig $am }
    }
    $box.Add_Checked($umschalten); $box.Add_Unchecked($umschalten)

    $menue = New-Object Windows.Controls.ContextMenu
    if (-not $q.wiederholung -and -not $e.fertig) {
        foreach ($ziel in @(@('Auf heute legen', 0), @('Auf morgen verschieben', 1), @('Um eine Woche verschieben', 7))) {
            New-Menuepunkt $menue $ziel[0] @($q.id, $ziel[1]) {
                $id = $this.Tag[0]; $neu = ConvertTo-Tag ($script:heute.AddDays($this.Tag[1]))
                Invoke-Aktion { Set-QuestDatum $id $neu }
            }
        }
        New-Menuepunkt $menue 'Tag im Kalender wählen' $q.id { Start-Planung $this.Tag }
        New-Menuepunkt $menue 'Ins Notizbuch legen' $q.id { $id = $this.Tag; Invoke-Aktion { Set-QuestDatum $id '' } }
    }
    New-Menuepunkt $menue $(if ($q.bonus) { 'Zur normalen Quest machen' } else { 'Zur Bonusquest machen' }) @($q.id, (-not $q.bonus)) {
        $id = $this.Tag[0]; $bonus = $this.Tag[1]
        Invoke-Aktion { Edit-Quests { param($l) $l | Where-Object { $_.id -eq $id } | Add-Member bonus $bonus -Force } }
    }
    New-Menuepunkt $menue $(if ($q.wiederholung) { 'Ganze Serie löschen' } else { 'Löschen' }) @($q.id, $q.titel) {
        Remove-MitFrage $this.Tag[0] $this.Tag[1]
    }
    $box.ContextMenu = $menue
    $box
}

function Add-TagesListe($ziel, $eintraege, [datetime]$tag, [string]$naechsteId) {
    $ziel.Children.Clear()
    $bereich = ''
    foreach ($e in $eintraege) {
        if ($e.bereich -ne $bereich) {
            $bereich = $e.bereich
            $u = New-Text $bereich $(if ($bereich -eq 'Bonusquests') { 'Bonus' } else { 'Leise' }) 12.5; $u.FontWeight = 'SemiBold'; $u.Margin = '6,12,0,2'
            [void]$ziel.Children.Add($u)
        }
        [void]$ziel.Children.Add((New-Zeile $e ($naechsteId -and $e.quest.id -eq $naechsteId) $tag))
    }
    if (-not $eintraege) {
        $leer = New-Text 'Nichts geplant.' 'Leise'; $leer.Margin = '6,12,0,4'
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
    try { $alle = @(Get-Quests) } catch { Show-Meldung "Aufgaben nicht lesbar: $($_.Exception.Message)"; return }
    Show-Meldung ''

    $abstand = ($script:tag - $script:heute).Days
    $ui.TagName.Text = switch ($abstand) { 0 { 'Heute' } 1 { 'Morgen' } -1 { 'Gestern' } default { $script:tag.ToString('dddd', $script:De) } }
    $ui.TagDatum.Text = $script:tag.ToString($(if ([Math]::Abs($abstand) -le 1) { 'dddd, d. MMMM' } else { 'd. MMMM yyyy' }), $script:De)
    $ui.Heute.Visibility = if ($abstand -eq 0) { 'Collapsed' } else { 'Visible' }

    $eintraege = @(Get-TagesQuests $alle $script:tag $script:heute)
    $uhr = $jetzt.ToString('HH:mm', $script:Inv)
    $naechster = if ($abstand -eq 0) { $eintraege | Where-Object { $_.bereich -eq 'Termine' -and -not $_.fertig -and $_.quest.zeit -gt $uhr } | Select-Object -First 1 }
    Add-TagesListe $ui.Liste $eintraege $script:tag $naechster.quest.id

    # Ausblick: die nächsten drei Termine nach dem angezeigten Tag
    if ($abstand -eq 0) {
        $bald = @(foreach ($i in 1..14) {
            $d = $script:heute.AddDays($i)
            foreach ($e in @(Get-TagesQuests $alle $d $script:heute)) {
                if (-not $e.fertig -and -not $e.quest.wiederholung) { "$($d.ToString('ddd, d. MMM', $script:De))  $($e.quest.zeit) $($e.quest.titel)" -replace '\s{3,}', '  ' }
            }
        }) | Select-Object -First 3
        if ($bald) {
            $u = New-Text 'Demnächst' 'Leise' 12.5; $u.FontWeight = 'SemiBold'; $u.Margin = '6,14,0,4'
            [void]$ui.Liste.Children.Add($u)
            foreach ($b in $bald) { $t = New-Text $b 'Schrift' 12.5; $t.Margin = '6,1,0,2'; [void]$ui.Liste.Children.Add($t) }
        }
    }

    $zaehlen = @($eintraege | Where-Object { $_.bereich -ne 'Bonusquests' })
    $bonus = @($eintraege | Where-Object { $_.bereich -eq 'Bonusquests' -and $_.fertig }).Count
    $fertige = @($zaehlen | Where-Object { $_.fertig }).Count
    $ui.Balken.Maximum = [Math]::Max(1, $zaehlen.Count); $ui.Balken.Value = $fertige
    $ui.Stand.Text = "$fertige von $($zaehlen.Count) erledigt" + $(if ($bonus) { " · +$bonus Bonus" })
    Update-Buch
}

function Set-Pin([bool]$an) {
    $fenster.Topmost = $an
    $script:einst.vorn = $an
    Set-Farbe $ui.Pin $(if ($an) { 'Akzent' } else { 'Leise' })
    $ui.Pin.Content = [string][char]$(if ($an) { 0xE840 } else { 0xE718 })
    $ui.Pin.ToolTip = if ($an) { 'Lösen: wieder verschiebbar' } else { 'Anpinnen: immer im Vordergrund und nicht verschiebbar' }
    $ui.Kopf.Cursor = if ($an) { 'Arrow' } else { 'SizeAll' }
}

$ui.Kopf.Add_MouseLeftButtonDown({ if (-not $script:einst.vorn) { $fenster.DragMove() } })
$ui.Zurueck.Add_Click({ $script:tag = $script:tag.AddDays(-1); Update-Leiste })
$ui.Vor.Add_Click({ $script:tag = $script:tag.AddDays(1); Update-Leiste })
$ui.Heute.Add_Click({ $script:tag = (Get-Date).Date; Update-Leiste })
$ui.Kalender.Add_Click({ Show-Buch 'Kalender' })
$ui.Notizbuch.Add_Click({ Show-Buch 'Notizbuch' })
$ui.Pin.Add_Click({ Set-Pin (-not $script:einst.vorn) })
$ui.Zu.Add_Click({ $fenster.Close() })
function Submit-Eingabe {
    $anzahl = @{ n = 0 }
    Invoke-Aktion {
        $neue = @(ConvertFrom-Freitext $ui.Eingabe.Text $script:tag)
        Edit-Quests { param($l) foreach ($n in $neue) { $l.Add($n) } }
        $ui.Eingabe.Text = ''
        $mitTag = @($neue | Where-Object { $_.datum })
        if ($mitTag) { $script:tag = ConvertFrom-Tag $mitTag[0].datum }
        $anzahl.notiz = $neue.Count - $mitTag.Count
        $anzahl.n = $neue.Count
    }
    if ($anzahl.n) {
        $text = if ($anzahl.n -eq 1) { '1 Quest eingetragen' } else { "$($anzahl.n) Quests eingetragen" }
        Show-Meldung "$text$(if ($anzahl.notiz) { ", davon $($anzahl.notiz) im Notizbuch" })" 'Fertig'
    }
}

# Spracheingabe: öffnet das Windows-Diktat (Win+H) im Eingabefeld. Nach 3 Sekunden Sprechpause wird eingetragen.
$script:hoert = $false
$script:letzteEingabe = Get-Date
function Set-Mikro([bool]$an) {
    $script:hoert = $an; $script:letzteEingabe = Get-Date
    Set-Farbe $ui.Mikro $(if ($an) { 'Fehler' } else { 'Akzent' })
    $ui.Hinweis.Text = if ($an) { 'Sprich deine Quests …' } else { 'z. B. morgen 14:30 Zahnarzt @ Praxis' }
    if ($an) { $sprechuhr.Start() } else { $sprechuhr.Stop() }
}
function Send-WinH {
    if ($env:QUEST_DATEI) { return }   # im Test kein Mikrofon einschalten
    if (-not ('Questleiste.Tasten' -as [type])) {
        Add-Type -Namespace Questleiste -Name Tasten -MemberDefinition '[DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);'
    }
    foreach ($taste in @(0x5B, 0), @(0x48, 0), @(0x48, 2), @(0x5B, 2)) { [Questleiste.Tasten]::keybd_event($taste[0], 0, $taste[1], [UIntPtr]::Zero) }
}
$sprechuhr = New-Object Windows.Threading.DispatcherTimer
$sprechuhr.Interval = [timespan]::FromMilliseconds(500)
$sprechuhr.Add_Tick({
    $pause = ((Get-Date) - $script:letzteEingabe).TotalSeconds
    if ($ui.Eingabe.Text -match '\w') { if ($pause -ge 3) { $script:letzteEingabe = Get-Date; Submit-Eingabe } }
    elseif ($pause -ge 20) { Set-Mikro $false }
})
$ui.Mikro.Add_Click({
    [void]$fenster.Activate(); [void]$ui.Eingabe.Focus()
    try { Send-WinH; Set-Mikro (-not $script:hoert) } catch { Show-Meldung "Diktat ließ sich nicht öffnen: $($_.Exception.Message)" }
})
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
        if ($Ansicht -eq 'Leiste') { Save-Bild $fenster; $fenster.Close(); return }
        if ($Ansicht -eq 'Notizbuch') { $script:ersteNotiz = (Get-Quests | Where-Object { -not $_.datum } | Select-Object -First 1).id }
        Show-Buch $Ansicht
        if ($script:ersteNotiz) { Open-Notiz $script:ersteNotiz }
        $script:buch.Add_ContentRendered({ Save-Bild $script:buch; $fenster.Close() })
    })
}

$uhrwerk = New-Object Windows.Threading.DispatcherTimer
$uhrwerk.Interval = [timespan]::FromSeconds(2)
$uhrwerk.Add_Tick({
    if ($signal.WaitOne(0)) { $fenster.WindowState = 'Normal'; [void]$fenster.Activate() }
    # Nicht neu zeichnen, solange ein Rechtsklick-Menü offen ist.
    $zeilen = @($ui.Liste.Children) + @(if ($script:buch) { $bu.TagListe.Children })
    if ($zeilen | Where-Object { $_.ContextMenu -and $_.ContextMenu.IsOpen }) { return }
    if ((Get-Date).Minute -ne $script:minute -or [IO.File]::GetLastWriteTimeUtc($script:QuestDatei) -ne $script:stempel) { Update-Leiste }
})
$uhrwerk.Start()
[void]$fenster.ShowDialog()
$uhrwerk.Stop()
$signal.Dispose()
