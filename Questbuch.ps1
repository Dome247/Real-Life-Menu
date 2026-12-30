# Das Questbuch: zweites Fenster mit Quests, Kalender, Glossar, Chronik und Optionen. Wird von Questleiste.ps1 geladen.

$script:buch = $null
$script:bu = @{}
$script:seite = 'Quests'
$script:monat = $null          # erster Tag des gezeigten Monats
$script:auswahl = $null        # gewählter Tag im Kalender
$script:planId = ''            # Quest, für die gerade ein Tag gesucht wird
$script:offen = @{ Quests = ''; Glossar = ''; Chronik = '' }   # geöffneter Eintrag je Seite
$script:eingeklappt = @{}
$script:chronikSuche = ''
$script:neuKategorie = ''        # Kategorie für den nächsten neuen Glossareintrag
$script:geaendert = $false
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
      <Setter Property="BorderBrush" Value="Transparent"/><Setter Property="FontSize" Value="19"/><Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontFamily" Value="{DynamicResource Zier}"/>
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
      <Grid x:Name="Kopf" DockPanel.Dock="Top" Background="Transparent">
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Center">
          <Button x:Name="RQuests" Style="{StaticResource Reiter}" Content="Quests"/>
          <Button x:Name="RKalender" Style="{StaticResource Reiter}" Content="Kalender"/>
          <Button x:Name="RGlossar" Style="{StaticResource Reiter}" Content="Glossar"/>
          <Button x:Name="RChronik" Style="{StaticResource Reiter}" Content="Chronik"/>
          <Button x:Name="ROptionen" Style="{StaticResource Reiter}" Content="Optionen"/>
        </StackPanel>
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Top">
          <Button x:Name="BuchMikro" Style="{DynamicResource Knopf}" Content="&#xE720;" FontSize="15" ToolTip="Befehl sprechen" AutomationProperties.Name="Befehl sprechen"/>
          <Button x:Name="Zu" Style="{DynamicResource Knopf}" Content="&#xE8BB;" ToolTip="Schließen"/>
        </StackPanel>
      </Grid>
      <Grid DockPanel.Dock="Top" Margin="0,6,0,14">
        <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/><ColumnDefinition/></Grid.ColumnDefinitions>
        <Rectangle Height="1" Fill="{DynamicResource Rand}"/>
        <Rectangle Grid.Column="1" Width="8" Height="8" Margin="10,0" Fill="{DynamicResource Akzent}" RenderTransformOrigin="0.5,0.5"><Rectangle.RenderTransform><RotateTransform Angle="45"/></Rectangle.RenderTransform></Rectangle>
        <Rectangle Grid.Column="2" Height="1" Fill="{DynamicResource Rand}"/>
      </Grid>
      <TextBlock x:Name="Meldung" DockPanel.Dock="Bottom" TextWrapping="Wrap" Margin="0,10,0,0" Visibility="Collapsed"/>
      <Grid>
        <Grid x:Name="SKalender">
          <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="290"/></Grid.ColumnDefinitions>
          <DockPanel Margin="0,0,18,0">
            <Grid DockPanel.Dock="Top" Margin="0,0,0,8">
              <TextBlock x:Name="Zeitraum" FontFamily="{DynamicResource Zier}" FontSize="20" FontWeight="SemiBold" VerticalAlignment="Center"/>
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                <Button x:Name="Frueher" Style="{DynamicResource Knopf}" Content="&#xE76B;" ToolTip="Monat zurück"/>
                <Button x:Name="Jetzt" Style="{StaticResource Flach}" Content="Heute" Padding="10,3" Margin="4,0"/>
                <Button x:Name="Spaeter" Style="{DynamicResource Knopf}" Content="&#xE76C;" ToolTip="Monat vor"/>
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
            <TextBlock x:Name="TagTitel" DockPanel.Dock="Top" FontFamily="{DynamicResource Zier}" FontSize="18" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}" TextWrapping="Wrap" Margin="6,0,0,4"/>
            <StackPanel x:Name="TagNeu" DockPanel.Dock="Bottom" Margin="0,10,0,0">
              <TextBlock Text="Neue Quest für diesen Tag" Foreground="{DynamicResource Leise}" FontSize="12.5" Margin="0,0,0,4"/>
              <TextBox x:Name="TagEingabe" AutomationProperties.Name="Neue Quest für diesen Tag"/>
            </StackPanel>
            <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="TagListe"/></ScrollViewer>
          </DockPanel>
        </Grid>
        <Grid x:Name="SListe">
          <Grid.ColumnDefinitions><ColumnDefinition Width="330"/><ColumnDefinition/></Grid.ColumnDefinitions>
          <DockPanel Margin="0,0,24,0">
            <TextBlock x:Name="NeuText" DockPanel.Dock="Top" Foreground="{DynamicResource Leise}" FontSize="12.5" Margin="0,0,0,4"/>
            <TextBox x:Name="Neu" DockPanel.Dock="Top" Margin="0,0,0,6"/>
            <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="Eintraege" Margin="0,0,4,0"/></ScrollViewer>
          </DockPanel>
          <TextBlock x:Name="FeldLeer" Grid.Column="1" Foreground="{DynamicResource Leise}" TextWrapping="Wrap" MaxWidth="420" HorizontalAlignment="Left" Margin="0,24,0,0"/>
          <DockPanel x:Name="Feld" Grid.Column="1">
            <TextBox x:Name="FTitel" DockPanel.Dock="Top" FontFamily="{DynamicResource Zier}" FontSize="22" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}" Background="Transparent" BorderThickness="0,0,0,1" Margin="0,0,0,10" AutomationProperties.Name="Titel"/>
            <WrapPanel x:Name="FQuest" DockPanel.Dock="Top" Margin="0,0,0,4">
              <TextBlock Text="Wann" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,6,8"/>
              <TextBlock x:Name="FTag" VerticalAlignment="Center" Margin="0,0,18,8"/>
              <StackPanel x:Name="FZeitFeld" Orientation="Horizontal" Margin="0,0,18,8">
                <TextBlock Text="Uhrzeit" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,6,0"/>
                <TextBox x:Name="FZeit" Width="64" AutomationProperties.Name="Uhrzeit"/>
              </StackPanel>
              <StackPanel Orientation="Horizontal" Margin="0,0,18,8">
                <TextBlock Text="Wo" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,6,0"/>
                <TextBox x:Name="FOrt" Width="200" AutomationProperties.Name="Ort"/>
                <Button x:Name="FOrtWahl" Style="{StaticResource Flach}" FontFamily="Segoe MDL2 Assets" FontSize="10" Padding="8" Content="&#xE70D;" Margin="4,0,0,0" ToolTip="Besondere Orte" AutomationProperties.Name="Besonderen Ort wählen"/>
              </StackPanel>
              <StackPanel Orientation="Horizontal" Margin="0,0,18,8">
                <TextBlock Text="Wer" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,6,0"/>
                <TextBox x:Name="FWer" Width="180" AutomationProperties.Name="Wer" ToolTip="Mehrere Namen mit Komma trennen"/>
                <Button x:Name="FWerWahl" Style="{StaticResource Flach}" FontFamily="Segoe MDL2 Assets" FontSize="10" Padding="8" Content="&#xE70D;" Margin="4,0,0,0" ToolTip="Besondere Personen" AutomationProperties.Name="Person wählen"/>
              </StackPanel>
              <StackPanel x:Name="FWiederFeld" Orientation="Horizontal" Margin="0,0,0,8">
                <TextBlock Text="Wiederholung" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,6,0"/>
                <Button x:Name="FWieder" Style="{StaticResource Flach}" Margin="0" AutomationProperties.Name="Wiederholung ändern"/>
              </StackPanel>
            </WrapPanel>
            <StackPanel x:Name="FGlossar" DockPanel.Dock="Top" Margin="0,0,0,10">
              <WrapPanel>
                <StackPanel Orientation="Horizontal" Margin="0,0,18,8">
                  <TextBlock Text="Kategorie" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBox x:Name="FKategorie" Width="170" AutomationProperties.Name="Kategorie"/>
                </StackPanel>
                <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
                  <TextBlock Text="Adresse" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBox x:Name="GOrt" Width="290" AutomationProperties.Name="Adresse"/>
                </StackPanel>
              </WrapPanel>
              <TextBlock x:Name="GOrtInfo" FontSize="12.5" TextWrapping="Wrap"/>
            </StackPanel>
            <WrapPanel x:Name="FBezug" DockPanel.Dock="Top" Margin="0,0,0,6"/>
            <DockPanel DockPanel.Dock="Bottom" Margin="0,10,0,0">
              <Button x:Name="KLoeschen" DockPanel.Dock="Right" Style="{StaticResource Flach}" Content="Löschen" Margin="0" VerticalAlignment="Top"/>
              <WrapPanel>
                <Button x:Name="KStartort" Style="{StaticResource Flach}" Content="Als Startort nehmen" Margin="0,0,8,6"/>
                <Button x:Name="KFertig" Style="{StaticResource Flach}" Content="Erledigt" Margin="0,0,8,6"/>
                <Button x:Name="KHeute" Style="{StaticResource Flach}" Content="Heute angehen" Margin="0,0,8,6"/>
                <Button x:Name="KVerfolgen" Style="{StaticResource Flach}" Content="Verfolgen" Margin="0,0,8,6"/>
                <Button x:Name="KPlanen" Style="{StaticResource Flach}" Content="Tag wählen" Margin="0,0,8,6"/>
                <Button x:Name="KNotizbuch" Style="{StaticResource Flach}" Content="Ins Notizbuch" Margin="0,0,8,6"/>
              </WrapPanel>
            </DockPanel>
            <TextBlock x:Name="FStand" DockPanel.Dock="Bottom" Foreground="{DynamicResource Leise}" FontSize="12.5" Margin="0,6,0,0"/>
            <TextBox x:Name="FText" AcceptsReturn="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" Padding="12" AutomationProperties.Name="Notizen"/>
          </DockPanel>
        </Grid>
        <ScrollViewer x:Name="SOptionen" VerticalScrollBarVisibility="Auto">
          <StackPanel MaxWidth="760" HorizontalAlignment="Left">
            <TextBlock Text="Minimap und Wetter" FontWeight="SemiBold" Margin="0,4,0,8"/>
            <StackPanel Orientation="Horizontal">
              <Button x:Name="KarteAn" Style="{StaticResource Flach}"/>
              <Button x:Name="WetterAn" Style="{StaticResource Flach}"/>
              <TextBlock Text="Startort" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="10,0,6,0"/>
              <TextBox x:Name="Startort" Width="240" AutomationProperties.Name="Startort"/>
              <Button x:Name="StartortOk" Style="{StaticResource Flach}" Content="Übernehmen" Margin="8,0,0,0"/>
            </StackPanel>
            <TextBlock Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Margin="0,6,0,0" Text="Ort oder Adresse für Karte, Routen und Wetter. Startort und Orte deiner Quests gehen dafür an die Dienste von OpenStreetMap. Das Wetter kommt von Open-Meteo.com, Warnungen vom Deutschen Wetterdienst über Bright Sky. Dorthin geht nur der auf etwa einen Kilometer gerundete Startort."/>
            <TextBlock Text="Fertige Designs" FontWeight="SemiBold" Margin="0,18,0,8"/>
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
        $script:offen = @{ Quests = ''; Glossar = ''; Chronik = '' }; $script:geaendert = $false; $script:planId = ''; $script:buchStand = ''
        $script:auswahl = $script:heute
        Set-Monat $script:heute
        foreach ($t in 'Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So') { $x = New-Text $t 'Leise' 12.5; $x.Margin = '8,0,0,0'; [void]$bu.Wochentage.Children.Add($x) }
        Register-BuchKlicks
    }
    Set-Seite $seite
    $script:buch.Show()
    if ($script:buch.WindowState -eq 'Minimized') { $script:buch.WindowState = 'Normal' }
    [void]$script:buch.Activate()
}

# Öffnet eine Quest groß im Questbuch, Erledigtes in der Chronik.
function Show-Quest([string]$id) {
    $q = Get-Quests | Where-Object { $_.id -eq $id }
    if (-not $q) { return }
    $gruppe = Get-Gruppe $q
    if ($gruppe -eq 'Erledigt') { $script:chronikSuche = ''; Show-Buch 'Chronik' }
    else { $script:eingeklappt[$gruppe] = $false; Show-Buch 'Quests' }
    Open-Eintrag $id
    $ziel = $bu.Eintraege.Children | Where-Object { $_.Tag -eq $id } | Select-Object -First 1
    if ($ziel) { $ziel.UpdateLayout(); $ziel.BringIntoView() }
}

function Show-Glossar([string]$id) {
    $g = Get-Glossar | Where-Object { $_.id -eq $id }
    if (-not $g) { return }
    $script:eingeklappt[[string]$g.kategorie] = $false
    Show-Buch 'Glossar'; Open-Eintrag $id
}

function Set-Monat([datetime]$tag) { $script:monat = $tag.Date.AddDays(1 - $tag.Day) }

function Set-Seite([string]$seite) {
    Save-Eintrag
    $script:seite = $seite
    if ($seite -ne 'Kalender') { $script:planId = '' }
    $script:neuKategorie = ''
    $bu.SKalender.Visibility = if ($seite -eq 'Kalender') { 'Visible' } else { 'Collapsed' }
    $bu.SOptionen.Visibility = if ($seite -eq 'Optionen') { 'Visible' } else { 'Collapsed' }
    $bu.SListe.Visibility = if ($seite -in 'Quests', 'Glossar', 'Chronik') { 'Visible' } else { 'Collapsed' }
    $script:laedt = $true; $bu.Neu.Text = if ($seite -eq 'Chronik') { $script:chronikSuche } else { '' }; $script:laedt = $false
    foreach ($s in 'Quests', 'Kalender', 'Glossar', 'Chronik', 'Optionen') {
        $an = $s -eq $seite
        Set-Farbe $bu["R$s"] $(if ($an) { 'Akzent' } else { 'Leise' })
        if ($an) { Set-Rahmen $bu["R$s"] $true } else { $bu["R$s"].BorderBrush = [Windows.Media.Brushes]::Transparent }
    }
    $script:buchStand = ''
    Update-Buch
}

# Zeichnet nur neu, wenn sich Daten, Tag oder Auswahl geändert haben.
function Update-Buch {
    if (-not $script:buch) { return }
    $stand = "$([IO.File]::GetLastWriteTimeUtc($script:QuestDatei).Ticks)|$($script:heute)|$($script:seite)|$($script:monat)|$($script:auswahl)|$($script:planId)|$($script:offen.Quests)|$($script:offen.Glossar)|$($script:offen.Chronik)|$($script:chronikSuche)|$($script:einst.verfolgt)|$(@($script:eingeklappt.Keys | Where-Object { $script:eingeklappt[$_] } | Sort-Object))"
    if ($stand -eq $script:buchStand) { return }
    switch ($script:seite) {
        'Optionen' { Update-DesignSeite }
        'Kalender' { Update-Kalender @(Get-Quests) }
        default { Update-Liste }
    }
    $script:buchStand = $stand
}

# --- Kalender ---------------------------------------------------------------------------------------
function Update-Kalender($alle) {
    $bu.Zeitraum.Text = $script:monat.ToString('MMMM yyyy', $script:De)
    $erster = $script:monat.AddDays(-(([int]$script:monat.DayOfWeek + 6) % 7))
    $wochen = [Math]::Ceiling((($script:monat - $erster).Days + [datetime]::DaysInMonth($script:monat.Year, $script:monat.Month)) / 7)
    $bu.Raster.Rows = $wochen
    $plan = $alle | Where-Object { $_.id -eq $script:planId }
    $bu.Planung.Visibility = if ($plan) { 'Visible' } else { 'Collapsed' }
    if ($plan) { $bu.PlanungText.Text = "Klick auf den Tag für »$($plan.titel)«" }

    $bu.Raster.Children.Clear()
    foreach ($i in 0..($wochen * 7 - 1)) {
        $d = $erster.AddDays($i); $imMonat = $d.Month -eq $script:monat.Month
        $eintraege = @(Get-TagesQuests $alle $d $script:heute)
        $zelle = New-FlachKnopf '' $d { Select-Tag $this.Tag }
        $zelle.Margin = '0,0,4,4'; $zelle.Padding = '7,4'; $zelle.HorizontalContentAlignment = 'Stretch'; $zelle.VerticalContentAlignment = 'Top'
        if ($d -ne $script:auswahl) { $zelle.Background = [Windows.Media.Brushes]::Transparent }
        Set-Rahmen $zelle ($d -eq $script:heute)
        if (-not $imMonat) { $zelle.Opacity = 0.4 } elseif ($d -lt $script:heute) { $zelle.Opacity = 0.65 }
        [Windows.Automation.AutomationProperties]::SetName($zelle, "$($d.ToString('d. MMMM', $script:De)), $($eintraege.Count) Quests")

        $s = New-Object Windows.Controls.StackPanel
        $nr = New-Text $(if (-not $imMonat) { $d.ToString('d. MMM', $script:De) } else { [string]$d.Day }) $(if ($d -eq $script:heute) { 'Akzent' } else { 'Schrift' }) 13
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
    Set-Monat $script:heute
    $script:planId = $id
    Update-Buch
}

# --- Quests und Glossar -----------------------------------------------------------------------------
function Get-Gruppe($q) {
    if ($q.erledigtAm -or $q.beendet) { return 'Erledigt' }   # steht in der Chronik
    if (-not $q.datum) { return 'Notizbuch' }
    if ($q.wiederholung) { return 'Wiederkehrend' }
    if ($q.bonus) { return 'Bonusquests' }
    if ([string]::CompareOrdinal($q.datum, (ConvertTo-Tag $script:heute)) -le 0) { return 'Aktive Quests' }
    'Geplant'
}

function Update-Liste {
    $quests = $script:seite -ne 'Glossar'; $istChronik = $script:seite -eq 'Chronik'
    $alle = @(if ($quests) { Get-Quests } else { Get-Glossar })
    $id = $script:offen[$script:seite]
    $eintrag = $alle | Where-Object { $id -and $_.id -eq $id } | Select-Object -First 1
    if (-not $eintrag) { $script:offen[$script:seite] = ''; $script:geaendert = $false }

    $bu.NeuText.Text = if ($istChronik) { 'In der Chronik suchen' } elseif ($quests) { 'Neue Quest im Notizbuch' } elseif ($script:neuKategorie) { 'Neuer besonderer Ort, z. B. Zuhause' } else { 'Neuer Glossareintrag' }
    [Windows.Automation.AutomationProperties]::SetName($bu.Neu, $bu.NeuText.Text)
    $chronik = @(); $mehr = 0
    if ($istChronik) {
        $suche = $script:chronikSuche.Trim()
        $chronik = @(Get-Chronik $alle | Where-Object { -not $suche -or "$($_.quest.titel) $($_.quest.ort) $($_.quest.wer) $($_.quest.notiz) $((ConvertFrom-Tag $_.tag).ToString('dddd d. MMMM yyyy', $script:De))".IndexOf($suche, [StringComparison]::CurrentCultureIgnoreCase) -ge 0 })
        $mehr = [Math]::Max(0, $chronik.Count - 200); $chronik = @($chronik | Select-Object -First 200)
    }
    $gruppen = if ($istChronik) { @($chronik | ForEach-Object tag | Select-Object -Unique) }
    elseif ($quests) { 'Aktive Quests', 'Bonusquests', 'Geplant', 'Wiederkehrend', 'Notizbuch' }
    else { @($alle | ForEach-Object { [string]$_.kategorie } | Sort-Object -Unique) }
    $bu.Eintraege.Children.Clear()
    foreach ($gruppe in $gruppen) {
        $ueberschrift = $gruppe
        if ($istChronik) {
            $d = ConvertFrom-Tag $gruppe
            $ueberschrift = switch (($script:heute - $d).Days) { 0 { 'Heute' } 1 { 'Gestern' } default { $d.ToString('ddd, d. MMMM yyyy', $script:De) } }
        }
        $mitglieder = @(if ($istChronik) { $chronik | Where-Object { $_.tag -eq $gruppe } | ForEach-Object quest }
        elseif ($quests) { $alle | Where-Object { (Get-Gruppe $_) -eq $gruppe } | Sort-Object datum, zeit } else { $alle | Where-Object { [string]$_.kategorie -eq $gruppe } | Sort-Object titel })
        if (-not $mitglieder.Count) { continue }
        $zu = [bool]$script:eingeklappt[$gruppe]
        $k = New-FlachKnopf '' $gruppe { $script:eingeklappt[$this.Tag] = -not $script:eingeklappt[$this.Tag]; Update-Buch }
        $k.Background = [Windows.Media.Brushes]::Transparent; $k.BorderThickness = '0,0,0,1'; $k.HorizontalContentAlignment = 'Stretch'; $k.Padding = '2,5'; $k.Margin = '0,10,0,4'
        $zeile = New-Object Windows.Controls.DockPanel
        $zahl = New-Text "$($mitglieder.Count)" 'Leise' 13; [Windows.Controls.DockPanel]::SetDock($zahl, 'Right'); [void]$zeile.Children.Add($zahl)
        $pf = New-Text ([string][char]$(if ($zu) { 0xE76C } else { 0xE70D })) 'Akzent' 10; $pf.FontFamily = 'Segoe MDL2 Assets'; $pf.VerticalAlignment = 'Center'; $pf.Margin = '0,0,8,0'
        [void]$zeile.Children.Add($pf)
        $name = New-Text $ueberschrift 'Akzent' 16; $name.FontWeight = 'SemiBold'; $name.SetResourceReference([Windows.Documents.TextElement]::FontFamilyProperty, 'Zier'); [void]$zeile.Children.Add($name)
        $k.Content = $zeile
        [Windows.Automation.AutomationProperties]::SetName($k, "Gruppe $ueberschrift")
        [void]$bu.Eintraege.Children.Add($k)
        if ($zu) { continue }
        foreach ($m in $mitglieder) {
            $k = New-FlachKnopf '' $m.id { Open-Eintrag $this.Tag }
            $gewaehlt = $eintrag -and $m.id -eq $eintrag.id
            $k.Margin = '0,0,0,2'; $k.Padding = '10,6'; $k.HorizontalContentAlignment = 'Stretch'; $k.BorderThickness = '3,0,0,0'
            if ($gewaehlt) { Set-Rahmen $k $true } else { $k.Background = [Windows.Media.Brushes]::Transparent; $k.BorderBrush = [Windows.Media.Brushes]::Transparent }
            [Windows.Automation.AutomationProperties]::SetName($k, $m.titel)
            $s = New-Object Windows.Controls.StackPanel
            $titel = New-Text $m.titel $(if ($m.bonus) { 'Bonus' } else { 'Schrift' })
            [void]$s.Children.Add($titel)
            $unten = if ($istChronik) { @($m.zeit, $m.ort, $m.wer, (Get-ErsteZeile ([string]$m.notiz))) | Where-Object { $_ } }
            elseif ($gruppe -eq 'Wiederkehrend') {
                $n = if ($m.wiederholung -eq 'nachErledigung') { ConvertFrom-Tag $m.datum } elseif ($m.wiederholung -in 'monatlich', 'jaehrlich' -or $m.abstand -gt 1) { Get-NaechsterTermin $m $script:heute }
                @($(if ($n) { $n.ToString('ddd, d. MMM', $script:De) }), $m.zeit, (Get-WiederholText $m)) | Where-Object { $_ }
            }
            elseif ($quests) {
                @($(if ($m.id -eq $script:einst.verfolgt) { 'Verfolgt' }), $(if ($m.datum) { Get-TagText $m }), $m.ort, $m.wer, $(if (-not $m.datum) { Get-ErsteZeile ([string]$m.notiz) })) | Where-Object { $_ }
            } elseif ($m.text) { Get-ErsteZeile ([string]$m.text) } else { $m.ort }
            if ($unten) { $u = New-Text ($unten -join ' · ') 'Leise' 12.5; $u.TextWrapping = 'NoWrap'; $u.TextTrimming = 'CharacterEllipsis'; [void]$s.Children.Add($u) }
            $k.Content = $s
            [void]$bu.Eintraege.Children.Add($k)
        }
    }

    if ($mehr) { $t = New-Text "$mehr ältere Einträge findest du über die Suche." 'Leise' 12.5; $t.Margin = '2,12,0,8'; [void]$bu.Eintraege.Children.Add($t) }

    $bu.Feld.Visibility = if ($eintrag) { 'Visible' } else { 'Collapsed' }
    $bu.FeldLeer.Visibility = if ($eintrag) { 'Collapsed' } else { 'Visible' }
    $bu.FeldLeer.Text = if ($istChronik) { $(if ($chronik.Count) { 'Hier steht alles, was du erledigt hast, nach Tagen sortiert.' } elseif ($script:chronikSuche) { 'Dazu gibt es nichts in der Chronik.' } else { 'Noch leer. Sobald du eine Quest abhakst, steht sie hier.' }) } elseif ($quests) { 'Wähle links eine Quest. Ins Notizbuch kommen Quests ohne Tag, die gerade ruhen.' } else { 'Im Glossar hältst du fest, was du über Personen, Orte und Dinge wissen willst. Schreib links einen Namen und drück Enter, oder sag zum Beispiel: »Schreib ins Glossar unter Lisa, dass sie keine Erdnüsse verträgt.« Mit einer Adresse wird ein Eintrag zum besonderen Ort, zum Beispiel Zuhause.' }
    if (-not $eintrag) { return }
    $bu.FQuest.Visibility = if ($quests) { 'Visible' } else { 'Collapsed' }
    $bu.FGlossar.Visibility = if ($quests) { 'Collapsed' } else { 'Visible' }
    $offeneQuest = $quests -and -not $eintrag.erledigtAm -and -not $eintrag.beendet
    $einmalig = $offeneQuest -and -not $eintrag.wiederholung
    $legbar = $offeneQuest -and -not (Test-FesteSerie $eintrag)
    $heuteText = ConvertTo-Tag $script:heute
    foreach ($paar in @('KFertig', ($quests -and -not $eintrag.beendet -and ($einmalig -or $eintrag.erledigtAm -or ($legbar -and [string]::CompareOrdinal($eintrag.datum, $heuteText) -le 0)))), @('KHeute', ($legbar -and $eintrag.datum -ne $heuteText)), @('FWiederFeld', $offeneQuest), @('KVerfolgen', $offeneQuest),
        @('KStartort', (-not $quests -and $eintrag.ort -and $eintrag.ort -ne $script:einst.startort)), @('KPlanen', $legbar), @('KNotizbuch', ($einmalig -and $eintrag.datum)), @('FZeitFeld', ($quests -and $eintrag.datum))) {
        $bu[$paar[0]].Visibility = if ($paar[1]) { 'Visible' } else { 'Collapsed' }
    }
    if ($quests) {
        $bu.KFertig.Content = if ($eintrag.erledigtAm) { 'Wieder öffnen' } else { 'Erledigt' }
        $bu.KVerfolgen.Content = if ($eintrag.id -eq $script:einst.verfolgt) { 'Nicht mehr verfolgen' } else { 'Auf der Minimap verfolgen' }
        $bu.FWieder.Content = (Get-WiederholText $eintrag) + ' …'
        $am = if ($eintrag.datum) { (ConvertFrom-Tag $eintrag.datum).ToString('ddd, d. MMM yyyy', $script:De) }
        if ((Test-FesteSerie $eintrag)) {
            # Heute schon erledigt? Dann zählt der Termin danach.
            $n = Get-NaechsterTermin $eintrag $script:heute.AddDays($(if (@($eintrag.erledigtTage) -contains $heuteText) { 1 } else { 0 }))
            $am = if ($n) { "Nächstes Mal: $($n.ToString('ddd, d. MMM yyyy', $script:De))" } else { 'Serie beendet' }
        }
        $male = @($eintrag.erledigtTage | Where-Object { $_ }).Count
        $bu.FTag.Text = $(if ($eintrag.erledigtAm) { "Erledigt am $((ConvertFrom-Tag $eintrag.erledigtAm).ToString('ddd, d. MMM yyyy', $script:De))" }
            elseif ($eintrag.beendet) { 'Gelöscht' } elseif (-not $am) { 'Ohne Tag' }
            elseif ($eintrag.wiederholung -eq 'nachErledigung') { "Wieder dran: $am" } else { $am }) + $(if ($male) { " · $male-mal erledigt" })
    }
    if (-not $script:geaendert) {
        # Nur bei echtem Unterschied setzen, sonst springt beim Schreiben der Cursor.
        $script:laedt = $true
        $werte = @{ FTitel = $eintrag.titel }
        if ($quests) { $werte.FText = $eintrag.notiz; $werte.FZeit = $eintrag.zeit; $werte.FOrt = $eintrag.ort; $werte.FWer = $eintrag.wer } else { $werte.FText = $eintrag.text; $werte.FKategorie = $eintrag.kategorie; $werte.GOrt = $eintrag.ort }
        foreach ($n in $werte.Keys) { if ($bu[$n].Text -cne [string]$werte[$n]) { $bu[$n].Text = [string]$werte[$n] } }
        $script:laedt = $false
    }
    Update-Bezug $eintrag $quests
    Update-OrtInfo
}

# Verknüpfungen: bei Quests die Einträge zu Personen und Ort, im Glossar die Quests, in denen der Eintrag vorkommt.
function Update-Bezug($eintrag, [bool]$istQuest) {
    $bu.FBezug.Children.Clear()
    $links = @(if ($istQuest) {
        $namen = @(Get-Namen $eintrag.wer); $platz = Find-BesondererOrt ([string]$eintrag.ort)
        foreach ($g in @(Get-Glossar)) { if ($g.titel -in $namen -or ($platz -and $g.id -eq $platz.id)) { [pscustomobject]@{ id = $g.id; text = $g.titel } } }
    } else {
        $kennung = if ($eintrag.ort) { Get-Ortskennung $eintrag.titel }
        $treffer = @(Get-Quests | Where-Object { (Get-Namen $_.wer) -contains $eintrag.titel -or ($kennung -and $_.ort -and (Get-Ortskennung $_.ort) -eq $kennung) })
        # Offenes zuerst, dann das zuletzt Erledigte
        foreach ($q in ($treffer | Sort-Object @{ e = { [bool]($_.erledigtAm -or $_.beendet) } }, @{ e = { $_.datum }; Descending = $true } | Select-Object -First 8)) {
            [pscustomobject]@{ id = $q.id; text = $q.titel + $(if ($q.erledigtAm) { ' (erledigt)' } elseif ($q.datum) { ', ' + (ConvertFrom-Tag $q.datum).ToString('d. MMM', $script:De) }) }
        }
    })
    if (-not $links) { return }
    $t = New-Text $(if ($istQuest) { 'Im Glossar' } else { 'Quests' }) 'Leise'; $t.VerticalAlignment = 'Center'; $t.Margin = '0,0,8,6'; [void]$bu.FBezug.Children.Add($t)
    foreach ($l in $links) {
        $k = New-FlachKnopf $l.text $l.id $(if ($istQuest) { { Show-Glossar $this.Tag } } else { { Show-Quest $this.Tag } })
        $k.Padding = '9,3'; $k.Margin = '0,0,6,6'; $k.FontSize = 12.5
        [Windows.Automation.AutomationProperties]::SetName($k, "$($l.text) öffnen")
        [void]$bu.FBezug.Children.Add($k)
    }
}

# Zeigt unter der Adresse, was die Ortssuche wirklich gefunden hat.
function Update-OrtInfo {
    if (-not $script:buch -or $script:seite -ne 'Glossar' -or -not $script:offen.Glossar) { return }
    $text = $bu.GOrt.Text.Trim(); $farbe = 'Leise'
    $g = Get-Glossar | Where-Object { $_.id -eq $script:offen.Glossar }
    $bu.GOrtInfo.Text = if ($text -ne [string]$g.ort) { 'Mit Enter übernehmen' }
    elseif (-not $text) { 'Mit Adresse, Ortsnamen oder Koordinaten wird daraus ein besonderer Ort. Bei Quests reicht dann der Name.' }
    else {
        $heim = if ($script:einst.startort) { Get-Ort $script:einst.startort $null }
        if ($script:einst.startort -and -not $heim) { 'Wird gesucht …' }
        else {
            if ($heim.fehlt) { $heim = $null }
            $ort = Get-Ort $text $heim -genau
            if ($ort.fehlt) { $farbe = 'Fehler'; 'Nicht gefunden. Versuch es genauer, zum Beispiel mit Straße, Hausnummer und Stadt.' }
            elseif ($ort) { $farbe = 'Fertig'; "Gefunden: $(Get-KurzName $ort.name $text)" }
            elseif ($script:sperre["ort:$(Get-OrtSchluessel $text $heim)|genau"]) { 'Die Ortssuche ist gerade nicht erreichbar.' } else { 'Wird gesucht …' }
        }
    }
    Set-Farbe $bu.GOrtInfo $farbe
}

# Auswahl neben Wo und Wer
function Show-Auswahl([string]$feld) {
    $menue = New-Object Windows.Controls.ContextMenu
    $liste = @(Get-Glossar | Where-Object { if ($feld -eq 'FOrt') { $_.ort } else { $_.kategorie -match 'Person' } } | Sort-Object titel)
    foreach ($g in $liste) {
        New-Menuepunkt $menue $g.titel @($feld, $g.titel) {
            $f = $bu[$this.Tag[0]]
            $f.Text = if ($this.Tag[0] -eq 'FOrt') { $this.Tag[1] } else { @(@(Get-Namen $f.Text) + $this.Tag[1] | Select-Object -Unique) -join ', ' }
            Save-Eintrag; $script:buchStand = ''; Update-Leiste
        }
    }
    if ($feld -eq 'FOrt') {
        New-Menuepunkt $menue 'Neuer besonderer Ort …' '' { Set-Seite 'Glossar'; $script:neuKategorie = 'Besondere Orte'; $script:buchStand = ''; Update-Buch; [void]$bu.Neu.Focus() }
    } elseif (-not $liste) { New-Menuepunkt $menue 'Noch niemand da. Schreib einfach einen Namen ins Feld.' '' { } }
    $menue.PlacementTarget = $bu["${feld}Wahl"]; $menue.Placement = 'Bottom'; $menue.IsOpen = $true
}

# Neue Namen aus dem Feld Wer ins Glossar übernehmen. Erst beim Verlassen des Felds, sonst entstünden halbe Namen.
function Save-Personen {
    if (-not $script:buch -or $script:seite -notin 'Quests', 'Chronik') { return }
    Save-Eintrag
    $namen = Get-Namen $bu.FWer.Text; $da = @(Get-Glossar | ForEach-Object titel)
    if (-not ($namen | Where-Object { $_ -notin $da })) { return }
    $fertig = @{ n = @() }
    Invoke-Aktion { $wer = $namen -join ', '; Edit-Quests { param($ql, $gl) $fertig.n = @(Add-Personen $gl $wer) } }
    if ($fertig.n) { Show-Meldung "Neu im Glossar: $($fertig.n -join ', ')" 'Fertig' }
}

function Open-Eintrag([string]$id) {
    Save-Eintrag
    $script:offen[$script:seite] = $id; $bu.FStand.Text = ''
    Update-Buch
}

function Save-Eintrag {
    $eintragsuhr.Stop()
    if (-not $script:buch -or -not $script:geaendert -or $script:seite -notin 'Quests', 'Glossar', 'Chronik' -or -not $script:offen[$script:seite]) { return }
    $id = $script:offen[$script:seite]; $quests = $script:seite -ne 'Glossar'
    $titel = $bu.FTitel.Text.Trim(); $text = $bu.FText.Text; $ort = $bu.FOrt.Text.Trim(); $kategorie = $bu.FKategorie.Text.Trim(); $wer = $bu.FWer.Text.Trim(); $adresse = $bu.GOrt.Text.Trim()
    $zeit = $bu.FZeit.Text.Trim(); $zeitOk = $true
    if ($zeit) { if ($zeit -match '^([01]?\d|2[0-3])[:.]([0-5]\d)$') { $zeit = '{0:00}:{1}' -f [int]$Matches[1], $Matches[2] } else { $zeitOk = $false } }
    try {
        Edit-Quests {
            param($ql, $gl)
            $x = $(if ($quests) { $ql } else { $gl }) | Where-Object { $_.id -eq $id }
            if (-not $x) { return }
            $alt = $x.titel
            if ($titel) { $x.titel = $titel }
            if ($quests) { $x.notiz = $text; $x.ort = $ort; $x | Add-Member wer $wer -Force; if ($zeitOk -and $x.datum) { $x.zeit = $zeit } }
            else { $x.text = $text; if ($kategorie) { $x.kategorie = $kategorie }
                if ($adresse -and -not $x.ort -and $x.kategorie -eq 'Allgemein') { $x.kategorie = 'Besondere Orte' }
                $x | Add-Member ort $adresse -Force
                Rename-Bezug $ql $x $alt
            }
        }
        $script:geaendert = -not $zeitOk
        $bu.FStand.Text = if ($zeitOk) { 'Gespeichert' } else { 'Uhrzeit bitte so schreiben: 14:30' }
    } catch { Show-Meldung "Nicht gespeichert: $($_.Exception.Message)" }
}
$eintragsuhr = New-Object Windows.Threading.DispatcherTimer
$eintragsuhr.Interval = [timespan]::FromSeconds(1)
$eintragsuhr.Add_Tick({ Save-Eintrag })
# --- Optionen ---------------------------------------------------------------------------------------
function Set-Design([hashtable]$neu) {
    foreach ($k in $neu.Keys) { $script:einst[$k] = $neu[$k] }
    Update-Farben; Save-Einstellungen; Update-Karte
    if ($script:buch) { Update-DesignSeite }
}

function Update-DesignSeite {
    $bu.KarteAn.Content = if ($script:einst.karte) { 'Minimap ausblenden' } else { 'Minimap anzeigen' }
    $bu.WetterAn.Content = if ($script:einst.wetter) { 'Wetter ausblenden' } else { 'Wetter anzeigen' }
    if (-not $bu.Startort.IsKeyboardFocused) { $bu.Startort.Text = $script:einst.startort }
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
    $script:buch.Add_Closing({ if ($bu.FWer.IsKeyboardFocused) { Save-Personen }; Save-Eintrag })
    $script:buch.Add_Closed({ $script:buch = $null; $script:bu.Clear() })
    $bu.Kopf.Add_MouseLeftButtonDown({ $script:buch.DragMove() })
    $bu.Zu.Add_Click({ $script:buch.Close() })
    $bu.RKalender.Add_Click({ Set-Seite 'Kalender' })
    $bu.RQuests.Add_Click({ Set-Seite 'Quests' })
    $bu.RChronik.Add_Click({ Set-Seite 'Chronik' })
    $bu.FWieder.Add_Click({
        Save-Eintrag
        $q = Get-Quests | Where-Object { $_.id -eq $script:offen[$script:seite] }
        if (-not $q) { return }
        $m = New-Object Windows.Controls.ContextMenu; Add-WiederholMenue $m $q
        $m.PlacementTarget = $bu.FWieder; $m.Placement = 'Bottom'; $m.IsOpen = $true
    })
    $bu.Neu.Add_TextChanged({ if (-not $script:laedt -and $script:seite -eq 'Chronik') { Save-Eintrag; $script:chronikSuche = $bu.Neu.Text; Update-Buch } })
    $bu.RGlossar.Add_Click({ Set-Seite 'Glossar' })
    $bu.ROptionen.Add_Click({ Set-Seite 'Optionen' })
    $bu.BuchMikro.Add_Click({ Switch-Mikro })

    $bu.Frueher.Add_Click({ $script:monat = $script:monat.AddMonths(-1); Update-Buch })
    $bu.Spaeter.Add_Click({ $script:monat = $script:monat.AddMonths(1); Update-Buch })
    $bu.Jetzt.Add_Click({ $script:auswahl = $script:heute; Set-Monat $script:heute; Update-Buch })
    $bu.PlanungAus.Add_Click({ $script:planId = ''; Update-Buch })
    $bu.TagEingabe.Add_KeyDown({
        if ($_.Key -ne 'Return' -or -not $bu.TagEingabe.Text.Trim()) { return }
        Invoke-Aktion {
            $neue = @(ConvertFrom-Freitext $bu.TagEingabe.Text $script:auswahl)
            Edit-Quests { param($l) foreach ($n in $neue) { $l.Add($n) } }
            $bu.TagEingabe.Text = ''
        }
    })

    $bu.Neu.Add_KeyDown({
        if ($_.Key -ne 'Return' -or $script:seite -eq 'Chronik' -or -not $bu.Neu.Text.Trim()) { return }
        Save-Eintrag
        Invoke-Aktion {
            $quests = $script:seite -eq 'Quests'
            $neu = if ($quests) { New-Quest -Titel $bu.Neu.Text.Trim() } else { New-GlossarEintrag $bu.Neu.Text.Trim() $script:neuKategorie '' }
            Edit-Quests { param($ql, $gl) if ($quests) { $ql.Add($neu) } else { $gl.Add($neu) } }
            $bu.Neu.Text = ''
            $script:offen[$script:seite] = $neu.id; $script:eingeklappt[$(if ($quests) { 'Notizbuch' } else { $neu.kategorie })] = $false; $bu.FStand.Text = ''
        }
        $feld = if ($script:neuKategorie) { $bu.GOrt } else { $bu.FText }
        $script:neuKategorie = ''
        [void]$feld.Focus()
    })
    $geschrieben = {
        if ($script:laedt) { return }
        $script:geaendert = $true; $bu.FStand.Text = ''
        $eintragsuhr.Stop(); $eintragsuhr.Start()
    }
    foreach ($n in 'FTitel', 'FText', 'FZeit', 'FOrt', 'FWer', 'FKategorie') { $bu[$n].Add_TextChanged($geschrieben) }
    # Adressen erst mit Enter oder beim Verlassen übernehmen, sonst würde nach halben Adressen gesucht.
    $bu.GOrt.Add_TextChanged({ if (-not $script:laedt) { $script:geaendert = $true; Update-OrtInfo } })
    $script:adresseFertig = { if ($script:buch -and $script:geaendert) { Save-Eintrag; $script:buchStand = ''; Update-Leiste } }
    $bu.GOrt.Add_LostFocus($script:adresseFertig)
    $bu.GOrt.Add_KeyDown({ if ($_.Key -eq 'Return') { & $script:adresseFertig } })
    $bu.FWer.Add_LostFocus({ Save-Personen })
    $bu.FWer.Add_KeyDown({ if ($_.Key -eq 'Return') { Save-Personen } })
    $bu.FOrtWahl.Add_Click({ Show-Auswahl 'FOrt' })
    $bu.FWerWahl.Add_Click({ Show-Auswahl 'FWer' })
    $bu.KStartort.Add_Click({ Save-Eintrag; Set-Startort $bu.GOrt.Text; $script:buchStand = ''; Update-Leiste })
    $bu.KFertig.Add_Click({
        Save-Eintrag
        $id = $script:offen[$script:seite]
        Invoke-Aktion { $q = Get-Quests | Where-Object { $_.id -eq $id }; Set-QuestFertig $id (-not $q.erledigtAm) $script:heute }   # Wiederholungen kommen danach von selbst wieder
    })
    $bu.KHeute.Add_Click({
        Save-Eintrag
        $id = $script:offen[$script:seite]; $neu = ConvertTo-Tag $script:heute
        Invoke-Aktion {
            Set-QuestDatum $id $neu
            # Mit Ort gleich auf der Minimap anzeigen
            if ((Get-Quests | Where-Object { $_.id -eq $id }).ort) { Set-Verfolgt $id }
        }
    })
    $bu.KVerfolgen.Add_Click({ Save-Eintrag; Set-Verfolgt $(if ($script:einst.verfolgt -eq $script:offen[$script:seite]) { '' } else { $script:offen[$script:seite] }); Update-Leiste })
    $bu.KPlanen.Add_Click({ $id = $script:offen[$script:seite]; Start-Planung $id })
    $bu.KNotizbuch.Add_Click({ Save-Eintrag; $id = $script:offen[$script:seite]; Invoke-Aktion { Set-QuestDatum $id '' } })
    $bu.KLoeschen.Add_Click({ $script:geaendert = $false; Remove-MitFrage $script:offen[$script:seite] $bu.FTitel.Text })
    $bu.KarteAn.Add_Click({ $script:einst.karte = -not $script:einst.karte; Save-Einstellungen; Update-DesignSeite; Update-Karte })
    $bu.WetterAn.Add_Click({ $script:einst.wetter = -not $script:einst.wetter; Save-Einstellungen; Update-DesignSeite; Update-Wetter })
    $script:startortSetzen = { Set-Startort $bu.Startort.Text; Update-Karte; Update-Wetter }
    $bu.StartortOk.Add_Click($script:startortSetzen)
    $bu.Startort.Add_KeyDown({ if ($_.Key -eq 'Return') { & $script:startortSetzen } })
    $bu.Deckkraft.Add_ValueChanged({
        if ($script:laedt) { return }
        $script:einst.deckkraft = [int]$bu.Deckkraft.Value
        $bu.DeckkraftText.Text = "$($script:einst.deckkraft) %"
        Set-Ressource 'Hinter' (New-Hintergrund (Get-Palette).hinten ($script:einst.deckkraft / 100))
        Save-Einstellungen
    })
}
