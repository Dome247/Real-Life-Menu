# Das Questbuch: zweites Fenster mit Kalender, Notizbuch und Design. Wird von Questleiste.ps1 geladen.

$script:buch = $null
$script:bu = @{}
$script:seite = 'Kalender'
$script:ersterTag = $null      # Montag der ersten gezeigten Woche
$script:auswahl = $null        # gewählter Tag im Kalender
$script:planId = ''            # Quest, für die gerade ein Tag gesucht wird
$script:notizId = ''           # im Notizbuch geöffneter Eintrag
$script:notizGeaendert = $false
$script:laedt = $false
$script:buchStand = ''

$script:BuchXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Questbuch" Width="1080" Height="720" MinWidth="820" MinHeight="520" WindowStyle="None" AllowsTransparency="True"
        Background="Transparent" ResizeMode="CanResizeWithGrip" WindowStartupLocation="CenterScreen" FontFamily="Segoe UI" FontSize="14"
        Foreground="{DynamicResource Schrift}" UseLayoutRounding="True">
  <Window.Resources>
    <Style x:Key="Flach" TargetType="Button">
      <Setter Property="Foreground" Value="{DynamicResource Schrift}"/><Setter Property="Background" Value="{DynamicResource Feld}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Rand}"/><Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Padding" Value="12,6"/><Setter Property="Margin" Value="0,0,8,0"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="HorizontalContentAlignment" Value="Center"/><Setter Property="VerticalContentAlignment" Value="Center"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="4">
            <Border x:Name="b" Background="Transparent" Padding="{TemplateBinding Padding}" CornerRadius="3">
              <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}" VerticalAlignment="{TemplateBinding VerticalContentAlignment}"/>
            </Border>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="Reiter" TargetType="Button" BasedOn="{StaticResource Flach}">
      <Setter Property="Background" Value="Transparent"/><Setter Property="BorderThickness" Value="0,0,0,2"/>
      <Setter Property="BorderBrush" Value="Transparent"/><Setter Property="FontSize" Value="16"/><Setter Property="FontWeight" Value="SemiBold"/>
    </Style>
    <Style TargetType="TextBox">
      <Setter Property="Background" Value="{DynamicResource Feld}"/><Setter Property="Foreground" Value="{DynamicResource Schrift}"/>
      <Setter Property="CaretBrush" Value="{DynamicResource Schrift}"/><Setter Property="BorderBrush" Value="{DynamicResource Rand}"/>
      <Setter Property="Padding" Value="7,6"/>
    </Style>
  </Window.Resources>
  <Border Background="{DynamicResource HinterFest}" BorderBrush="{DynamicResource Rand}" BorderThickness="1" CornerRadius="8">
  <Border Background="{DynamicResource Muster}" CornerRadius="8">
    <DockPanel Margin="20,14,20,20">
      <Grid x:Name="Kopf" DockPanel.Dock="Top" Background="Transparent" Margin="0,0,0,12">
        <StackPanel Orientation="Horizontal">
          <Button x:Name="RKalender" Style="{StaticResource Reiter}" Content="Kalender"/>
          <Button x:Name="RNotizbuch" Style="{StaticResource Reiter}" Content="Notizbuch"/>
          <Button x:Name="RDesign" Style="{StaticResource Reiter}" Content="Design"/>
        </StackPanel>
        <Button x:Name="Zu" Style="{DynamicResource Knopf}" Content="&#xE8BB;" HorizontalAlignment="Right" VerticalAlignment="Top" ToolTip="Schließen"/>
      </Grid>
      <TextBlock x:Name="Meldung" DockPanel.Dock="Bottom" TextWrapping="Wrap" Margin="0,10,0,0" Visibility="Collapsed"/>
      <Grid>
        <Grid x:Name="SKalender">
          <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="290"/></Grid.ColumnDefinitions>
          <DockPanel Margin="0,0,18,0">
            <Grid DockPanel.Dock="Top" Margin="0,0,0,8">
              <TextBlock x:Name="Zeitraum" FontSize="18" FontWeight="SemiBold" VerticalAlignment="Center"/>
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                <Button x:Name="Frueher" Style="{DynamicResource Knopf}" Content="&#xE76B;" ToolTip="Vier Wochen zurück"/>
                <Button x:Name="Jetzt" Style="{StaticResource Flach}" Content="Heute" Padding="10,3" Margin="4,0"/>
                <Button x:Name="Spaeter" Style="{DynamicResource Knopf}" Content="&#xE76C;" ToolTip="Vier Wochen weiter"/>
              </StackPanel>
            </Grid>
            <Border x:Name="Planung" DockPanel.Dock="Top" Background="{DynamicResource Feld}" BorderBrush="{DynamicResource Akzent}" BorderThickness="1" CornerRadius="4" Padding="12,6" Margin="0,0,0,8" Visibility="Collapsed">
              <DockPanel>
                <Button x:Name="PlanungAus" DockPanel.Dock="Right" Style="{StaticResource Flach}" Content="Abbrechen" Padding="10,3" Margin="8,0,0,0"/>
                <TextBlock x:Name="PlanungText" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
              </DockPanel>
            </Border>
            <UniformGrid x:Name="Wochentage" DockPanel.Dock="Top" Columns="7" Margin="0,0,0,4"/>
            <UniformGrid x:Name="Raster" Columns="7" Rows="6"/>
          </DockPanel>
          <DockPanel Grid.Column="1">
            <TextBlock x:Name="TagTitel" DockPanel.Dock="Top" FontSize="18" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}" TextWrapping="Wrap" Margin="6,0,0,4"/>
            <StackPanel x:Name="TagNeu" DockPanel.Dock="Bottom" Margin="0,10,0,0">
              <TextBlock Text="Neue Quest für diesen Tag" Foreground="{DynamicResource Leise}" FontSize="12.5" Margin="0,0,0,4"/>
              <TextBox x:Name="TagEingabe" AutomationProperties.Name="Neue Quest für diesen Tag"/>
            </StackPanel>
            <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="TagListe"/></ScrollViewer>
          </DockPanel>
        </Grid>
        <Grid x:Name="SNotizbuch">
          <Grid.ColumnDefinitions><ColumnDefinition Width="300"/><ColumnDefinition/></Grid.ColumnDefinitions>
          <DockPanel Margin="0,0,20,0">
            <TextBlock DockPanel.Dock="Top" Text="Neue langfristige Quest oder Notiz" Foreground="{DynamicResource Leise}" FontSize="12.5" Margin="0,0,0,4"/>
            <TextBox x:Name="NotizNeu" DockPanel.Dock="Top" Margin="0,0,0,10" AutomationProperties.Name="Neue langfristige Quest oder Notiz"/>
            <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="NotizListe"/></ScrollViewer>
          </DockPanel>
          <TextBlock x:Name="NotizLeer" Grid.Column="1" Foreground="{DynamicResource Leise}" TextWrapping="Wrap" MaxWidth="420" HorizontalAlignment="Left" Margin="0,24,0,0"
                     Text="Hier sammelst du Quests, die noch keinen Tag haben. Schreib links einen Titel und drück Enter, dann kannst du hier Notizen dazu festhalten."/>
          <DockPanel x:Name="NotizFeld" Grid.Column="1">
            <TextBox x:Name="NotizTitel" DockPanel.Dock="Top" FontSize="18" FontWeight="SemiBold" Margin="0,0,0,8" AutomationProperties.Name="Titel"/>
            <DockPanel DockPanel.Dock="Bottom" Margin="0,10,0,0">
              <Button x:Name="NotizLoeschen" DockPanel.Dock="Right" Style="{StaticResource Flach}" Content="Löschen" Margin="0"/>
              <StackPanel Orientation="Horizontal">
                <Button x:Name="NotizHeute" Style="{StaticResource Flach}" Content="Heute angehen"/>
                <Button x:Name="NotizPlanen" Style="{StaticResource Flach}" Content="Tag im Kalender wählen"/>
                <TextBlock x:Name="NotizStand" Foreground="{DynamicResource Leise}" FontSize="12.5" VerticalAlignment="Center"/>
              </StackPanel>
            </DockPanel>
            <TextBox x:Name="NotizText" AcceptsReturn="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" Padding="10" AutomationProperties.Name="Notizen"/>
          </DockPanel>
        </Grid>
        <ScrollViewer x:Name="SDesign" VerticalScrollBarVisibility="Auto">
          <StackPanel MaxWidth="760" HorizontalAlignment="Left">
            <TextBlock Text="Fertige Designs" FontWeight="SemiBold" Margin="0,4,0,8"/>
            <WrapPanel x:Name="DesignListe"/>
            <TextBlock Text="Hintergrundmuster" FontWeight="SemiBold" Margin="0,18,0,8"/>
            <WrapPanel x:Name="MusterListe"/>
            <TextBlock Text="Eigene Farben" FontWeight="SemiBold" Margin="0,18,0,8"/>
            <WrapPanel x:Name="FarbListe"/>
            <TextBlock x:Name="Lesbarkeit" Foreground="{DynamicResource Fehler}" TextWrapping="Wrap" Margin="0,6,0,0"
                       Text="Diese Farben liegen nah beieinander, der Text ist damit schwer zu lesen."/>
            <TextBlock Text="Deckkraft der Leiste" FontWeight="SemiBold" Margin="0,18,0,8"/>
            <StackPanel Orientation="Horizontal">
              <Slider x:Name="Deckkraft" Width="280" Minimum="50" Maximum="100" SmallChange="1" LargeChange="5" IsMoveToPointEnabled="True" AutomationProperties.Name="Deckkraft der Leiste"/>
              <TextBlock x:Name="DeckkraftText" Margin="12,0,0,0" Foreground="{DynamicResource Leise}"/>
            </StackPanel>
          </StackPanel>
        </ScrollViewer>
      </Grid>
    </DockPanel>
  </Border>
  </Border>
</Window>
'@

function New-FlachKnopf([string]$text, $daten, [scriptblock]$klick) {
    $k = New-Object Windows.Controls.Button
    $k.Style = $script:buch.FindResource('Flach'); $k.Content = $text; $k.Tag = $daten; $k.Margin = '0,0,8,8'
    $k.Add_Click($klick)
    $k
}
function Set-Rahmen($knopf, [bool]$gewaehlt) {
    $knopf.SetResourceReference([Windows.Controls.Control]::BorderBrushProperty, $(if ($gewaehlt) { 'Akzent' } else { 'Rand' }))
}

function Show-Buch([string]$seite) {
    if (-not $script:buch) {
        $script:buch = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml]$script:BuchXaml)))
        $script:buch.Resources.MergedDictionaries.Add($script:farben)
        $script:buch.Resources['Knopf'] = $fenster.FindResource('Knopf').PSObject.BaseObject
        foreach ($m in [regex]::Matches($script:BuchXaml, 'x:Name="(\w+)"')) { $n = $m.Groups[1].Value; $script:bu[$n] = $script:buch.FindName($n) }
        $script:notizId = ''; $script:notizGeaendert = $false; $script:planId = ''; $script:buchStand = ''
        $script:auswahl = $script:heute
        Set-ErsteWoche $script:heute
        foreach ($t in 'Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So') { $x = New-Text $t 'Leise' 12.5; $x.Margin = '8,0,0,0'; [void]$bu.Wochentage.Children.Add($x) }
        Register-BuchKlicks
    }
    Set-Seite $seite
    $script:buch.Show()
    if ($script:buch.WindowState -eq 'Minimized') { $script:buch.WindowState = 'Normal' }
    [void]$script:buch.Activate()
}

function Set-ErsteWoche([datetime]$tag) { $script:ersterTag = $tag.AddDays(-(([int]$tag.DayOfWeek + 6) % 7)) }

function Set-Seite([string]$seite) {
    Save-Notiz
    $script:seite = $seite
    if ($seite -ne 'Kalender') { $script:planId = '' }
    foreach ($s in 'Kalender', 'Notizbuch', 'Design') {
        $an = $s -eq $seite
        $bu["S$s"].Visibility = if ($an) { 'Visible' } else { 'Collapsed' }
        Set-Farbe $bu["R$s"] $(if ($an) { 'Akzent' } else { 'Leise' })
        if ($an) { Set-Rahmen $bu["R$s"] $true } else { $bu["R$s"].BorderBrush = [Windows.Media.Brushes]::Transparent }
    }
    $script:buchStand = ''
    Update-Buch
}

# Zeichnet nur neu, wenn sich Daten, Tag oder Auswahl geändert haben.
function Update-Buch {
    if (-not $script:buch) { return }
    $stand = "$([IO.File]::GetLastWriteTimeUtc($script:QuestDatei).Ticks)|$($script:heute)|$($script:seite)|$($script:ersterTag)|$($script:auswahl)|$($script:planId)|$($script:notizId)"
    if ($stand -eq $script:buchStand) { return }
    if ($script:seite -eq 'Design') { Update-DesignSeite }
    else {
        $alle = @(Get-Quests)
        if ($script:seite -eq 'Kalender') { Update-Kalender $alle } else { Update-Notizbuch $alle }
    }
    $script:buchStand = $stand
}

# --- Kalender ---------------------------------------------------------------------------------------
function Update-Kalender($alle) {
    $ende = $script:ersterTag.AddDays(41)
    $bu.Zeitraum.Text = $script:ersterTag.ToString('d. MMMM', $script:De) + ' bis ' + $ende.ToString('d. MMMM yyyy', $script:De)
    $plan = $alle | Where-Object { $_.id -eq $script:planId }
    $bu.Planung.Visibility = if ($plan) { 'Visible' } else { 'Collapsed' }
    if ($plan) { $bu.PlanungText.Text = "Klick auf den Tag für »$($plan.titel)«" }

    $bu.Raster.Children.Clear()
    foreach ($i in 0..41) {
        $d = $script:ersterTag.AddDays($i)
        $eintraege = @(Get-TagesQuests $alle $d $script:heute)
        $zelle = New-FlachKnopf '' $d { Select-Tag $this.Tag }
        $zelle.Margin = '0,0,4,4'; $zelle.Padding = '7,4'; $zelle.HorizontalContentAlignment = 'Stretch'; $zelle.VerticalContentAlignment = 'Top'
        if ($d -ne $script:auswahl) { $zelle.Background = [Windows.Media.Brushes]::Transparent }
        Set-Rahmen $zelle ($d -eq $script:heute)
        if ($d -lt $script:heute) { $zelle.Opacity = 0.6 }
        [Windows.Automation.AutomationProperties]::SetName($zelle, "$($d.ToString('d. MMMM', $script:De)), $($eintraege.Count) Quests")

        $s = New-Object Windows.Controls.StackPanel
        $nr = New-Text $(if ($d.Day -eq 1 -or $i -eq 0) { $d.ToString('d. MMM', $script:De) } else { [string]$d.Day }) $(if ($d -eq $script:heute) { 'Akzent' } else { 'Schrift' }) 13
        $nr.FontWeight = 'SemiBold'; [void]$s.Children.Add($nr)
        $platz = if ($eintraege.Count -gt 3) { 2 } else { 3 }
        foreach ($e in ($eintraege | Select-Object -First $platz)) {
            $t = New-Text "$($e.quest.zeit) $($e.quest.titel)".Trim() $(if ($e.quest.bonus) { 'Bonus' } else { 'Schrift' }) 12
            $t.TextWrapping = 'NoWrap'; $t.TextTrimming = 'CharacterEllipsis'
            if ($e.fertig) { $t.TextDecorations = [Windows.TextDecorations]::Strikethrough; $t.Opacity = 0.6 }
            [void]$s.Children.Add($t)
        }
        if ($eintraege.Count -gt $platz) { [void]$s.Children.Add((New-Text "+$($eintraege.Count - $platz) weitere" 'Leise' 12)) }
        $zelle.Content = $s
        [void]$bu.Raster.Children.Add($zelle)
    }

    $bu.TagTitel.Text = $script:auswahl.ToString('dddd, d. MMMM', $script:De)
    $bu.TagNeu.Visibility = if ($script:auswahl -ge $script:heute) { 'Visible' } else { 'Collapsed' }
    Add-TagesListe $bu.TagListe @(Get-TagesQuests $alle $script:auswahl $script:heute) $script:auswahl
}

function Select-Tag([datetime]$tag) {
    if (-not $script:planId) { $script:auswahl = $tag; Update-Buch; return }
    if ($tag -lt $script:heute) { Show-Meldung 'Dieser Tag ist schon vorbei.'; return }
    $id = $script:planId; $neu = ConvertTo-Tag $tag
    $script:planId = ''; $script:auswahl = $tag
    Invoke-Aktion { Set-QuestDatum $id $neu }
}

function Start-Planung([string]$id) {
    Show-Buch 'Kalender'
    $script:planId = $id
    Update-Buch
}

# --- Notizbuch --------------------------------------------------------------------------------------
function Update-Notizbuch($alle) {
    $eintraege = @($alle | Where-Object { -not $_.datum -and -not $_.erledigtAm })
    $offen = $eintraege | Where-Object { $_.id -eq $script:notizId }
    if (-not $offen) { $script:notizId = ''; $script:notizGeaendert = $false }

    $bu.NotizListe.Children.Clear()
    foreach ($q in $eintraege) {
        $k = New-FlachKnopf '' $q.id { Open-Notiz $this.Tag }
        $k.Margin = '0,0,0,6'; $k.HorizontalContentAlignment = 'Stretch'
        Set-Rahmen $k ($q.id -eq $script:notizId)
        [Windows.Automation.AutomationProperties]::SetName($k, $q.titel)
        $s = New-Object Windows.Controls.StackPanel
        [void]$s.Children.Add((New-Text $q.titel $(if ($q.bonus) { 'Bonus' } else { 'Schrift' })))
        if ($q.notiz) { $n = New-Text (Get-ErsteZeile $q.notiz) 'Leise' 12.5; $n.TextWrapping = 'NoWrap'; $n.TextTrimming = 'CharacterEllipsis'; [void]$s.Children.Add($n) }
        $k.Content = $s
        [void]$bu.NotizListe.Children.Add($k)
    }
    $bu.NotizFeld.Visibility = if ($offen) { 'Visible' } else { 'Collapsed' }
    $bu.NotizLeer.Visibility = if ($offen) { 'Collapsed' } else { 'Visible' }
    if ($offen -and -not $script:notizGeaendert) {
        # Nur bei echtem Unterschied setzen, sonst springt beim Schreiben der Cursor.
        $script:laedt = $true
        if ($bu.NotizTitel.Text -cne $offen.titel) { $bu.NotizTitel.Text = $offen.titel }
        if ($bu.NotizText.Text -cne [string]$offen.notiz) { $bu.NotizText.Text = [string]$offen.notiz }
        $script:laedt = $false
    }
}

function Open-Notiz([string]$id) {
    Save-Notiz
    $script:notizId = $id; $bu.NotizStand.Text = ''
    Update-Buch
}

function Save-Notiz {
    $notizuhr.Stop()
    if (-not $script:notizGeaendert -or -not $script:notizId) { return }
    $id = $script:notizId; $titel = $bu.NotizTitel.Text.Trim(); $text = $bu.NotizText.Text
    try {
        Edit-Quests {
            param($l)
            $q = $l | Where-Object { $_.id -eq $id }
            if ($q) { if ($titel) { $q.titel = $titel }; $q.notiz = $text }
        }
        $script:notizGeaendert = $false
        $bu.NotizStand.Text = 'Gespeichert'
    } catch { Show-Meldung "Notiz nicht gespeichert: $($_.Exception.Message)" }
}
$notizuhr = New-Object Windows.Threading.DispatcherTimer
$notizuhr.Interval = [timespan]::FromSeconds(1)
$notizuhr.Add_Tick({ Save-Notiz })

# --- Design -----------------------------------------------------------------------------------------
function Set-Design([hashtable]$neu) {
    foreach ($k in $neu.Keys) { $script:einst[$k] = $neu[$k] }
    Update-Farben; Save-Einstellungen; Update-DesignSeite
}

function Update-DesignSeite {
    $bu.DesignListe.Children.Clear()
    foreach ($name in $script:Designs.Keys) {
        $d = $script:Designs[$name]
        $k = New-FlachKnopf '' $name { Set-Design @{ design = $this.Tag; hinten = ''; schrift = ''; akzent = '' } }
        $k.Width = 118; $k.Height = 74; $k.Background = New-Hintergrund $d.hinten; $k.BorderThickness = 2
        Set-Rahmen $k ($name -eq $script:einst.design -and -not ($script:einst.hinten -or $script:einst.schrift -or $script:einst.akzent))
        [Windows.Automation.AutomationProperties]::SetName($k, "Design $name")
        $s = New-Object Windows.Controls.StackPanel
        $t = New-Text $name; $t.Foreground = New-Pinsel (ConvertTo-Farbe $d.schrift); $t.FontWeight = 'SemiBold'; $t.HorizontalAlignment = 'Center'
        $b = New-Object Windows.Controls.Border; $b.Width = 34; $b.Height = 4; $b.Margin = '0,8,0,0'; $b.Background = New-Pinsel (ConvertTo-Farbe $d.akzent)
        [void]$s.Children.Add($t); [void]$s.Children.Add($b)
        $k.Content = $s
        [void]$bu.DesignListe.Children.Add($k)
    }
    $bu.MusterListe.Children.Clear()
    foreach ($m in $script:Muster) {
        $k = New-FlachKnopf $m $m { Set-Design @{ muster = $this.Tag } }
        Set-Rahmen $k ($m -eq $script:einst.muster)
        [void]$bu.MusterListe.Children.Add($k)
    }
    $bu.FarbListe.Children.Clear()
    $p = Get-Palette
    foreach ($f in @('Hintergrund', 'hinten', $p.hinten[0]), @('Schrift', 'schrift', $p.schrift), @('Akzent', 'akzent', $p.akzent)) {
        $k = New-FlachKnopf '' @($f[1], $f[2]) {
            $welche = $this.Tag[0]; $farbe = Select-EigeneFarbe $this.Tag[1]
            if ($farbe) { Set-Design @{ $welche = $farbe } }
        }
        [Windows.Automation.AutomationProperties]::SetName($k, "$($f[0]) wählen")
        $s = New-Object Windows.Controls.StackPanel; $s.Orientation = 'Horizontal'
        $b = New-Object Windows.Controls.Border; $b.Width = 20; $b.Height = 20; $b.CornerRadius = 3; $b.Margin = '0,0,8,0'; $b.BorderThickness = 1
        $b.Background = New-Pinsel (ConvertTo-Farbe $f[2]); $b.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Rand')
        [void]$s.Children.Add($b); [void]$s.Children.Add((New-Text $f[0] 'Schrift'))
        $k.Content = $s
        [void]$bu.FarbListe.Children.Add($k)
    }
    if ($script:einst.hinten -or $script:einst.schrift -or $script:einst.akzent) {
        [void]$bu.FarbListe.Children.Add((New-FlachKnopf 'Zurücksetzen' $null { Set-Design @{ hinten = ''; schrift = ''; akzent = '' } }))
    }
    $bu.Lesbarkeit.Visibility = if ($script:lesbar) { 'Collapsed' } else { 'Visible' }
    $script:laedt = $true
    $bu.Deckkraft.Value = $script:einst.deckkraft
    $script:laedt = $false
    $bu.DeckkraftText.Text = "$($script:einst.deckkraft) %"
}

# --- Klicks -----------------------------------------------------------------------------------------
function Register-BuchKlicks {
    $script:buch.Add_Closing({ Save-Notiz })
    $script:buch.Add_Closed({ $script:buch = $null; $script:bu.Clear() })
    $bu.Kopf.Add_MouseLeftButtonDown({ $script:buch.DragMove() })
    $bu.Zu.Add_Click({ $script:buch.Close() })
    $bu.RKalender.Add_Click({ Set-Seite 'Kalender' })
    $bu.RNotizbuch.Add_Click({ Set-Seite 'Notizbuch' })
    $bu.RDesign.Add_Click({ Set-Seite 'Design' })

    $bu.Frueher.Add_Click({ $script:ersterTag = $script:ersterTag.AddDays(-28); Update-Buch })
    $bu.Spaeter.Add_Click({ $script:ersterTag = $script:ersterTag.AddDays(28); Update-Buch })
    $bu.Jetzt.Add_Click({ $script:auswahl = $script:heute; Set-ErsteWoche $script:heute; Update-Buch })
    $bu.PlanungAus.Add_Click({ $script:planId = ''; Update-Buch })
    $bu.TagEingabe.Add_KeyDown({
        if ($_.Key -ne 'Return' -or -not $bu.TagEingabe.Text.Trim()) { return }
        Invoke-Aktion {
            $neue = @(ConvertFrom-Freitext $bu.TagEingabe.Text $script:auswahl)
            Edit-Quests { param($l) foreach ($n in $neue) { $l.Add($n) } }
            $bu.TagEingabe.Text = ''
        }
    })

    $bu.NotizNeu.Add_KeyDown({
        if ($_.Key -ne 'Return' -or -not $bu.NotizNeu.Text.Trim()) { return }
        Save-Notiz
        Invoke-Aktion {
            $neu = New-Quest -Titel $bu.NotizNeu.Text.Trim()
            Edit-Quests { param($l) $l.Add($neu) }
            $bu.NotizNeu.Text = ''
            $script:notizId = $neu.id; $bu.NotizStand.Text = ''
        }
        [void]$bu.NotizText.Focus()
    })
    $geschrieben = {
        if ($script:laedt) { return }
        $script:notizGeaendert = $true; $bu.NotizStand.Text = ''
        $notizuhr.Stop(); $notizuhr.Start()
    }
    $bu.NotizTitel.Add_TextChanged($geschrieben); $bu.NotizText.Add_TextChanged($geschrieben)
    $bu.NotizHeute.Add_Click({
        Save-Notiz
        $id = $script:notizId; $neu = ConvertTo-Tag $script:heute
        Invoke-Aktion { Set-QuestDatum $id $neu }
    })
    $bu.NotizPlanen.Add_Click({ $id = $script:notizId; Start-Planung $id })
    $bu.NotizLoeschen.Add_Click({ Remove-MitFrage $script:notizId $bu.NotizTitel.Text })

    $bu.Deckkraft.Add_ValueChanged({
        if ($script:laedt) { return }
        $script:einst.deckkraft = [int]$bu.Deckkraft.Value
        $bu.DeckkraftText.Text = "$($script:einst.deckkraft) %"
        Set-Ressource 'Hinter' (New-Hintergrund (Get-Palette).hinten ($script:einst.deckkraft / 100))
        Save-Einstellungen
    })
}
