# Das Questbuch: zweites Fenster mit Quests, Kalender, Glossar, Chronik und Optionen. Wird von Questleiste.ps1 geladen.

$script:buch = $null
$script:bu = @{}
$script:seite = 'Quests'
$script:monat = $null          # erster Tag des gezeigten Monats
$script:auswahl = $null        # gewählter Tag im Kalender
$script:planId = ''            # Quest, für die gerade ein Tag gesucht wird
$script:offen = @{ Quests = ''; Glossar = ''; Chronik = '' }   # geöffneter Eintrag je Seite
$script:eingeklappt = @{ 'Vergangene Termine' = $true }
$script:GruppeAktuell = '*Aktuell'   # mit Stern, damit eine eigene Kategorie Aktuell heißen darf
$script:chronikSuche = ''; $script:suche = ''   # suche gilt für Quests und Glossar
$script:felder = [ordered]@{}      # Eingabefelder der geöffneten Quest: Schlüssel -> Textfeld
$script:felderStand = ''; $script:felderId = ''
$script:neuKategorie = ''        # Kategorie für den nächsten neuen Glossareintrag
$script:geaendert = $false
$script:laedt = $false
$script:buchStand = ''

$script:BuchXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Real Life Menu" Width="1080" Height="720" MinWidth="820" MinHeight="520" WindowStyle="None" AllowsTransparency="True"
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
          <Button x:Name="RKarte" Style="{StaticResource Reiter}" Content="Karte"/>
          <Button x:Name="RGlossar" Style="{StaticResource Reiter}" Content="Glossar"/>
          <Button x:Name="RChronik" Style="{StaticResource Reiter}" Content="Chronik"/>
          <Button x:Name="RGourmet" Style="{StaticResource Reiter}" Content="Gourmet"/>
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
            <StackPanel x:Name="SucheFeld" DockPanel.Dock="Top" Margin="0,2,0,6">
              <TextBlock x:Name="SucheText" Foreground="{DynamicResource Leise}" FontSize="12.5" Margin="0,0,0,4"/>
              <TextBox x:Name="Suche"/>
            </StackPanel>
            <Button x:Name="ZKnopf" DockPanel.Dock="Top" Style="{StaticResource Flach}" Content="Zeitübersicht" HorizontalContentAlignment="Left" Margin="0,4,0,4"/>
            <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="Eintraege" Margin="0,0,4,0"/></ScrollViewer>
          </DockPanel>
          <TextBlock x:Name="FeldLeer" Grid.Column="1" Foreground="{DynamicResource Leise}" TextWrapping="Wrap" MaxWidth="420" HorizontalAlignment="Left" Margin="0,24,0,0"/>
          <ScrollViewer x:Name="ZFeld" Grid.Column="1" VerticalScrollBarVisibility="Auto"><StackPanel x:Name="ZInhalt" Margin="6,0,16,0"/></ScrollViewer>
          <DockPanel x:Name="Feld" Grid.Column="1">
            <DockPanel DockPanel.Dock="Top">
            <Button x:Name="FBild" DockPanel.Dock="Left" Style="{StaticResource Flach}" Padding="0" Margin="0,0,14,10" AutomationProperties.Name="Bild der Quest ändern"/>
            <Button x:Name="KMehr" DockPanel.Dock="Right" Style="{StaticResource Flach}" FontFamily="Segoe MDL2 Assets" FontSize="16" Content="&#xE712;" Width="40" Height="40" Padding="0" Margin="10,0,0,10" AutomationProperties.Name="Weitere Möglichkeiten">
                <Button.ContextMenu><ContextMenu>
                  <MenuItem x:Name="KZeit"/>
                  <MenuItem x:Name="KFertig" Header="Erledigt"/>
                  <MenuItem x:Name="KZeitWeg" Header="Zeitmessung abbrechen"/>
                  <MenuItem x:Name="KHeute" Header="Heute angehen"/>
                  <MenuItem x:Name="KVerfolgen" Header="Verfolgen"/>
                  <MenuItem x:Name="KPlanen" Header="Tag wählen"/>
                  <MenuItem x:Name="KNotizbuch" Header="Ins Notizbuch"/>
                  <MenuItem x:Name="KStartort" Header="Als Startort nehmen"/>
                  <MenuItem x:Name="KBild" Header="Bild ändern …"/>
                  <MenuItem x:Name="KFoto"/>
                  <MenuItem x:Name="KFotoWeg" Header="Foto entfernen"/>
                </ContextMenu></Button.ContextMenu>
            </Button>
            <TextBox x:Name="FTitel" VerticalAlignment="Center" FontFamily="{DynamicResource Zier}" FontSize="22" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}" Background="Transparent" BorderThickness="0,0,0,1" Margin="0,0,0,10" AutomationProperties.Name="Titel"/>
            </DockPanel>
            <WrapPanel x:Name="FQuest" DockPanel.Dock="Top" Margin="0,0,0,4">
              <TextBlock Text="Wann" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,6,8"/>
              <TextBlock x:Name="FTag" VerticalAlignment="Center" Margin="0,0,18,8"/>
              <StackPanel x:Name="FZeitFeld" Orientation="Horizontal" Margin="0,0,18,8">
                <TextBlock Text="Uhrzeit" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,6,0"/>
                <TextBox x:Name="FZeit" Width="64" AutomationProperties.Name="Uhrzeit"/>
              </StackPanel>
              <StackPanel x:Name="FArtFeld" Orientation="Horizontal" Margin="0,0,18,8">
                <TextBlock Text="Art" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,6,0"/>
                <Button x:Name="FArt" Style="{StaticResource Flach}" Margin="0"/>
              </StackPanel>
              <StackPanel x:Name="FWiederFeld" Orientation="Horizontal" Margin="0,0,18,8">
                <TextBlock Text="Wiederholung" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,6,0"/>
                <Button x:Name="FWieder" Style="{StaticResource Flach}" Margin="0" AutomationProperties.Name="Wiederholung ändern"/>
              </StackPanel>
              <Button x:Name="FFelder" Style="{StaticResource Flach}" Content="Felder …" Margin="0,0,0,8" ToolTip="Felder dieser Quest ein- und ausblenden" AutomationProperties.Name="Felder wählen"/>
            </WrapPanel>
            <StackPanel x:Name="FGlossar" DockPanel.Dock="Top" Margin="0,0,0,10">
              <WrapPanel>
                <StackPanel Orientation="Horizontal" Margin="0,0,18,8">
                  <TextBlock Text="Kategorie" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBox x:Name="FKategorie" Width="170" AutomationProperties.Name="Kategorie"/>
                  <Button x:Name="FKategorieWahl" Style="{StaticResource Flach}" FontFamily="Segoe MDL2 Assets" FontSize="10" Padding="8" Content="&#xE70D;" Margin="4,0,6,0" AutomationProperties.Name="Kategorie wählen"/>
                  <Button x:Name="GFrage" Style="{StaticResource Flach}" Margin="0" ToolTip="Festlegen, wie die Kategorie in Quests heißt"/>
                </StackPanel>
                <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
                  <TextBlock Text="Adresse" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <TextBox x:Name="GOrt" Width="290" AutomationProperties.Name="Adresse"/>
                </StackPanel>
                <StackPanel x:Name="GSterneFeld" Orientation="Horizontal" Margin="0,0,0,8">
                  <TextBlock Text="Bewertung" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,6,0"/>
                  <StackPanel x:Name="GSterne" Orientation="Horizontal"/>
                </StackPanel>
              </WrapPanel>
              <TextBlock x:Name="GOrtInfo" FontSize="12.5" TextWrapping="Wrap"/>
            </StackPanel>
            <WrapPanel x:Name="FBezug" DockPanel.Dock="Top" Margin="0,0,0,6"/>
            <DockPanel DockPanel.Dock="Bottom" Margin="0,10,0,0">
              <Button x:Name="KLoeschen" DockPanel.Dock="Right" Style="{StaticResource Flach}" Content="Löschen" Margin="0" VerticalAlignment="Top"/>
            </DockPanel>
            <TextBlock x:Name="FStand" DockPanel.Dock="Bottom" Foreground="{DynamicResource Leise}" FontSize="12.5" Margin="0,6,0,0"/>
            <Button x:Name="FFoto" DockPanel.Dock="Right" Style="{StaticResource Flach}" Padding="0" Margin="14,0,0,0" VerticalAlignment="Top" AutomationProperties.Name="Foto groß zeigen"/>
            <TextBox x:Name="FText" AcceptsReturn="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" Padding="12" AutomationProperties.Name="Notizen"/>
          </DockPanel>
        </Grid>
        <Grid x:Name="SKarte">
          <Grid.ColumnDefinitions><ColumnDefinition Width="280"/><ColumnDefinition/></Grid.ColumnDefinitions>
          <DockPanel Margin="0,0,18,0">
            <TextBlock DockPanel.Dock="Top" Text="Auf der Karte finden" Foreground="{DynamicResource Leise}" FontSize="12.5" Margin="0,0,0,4"/>
            <TextBox x:Name="WSuche" DockPanel.Dock="Top" Margin="0,0,0,8" AutomationProperties.Name="Auf der Karte finden"/>
            <ScrollViewer DockPanel.Dock="Top" MaxHeight="290" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Margin="0,0,0,8"><StackPanel x:Name="WFilter"/></ScrollViewer>
            <StackPanel x:Name="WHandyFeld" DockPanel.Dock="Bottom" Margin="0,10,0,0">
              <TextBlock x:Name="WHandyInfo" Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Margin="0,0,0,8"/>
              <Button x:Name="WHandy" Style="{StaticResource Flach}" HorizontalAlignment="Left"/>
            </StackPanel>
            <ScrollViewer VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><StackPanel x:Name="WListe"/></ScrollViewer>
          </DockPanel>
          <Border Grid.Column="1" BorderBrush="{DynamicResource Akzent}" BorderThickness="2" CornerRadius="4">
            <Grid ClipToBounds="True">
              <Grid x:Name="WFlaeche" Background="{DynamicResource Feld}" ClipToBounds="True"><Canvas x:Name="WBild"/></Grid>
              <TextBlock x:Name="WLeer" Text="Leg in den Optionen einen Startort fest oder trag Orte ein, dann erscheint hier die Karte." Foreground="{DynamicResource Leise}" TextWrapping="Wrap" MaxWidth="360" TextAlignment="Center" HorizontalAlignment="Center" VerticalAlignment="Center"/>
              <StackPanel HorizontalAlignment="Right" VerticalAlignment="Top" Margin="10">
                <Button x:Name="WPlus" Style="{StaticResource Flach}" FontFamily="Segoe MDL2 Assets" Content="&#xE710;" Width="38" Height="38" Padding="0" Margin="0,0,0,6" AutomationProperties.Name="Näher ran"/>
                <Button x:Name="WMinus" Style="{StaticResource Flach}" FontFamily="Segoe MDL2 Assets" Content="&#xE738;" Width="38" Height="38" Padding="0" Margin="0,0,0,6" AutomationProperties.Name="Weiter weg"/>
                <Button x:Name="WHeim" Style="{StaticResource Flach}" FontFamily="Segoe MDL2 Assets" Content="&#xE80F;" Width="38" Height="38" Padding="0" Margin="0,0,0,6" AutomationProperties.Name="Zum Startort"/>
                <Button x:Name="WAlles" Style="{StaticResource Flach}" FontFamily="Segoe MDL2 Assets" Content="&#xE740;" Width="38" Height="38" Padding="0" Margin="0" AutomationProperties.Name="Alles zeigen"/>
              </StackPanel>
              <DockPanel VerticalAlignment="Bottom">
                <Border x:Name="WInfo" DockPanel.Dock="Bottom" Background="{DynamicResource HinterFest}" BorderBrush="{DynamicResource Akzent}" BorderThickness="0,2,0,0" Padding="12,6"><ScrollViewer MaxHeight="190" VerticalScrollBarVisibility="Auto"><StackPanel x:Name="WInfoListe"/></ScrollViewer></Border>
                <Border HorizontalAlignment="Right" VerticalAlignment="Bottom" Background="#D9F3EAD0" CornerRadius="4,0,0,0" Padding="6,2">
                  <StackPanel Orientation="Horizontal">
                    <Button x:Name="WQuelle2" Content="© OpenMapTiles" Cursor="Hand"><Button.Template><ControlTemplate TargetType="Button"><TextBlock Text="{TemplateBinding Content}" FontSize="11" Foreground="#3B2A18" Margin="0,0,8,0"/></ControlTemplate></Button.Template></Button>
                    <Button x:Name="WQuelle" Content="© OpenStreetMap" Cursor="Hand"><Button.Template><ControlTemplate TargetType="Button"><TextBlock Text="{TemplateBinding Content}" FontSize="11" Foreground="#3B2A18"/></ControlTemplate></Button.Template></Button>
                  </StackPanel>
                </Border>
              </DockPanel>
            </Grid>
          </Border>
        </Grid>
        <DockPanel x:Name="SGourmet">
          <Grid DockPanel.Dock="Top">
            <TextBlock x:Name="GTitel" FontFamily="{DynamicResource Zier}" FontSize="22" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}" VerticalAlignment="Center"/>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
              <Button x:Name="GFrueher" Style="{DynamicResource Knopf}" Content="&#xE76B;" ToolTip="Monat zurück" AutomationProperties.Name="Gourmet Monat zurück"/>
              <Button x:Name="GJetzt" Style="{StaticResource Flach}" Content="Dieser Monat" Padding="10,3" Margin="4,0"/>
              <Button x:Name="GSpaeter" Style="{DynamicResource Knopf}" Content="&#xE76C;" ToolTip="Monat vor" AutomationProperties.Name="Gourmet Monat vor"/>
            </StackPanel>
          </Grid>
          <Grid DockPanel.Dock="Top" Margin="0,10,0,12">
            <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="320"/></Grid.ColumnDefinitions>
            <StackPanel VerticalAlignment="Center" Margin="0,0,28,0">
              <TextBlock x:Name="GStand" TextWrapping="Wrap" Margin="0,0,0,6"/>
              <Grid x:Name="GFortschritt">
                <ProgressBar x:Name="GBalken" Style="{DynamicResource Balken}" Height="10" Margin="0,0,15,0" AutomationProperties.Name="Fortschritt im Gourmet-Event"/>
                <Grid x:Name="GMedaillen"><Grid.ColumnDefinitions><ColumnDefinition Width="25*"/><ColumnDefinition Width="35*"/><ColumnDefinition Width="40*"/></Grid.ColumnDefinitions></Grid>
              </Grid>
            </StackPanel>
            <Border Grid.Column="1" Background="{DynamicResource Feld}" BorderBrush="{DynamicResource Akzent}" BorderThickness="1" CornerRadius="6" Padding="12,9">
              <DockPanel>
                <Border Width="46" Height="46" CornerRadius="23" BorderThickness="2" BorderBrush="{DynamicResource Akzent}" Margin="0,0,12,0">
                  <TextBlock x:Name="GStufe" FontFamily="{DynamicResource Zier}" FontSize="21" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                </Border>
                <StackPanel VerticalAlignment="Center">
                  <TextBlock x:Name="GStufeTitel" FontFamily="{DynamicResource Zier}" FontSize="16" FontWeight="SemiBold"/>
                  <ProgressBar x:Name="GStufeBalken" Style="{DynamicResource Balken}" Foreground="{DynamicResource Akzent}" Height="6" Margin="0,4,0,4" AutomationProperties.Name="Fortschritt bis zur nächsten Stufe"/>
                  <TextBlock x:Name="GPunkte" Foreground="{DynamicResource Leise}" FontSize="12.5"/>
                </StackPanel>
              </DockPanel>
            </Border>
          </Grid>
          <DockPanel DockPanel.Dock="Bottom" Margin="0,12,0,0">
            <StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Top">
              <Button x:Name="GEigen" Style="{StaticResource Flach}" Content="Eigenes Lebensmittel …"/>
              <Button x:Name="GLeiste" Style="{StaticResource Flach}" Margin="0"/>
            </StackPanel>
            <StackPanel Margin="0,0,16,0">
              <StackPanel Orientation="Horizontal">
                <TextBlock Text="Region" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,6,0"/>
                <TextBox x:Name="GRegion" Width="180" MaxLength="60" AutomationProperties.Name="Region"/>
                <Button x:Name="GRegionWahl" Style="{StaticResource Flach}" FontFamily="Segoe MDL2 Assets" FontSize="10" Padding="8" Content="&#xE70D;" Margin="4,0,8,0" AutomationProperties.Name="Region wählen"/>
                <Button x:Name="GNeuErstellen" Style="{StaticResource Flach}" Content="Neu erstellen" ToolTip="Kalender noch einmal von der KI erstellen lassen"/>
              </StackPanel>
              <TextBlock x:Name="GRegionInfo" Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Margin="0,5,0,0"/>
            </StackPanel>
          </DockPanel>
          <ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel x:Name="GInhalt" Margin="0,0,8,0"/></ScrollViewer>
        </DockPanel>
        <ScrollViewer x:Name="SOptionen" VerticalScrollBarVisibility="Auto">
          <StackPanel MaxWidth="760" HorizontalAlignment="Left">
            <TextBlock Text="Sprache" FontWeight="SemiBold" Margin="0,4,0,8"/>
            <WrapPanel x:Name="SprachListe"/>
            <TextBlock Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Text="Beim Wechsel startet Real Life Menu kurz neu. Deine eigenen Einträge bleiben, wie du sie geschrieben hast. Diktiert wird in der Eingabesprache von Windows, umschalten kannst du sie mit Windows-Taste und Leertaste."/>
            <TextBlock Text="Minimap und Wetter" FontWeight="SemiBold" Margin="0,18,0,8"/>
            <StackPanel Orientation="Horizontal">
              <Button x:Name="KarteAn" Style="{StaticResource Flach}"/>
              <Button x:Name="WetterAn" Style="{StaticResource Flach}"/>
              <TextBlock Text="Startort" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="10,0,6,0"/>
              <TextBox x:Name="Startort" Width="240" AutomationProperties.Name="Startort"/>
              <Button x:Name="StartortOk" Style="{StaticResource Flach}" Content="Übernehmen" Margin="8,0,0,0"/>
            </StackPanel>
            <TextBlock Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Margin="0,6,0,0" Text="Ort oder Adresse für Karte, Routen und Wetter. Startort und Orte deiner Quests gehen dafür an die Dienste von OpenStreetMap, die Kartendaten liefert OpenFreeMap. Das Wetter kommt von Open-Meteo.com, Warnungen vom Deutschen Wetterdienst über Bright Sky. Dorthin geht nur der auf etwa einen Kilometer gerundete Startort."/>
            <TextBlock Text="KI für Sprachbefehle und Saisonkalender" FontWeight="SemiBold" Margin="0,18,0,8"/>
            <WrapPanel x:Name="KiListe"/>
            <TextBlock x:Name="KiInfo" Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Margin="0,0,0,8"/>
            <StackPanel Orientation="Horizontal" Margin="0,0,0,8">
              <TextBlock x:Name="KiSchluesselInfo" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,8,0"/>
              <PasswordBox x:Name="KiSchluessel" Width="230" MaxLength="500" Padding="7,6" Background="{DynamicResource Feld}" Foreground="{DynamicResource Schrift}" CaretBrush="{DynamicResource Schrift}" BorderBrush="{DynamicResource Rand}" Margin="0,0,8,0" AutomationProperties.Name="Schlüssel des KI-Anbieters"/>
              <Button x:Name="KiSpeichern" Style="{StaticResource Flach}" Content="Speichern" AutomationProperties.Name="Schlüssel speichern"/>
              <Button x:Name="KiHolen" Style="{StaticResource Flach}" Content="Schlüssel holen …"/>
              <Button x:Name="KiEntfernen" Style="{StaticResource Flach}" Content="Schlüssel löschen"/>
            </StackPanel>
            <StackPanel Orientation="Horizontal">
              <TextBlock Text="Modell" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,8,0"/>
              <TextBox x:Name="KiModell" Width="190" MaxLength="80" AutomationProperties.Name="KI-Modell"/>
              <Button x:Name="KiModellWahl" Style="{StaticResource Flach}" FontFamily="Segoe MDL2 Assets" FontSize="10" Padding="8" Content="&#xE70D;" Margin="4,0,8,0" AutomationProperties.Name="KI-Modell wählen"/>
              <Button x:Name="KiPruefen" Style="{StaticResource Flach}" Content="Verbindung prüfen"/>
            </StackPanel>
            <TextBlock x:Name="KiStatus" TextWrapping="Wrap" Margin="0,8,0,0" MinHeight="19"/>
            <TextBlock Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Margin="0,4,0,0" Text="Mit jedem Sprachbefehl gehen deine Quests und Glossareinträge an den gewählten Anbieter, hinterlegte Adressen aus dem Glossar nicht. Schlüssel liegen verschlüsselt auf diesem PC und sind nur mit deinem Windows-Konto lesbar."/>
            <TextBlock Text="Quest-Logos" FontWeight="SemiBold" Margin="0,18,0,8"/>
            <Button x:Name="LogoAuto" Style="{StaticResource Flach}" HorizontalAlignment="Left"/>
            <TextBlock x:Name="LogoInfo" Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Margin="0,6,0,0"/>
            <TextBlock Text="Deine Rezensionen" FontWeight="SemiBold" Margin="0,18,0,8"/>
            <TextBlock Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Margin="0,0,0,8" Text="Orte im Glossar kannst du mit Sternen bewerten, der Text steht in den Notizen. Beides erscheint auf der Karte. Deine Google-Rezensionen gibt dir Google als Datei: Wähl bei Google Takeout nur »Maps« mit deinen Orten und Rezensionen aus, lass die Datei erstellen, lade sie und wähl sie hier aus. Jeder bewertete Ort kommt ins Glossar, auch aus Entwürfen. Gelesen wird die Datei nur auf diesem PC."/>
            <WrapPanel>
              <Button x:Name="RezGoogle" Style="{StaticResource Flach}" Content="Google Takeout öffnen …"/>
              <Button x:Name="RezDatei" Style="{StaticResource Flach}" Content="Datei auswählen …"/>
            </WrapPanel>
            <TextBlock x:Name="RezStatus" TextWrapping="Wrap" Margin="0,8,0,0" MinHeight="19"/>
            <TextBlock Text="Handy" FontWeight="SemiBold" Margin="0,18,0,8"/>
            <Button x:Name="HandyAn" Style="{StaticResource Flach}" HorizontalAlignment="Left"/>
            <TextBlock Text="Verbindet ein Android-Handy per USB-Kabel, ohne Internet. Abgeglichen wird jedes Mal, wenn du es anschließt." Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Margin="0,6,0,0"/>
            <StackPanel x:Name="HandyFeld" Margin="0,10,0,0">
              <TextBlock Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Margin="0,0,0,8" Text="Einmal einrichten: In den Einstellungen des Handys unter »Telefoninfo« siebenmal auf die Build-Nummer tippen, bei Xiaomi auf die MIUI- oder OS-Version. Danach in den Entwickleroptionen »USB-Debugging« einschalten und das Handy entsperrt anschließen."/>
              <StackPanel x:Name="HandyLadenFeld">
                <TextBlock Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Margin="0,0,0,8" Text="Dafür braucht es ein kleines Programm von Google, etwa 8 MB. Mit dem Laden nimmst du die Bedingungen von Google an."/>
                <WrapPanel>
                  <Button x:Name="HandyLaden" Style="{StaticResource Flach}" Content="Programm von Google laden"/>
                  <Button x:Name="HandyBedingungen" Style="{StaticResource Flach}" Content="Bedingungen ansehen …"/>
                </WrapPanel>
              </StackPanel>
              <StackPanel x:Name="HandyAppFeld" Margin="0,4,0,14">
                <TextBlock Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Margin="0,0,0,8" Text="Handy-App: Quests, Kalender, Glossar und Gourmet-Event für unterwegs. Beim Anschließen gehen Änderungen in beide Richtungen, und die ältere Seite bekommt die neuere Version."/>
                <Button x:Name="HandyApp" Style="{StaticResource Flach}" HorizontalAlignment="Left"/>
                <Button x:Name="HandyNeu" Style="{StaticResource Flach}" HorizontalAlignment="Left" Margin="0,8,0,0" Content="Neuere Version vom Handy übernehmen"/>
              </StackPanel>
              <StackPanel x:Name="HandyWahl">
                <TextBlock x:Name="HandyKalenderInfo" Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Margin="0,0,0,8"/>
                <WrapPanel x:Name="HandyKalender"/>
              </StackPanel>
              <Button x:Name="HandyLesen" Style="{StaticResource Flach}" Content="Jetzt abgleichen" HorizontalAlignment="Left"/>
              <TextBlock x:Name="HandyStatus" TextWrapping="Wrap" Margin="0,8,0,0" MinHeight="19"/>
            </StackPanel>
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
        $script:buch = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml](Convert-Xaml $script:BuchXaml))))
        if ($script:zeichen) { $script:buch.Icon = $script:zeichen }
        $script:buch.Resources.MergedDictionaries.Add($script:farben)
        $script:buch.Resources['Knopf'] = $fenster.FindResource('Knopf').PSObject.BaseObject
        foreach ($m in [regex]::Matches($script:BuchXaml, 'x:Name="(\w+)"')) { $n = $m.Groups[1].Value; $script:bu[$n] = $script:buch.FindName($n) }
        $script:offen = @{ Quests = ''; Glossar = ''; Chronik = '' }; $script:geaendert = $false; $script:planId = ''; $script:buchStand = ''; $script:felder = [ordered]@{}; $script:felderStand = ''; $script:felderId = ''
        $script:auswahl = $script:heute
        Set-Monat $script:heute
        foreach ($t in $script:Kultur.DateTimeFormat.ShortestDayNames[1, 2, 3, 4, 5, 6, 0]) { $x = New-Text $t 'Leise' 12.5; $x.Margin = '8,0,0,0'; [void]$bu.Wochentage.Children.Add($x) }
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
    $bu.SGourmet.Visibility = if ($seite -eq 'Gourmet') { 'Visible' } else { 'Collapsed' }
    $bu.SKarte.Visibility = if ($seite -eq 'Karte') { 'Visible' } else { 'Collapsed' }
    $bu.SOptionen.Visibility = if ($seite -eq 'Optionen') { 'Visible' } else { 'Collapsed' }
    $bu.SListe.Visibility = if ($seite -in 'Quests', 'Glossar', 'Chronik') { 'Visible' } else { 'Collapsed' }
    $script:laedt = $true; $bu.Neu.Text = if ($seite -eq 'Chronik') { $script:chronikSuche } else { '' }; $script:suche = ''; $bu.Suche.Text = ''; $bu.WSuche.Text = $script:welt.suche; $script:laedt = $false
    foreach ($s in 'Quests', 'Kalender', 'Karte', 'Glossar', 'Chronik', 'Gourmet', 'Optionen') {
        $an = $s -eq $seite
        Set-Farbe $bu["R$s"] $(if ($an) { 'Akzent' } else { 'Leise' })
        if ($an) { Set-Rahmen $bu["R$s"] $true } else { $bu["R$s"].BorderBrush = [Windows.Media.Brushes]::Transparent }
    }
    $script:buchStand = ''
    Update-Buch
    $bu.Eintraege.Parent.ScrollToTop()
}

# Zeichnet nur neu, wenn sich Daten, Tag oder Auswahl geändert haben.
function Update-Buch {
    if (-not $script:buch) { return }
    $stand = "$([IO.File]::GetLastWriteTimeUtc($script:QuestDatei).Ticks)|$($script:heute)|$($script:seite)|$($script:monat)|$($script:auswahl)|$($script:planId)|$($script:offen.Quests)|$($script:offen.Glossar)|$($script:offen.Chronik)|$($script:chronikSuche)|$($script:suche)|$(if ($script:seite -eq 'Chronik' -and $script:laufZeit.stand -eq 'laeuft') { $script:minute })|$($script:einst.verfolgt)|$($script:gourmetMonat)|$($script:gourmetStand)|$(if ($script:seite -eq 'Gourmet') { Get-Region })|$($script:bilderStand)|$($script:einst.startort)|$(@($script:eingeklappt.Keys | Where-Object { $script:eingeklappt[$_] } | Sort-Object))"
    if ($stand -eq $script:buchStand) { return }
    switch ($script:seite) {
        'Optionen' { Update-DesignSeite; Update-RezOptionen }
        'Gourmet' { Update-Gourmet }
        'Karte' { Update-Handykarte; $bu.WFlaeche.UpdateLayout(); Update-Weltkarte }
        'Kalender' { Update-Kalender @(Get-Quests) }
        default { Update-Liste }
    }
    $script:buchStand = $stand
}

# --- Kalender ---------------------------------------------------------------------------------------
function Update-Kalender($alle) {
    $bu.Zeitraum.Text = $script:monat.ToString((L 'MMMM yyyy'), $script:Kultur)
    $erster = $script:monat.AddDays(-(([int]$script:monat.DayOfWeek + 6) % 7))
    $wochen = [Math]::Ceiling((($script:monat - $erster).Days + [datetime]::DaysInMonth($script:monat.Year, $script:monat.Month)) / 7)
    $bu.Raster.Rows = $wochen
    $plan = $alle | Where-Object { $_.id -eq $script:planId }
    $bu.Planung.Visibility = if ($plan) { 'Visible' } else { 'Collapsed' }
    if ($plan) { $bu.PlanungText.Text = (L "Klick auf den Tag für »{0}«" $($plan.titel)) }

    # Platz für Bilder je Tagesfeld: ohne Abstand, Rahmen und Tageszahl
    if (-not $bu.Raster.ActualWidth) { $script:buch.UpdateLayout() }
    $breite = [Math]::Max(60, $bu.Raster.ActualWidth / 7) - 17; $hoehe = [Math]::Max(70, $bu.Raster.ActualHeight / $wochen) - 29
    $bu.Raster.Children.Clear()
    foreach ($i in 0..($wochen * 7 - 1)) {
        $d = $erster.AddDays($i); $imMonat = $d.Month -eq $script:monat.Month
        $eintraege = @(Get-TagesQuests $alle $d $script:heute)
        $zelle = New-FlachKnopf '' $d { Select-Tag $this.Tag }
        $zelle.Margin = '0,0,4,4'; $zelle.Padding = '5,2'; $zelle.HorizontalContentAlignment = 'Stretch'; $zelle.VerticalContentAlignment = 'Top'
        if ($d -ne $script:auswahl) { $zelle.Background = [Windows.Media.Brushes]::Transparent }
        Set-Rahmen $zelle ($d -eq $script:heute)
        if (-not $imMonat) { $zelle.Opacity = 0.4 } elseif ($d -lt $script:heute) { $zelle.Opacity = 0.65 }
        [Windows.Automation.AutomationProperties]::SetName($zelle, (L "{0}, {1} Quests{2}" $($d.ToString((L 'd. MMMM'), $script:Kultur)) $($eintraege.Count) $(if ($eintraege) { ': ' + (($eintraege | ForEach-Object { "$($_.quest.zeit) $($_.quest.titel)".Trim() }) -join ', ') })))

        $s = New-Object Windows.Controls.StackPanel
        $nr = New-Text $(if (-not $imMonat) { $d.ToString((L 'd. MMM'), $script:Kultur) } else { [string]$d.Day }) $(if ($d -eq $script:heute) { 'Akzent' } else { 'Schrift' }) 13
        $nr.FontWeight = 'SemiBold'; [void]$s.Children.Add($nr)
        [void]$s.Children.Add((New-Tagesbilder $eintraege $breite $hoehe))
        $zelle.Content = $s
        [void]$bu.Raster.Children.Add($zelle)
    }

    $bu.TagTitel.Text = $script:auswahl.ToString((L 'dddd, d. MMMM'), $script:Kultur)
    $bu.TagNeu.Visibility = if ($script:auswahl -ge $script:heute) { 'Visible' } else { 'Collapsed' }
    Add-TagesListe $bu.TagListe @(Get-TagesQuests $alle $script:auswahl $script:heute) $script:auswahl
}

function Select-Tag([datetime]$tag) {
    if (-not $script:planId) { $script:auswahl = $tag; Update-Buch; return }
    if ($tag -lt $script:heute) { Show-Meldung (L 'Dieser Tag ist schon vorbei.'); return }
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
    if ((Test-Termin $q) -and [string]::CompareOrdinal($q.datum, (ConvertTo-Tag $script:heute)) -lt 0) { return 'Vergangene Termine' }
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

    $bu.NeuText.Text = if ($istChronik) { (L 'In der Chronik suchen') } elseif ($quests) { (L 'Neue Quest im Notizbuch') } elseif ($script:neuKategorie -eq 'Besondere Orte') { (L 'Neuer besonderer Ort, z. B. Zuhause') } elseif ($script:neuKategorie) { (L "Neu in »{0}«" (Get-Anzeige $script:neuKategorie)) } else { (L 'Neuer Glossareintrag') }
    [Windows.Automation.AutomationProperties]::SetName($bu.Neu, $bu.NeuText.Text)
    $bu.SucheFeld.Visibility = if ($istChronik) { 'Collapsed' } else { 'Visible' }
    $bu.SucheText.Text = if ($quests) { (L 'In den Quests suchen') } else { (L 'Im Glossar suchen') }
    [Windows.Automation.AutomationProperties]::SetName($bu.Suche, $bu.SucheText.Text)
    $wort = if ($istChronik) { '' } else { $script:suche.Trim() }; $wert = @{}; $rang = @{}; $aktuell = @()
    if ($wort) {
        $alle = @($alle | Where-Object {
            $rest = if ($quests) { "$(Get-AngabenTexte $_) $($_.notiz) $(if ($_.datum) { (ConvertFrom-Tag $_.datum).ToString((L 'dddd d. MMMM yyyy'), $script:Kultur) })" } else { "$(Get-Anzeige $_.kategorie) $($_.text) $($_.ort)" }
            $wert[$_.id] = Get-Trefferwert $wort ([string]$_.titel) $rest; $wert[$_.id]
        })
    }
    if (-not $quests) { $rang = Get-GlossarRang $alle @(Get-Quests) $script:heute; if (-not $wort) { $aktuell = @(Get-Aktuelle $alle $rang $script:heute) } }
    $script:ersterTreffer = ''
    $chronik = @(); $mehr = 0
    if ($istChronik) {
        $suche = $script:chronikSuche.Trim()
        $chronik = @(Get-Chronik $alle | Where-Object { -not $suche -or "$($_.quest.titel) $(Get-AngabenTexte $_.quest) $($_.quest.notiz) $((ConvertFrom-Tag $_.tag).ToString((L 'dddd d. MMMM yyyy'), $script:Kultur))".IndexOf($suche, [StringComparison]::CurrentCultureIgnoreCase) -ge 0 })
        $mehr = [Math]::Max(0, $chronik.Count - 200); $chronik = @($chronik | Select-Object -First 200)
    }
    $gruppen = if ($istChronik) { @($chronik | ForEach-Object tag | Select-Object -Unique) }
    elseif ($quests) { 'Aktive Quests', 'Bonusquests', 'Geplant', 'Wiederkehrend', 'Notizbuch', 'Vergangene Termine' }
    elseif ($wort) { @($alle | Group-Object { [string]$_.kategorie } | Sort-Object { -($_.Group | ForEach-Object { $wert[$_.id] } | Measure-Object -Maximum).Maximum }, Name | ForEach-Object Name) }   # beste Treffer zuerst
    else { @($(if ($aktuell) { $script:GruppeAktuell })) + @(@($alle | ForEach-Object { [string]$_.kategorie }) + @(Get-Kategorien | Where-Object { -not $script:Standardfragen.Contains($_.name) } | ForEach-Object name) | Sort-Object -Unique) }
    # Im Glossar stehen Unterkategorien eingerückt unter ihrer Kategorie.
    $baum = @{}
    if (-not $quests -and -not $istChronik -and -not $wort) {
        $kl = @(Get-Kategorien); $da = @($gruppen); $gruppen = @($gruppen | Where-Object { $_ -eq $script:GruppeAktuell }) + @(foreach ($b in (Get-Kategoriebaum $alle $kl)) { $teil = @(Get-Teilbaum $b.name $kl); if (@($teil | Where-Object { $_ -in $da }).Count) { $baum[$b.name] = @{ tiefe = $b.tiefe; ober = $b.ober; teil = $teil }; $b.name } })
    }
    $gruppen = @($gruppen | Where-Object { $null -ne $_ })
    $bu.Eintraege.Children.Clear()
    foreach ($gruppe in $gruppen) {
        $ast = $baum[[string]$gruppe]; $ueber = if ($ast) { $ast.ober }; $versteckt = $false; while ($ueber) { if ($script:eingeklappt[$ueber]) { $versteckt = $true }; $ueber = if ($baum[$ueber]) { $baum[$ueber].ober } }; if ($versteckt) { continue }
        $einzug = 16 * [int]$ast.tiefe
        $istAktuell = $gruppe -eq $script:GruppeAktuell; $ueberschrift = if ($istAktuell) { (L 'Aktuell') } elseif ($quests) { L $gruppe } else { Get-Anzeige $gruppe }
        if ($istChronik) {
            $d = ConvertFrom-Tag $gruppe
            $ueberschrift = switch (($script:heute - $d).Days) { 0 { (L 'Heute') } 1 { (L 'Gestern') } default { $d.ToString((L 'ddd, d. MMMM yyyy'), $script:Kultur) } }
        }
        $mitglieder = @(if ($istChronik) { $chronik | Where-Object { $_.tag -eq $gruppe } | ForEach-Object quest }
        elseif ($quests) { $alle | Where-Object { (Get-Gruppe $_) -eq $gruppe } | Sort-Object { -[int]$wert[$_.id] }, datum, zeit }
        elseif ($istAktuell) { $aktuell | ForEach-Object eintrag }
        else { $alle | Where-Object { [string]$_.kategorie -eq $gruppe } | Sort-Object { -[int]$wert[$_.id] }, { if ($rang[$_.id]) { $rang[$_.id].rang } else { 1000 } }, titel })
        if (-not $mitglieder.Count -and ($quests -or -not $gruppe)) { continue }   # Leere Kategorien bleiben im Glossar sichtbar
        if ($wort -and $mitglieder.Count -and -not $script:ersterTreffer) { $script:ersterTreffer = $mitglieder[0].id }
        $zu = -not $wort -and [bool]$script:eingeklappt[$gruppe]   # beim Suchen ist alles offen
        $k = New-FlachKnopf '' $gruppe { $script:eingeklappt[$this.Tag] = -not $script:eingeklappt[$this.Tag]; Update-Buch }
        $k.Background = [Windows.Media.Brushes]::Transparent; $k.BorderThickness = '0,0,0,1'; $k.HorizontalContentAlignment = 'Stretch'; $k.Padding = '2,5'; $k.Margin = "$einzug,$(if ($einzug) { 4 } else { 10 }),0,4"
        $zeile = New-Object Windows.Controls.DockPanel
        $zahl = New-Text "$(if ($ast) { @($alle | Where-Object { $_.kategorie -in $ast.teil }).Count } else { $mitglieder.Count })" 'Leise' 13; [Windows.Controls.DockPanel]::SetDock($zahl, 'Right'); [void]$zeile.Children.Add($zahl)
        $pf = New-Text ([string][char]$(if ($zu) { 0xE76C } else { 0xE70D })) 'Akzent' 10; $pf.FontFamily = 'Segoe MDL2 Assets'; $pf.VerticalAlignment = 'Center'; $pf.Margin = '0,0,8,0'
        [void]$zeile.Children.Add($pf)
        $name = New-Text $ueberschrift 'Akzent' $(if ($einzug) { 14.5 } else { 16 }); $name.FontWeight = 'SemiBold'; $name.SetResourceReference([Windows.Documents.TextElement]::FontFamilyProperty, 'Zier'); [void]$zeile.Children.Add($name)
        $k.Content = $zeile
        [Windows.Automation.AutomationProperties]::SetName($k, (L "Gruppe {0}" $ueberschrift))
        [void]$bu.Eintraege.Children.Add($k)
        if ($zu) { continue }
        foreach ($m in $mitglieder) {
            $k = New-FlachKnopf '' $m.id { Open-Eintrag $this.Tag }
            $gewaehlt = $eintrag -and $m.id -eq $eintrag.id
            $k.Margin = "$einzug,0,0,2"; $k.Padding = '10,6'; $k.HorizontalContentAlignment = 'Stretch'; $k.BorderThickness = '3,0,0,0'
            if ($gewaehlt) { Set-Rahmen $k $true } else { $k.Background = [Windows.Media.Brushes]::Transparent; $k.BorderBrush = [Windows.Media.Brushes]::Transparent }
            [Windows.Automation.AutomationProperties]::SetName($k, $m.titel)
            $s = New-Object Windows.Controls.StackPanel
            $titel = New-Text $m.titel $(if ($m.bonus) { 'Bonus' } else { 'Schrift' })
            [void]$s.Children.Add($titel)
            $unten = if ($istChronik) { @($m.zeit) + @(Get-AngabenTexte $m) + @((Get-ErsteZeile ([string]$m.notiz))) | Where-Object { $_ } }
            elseif ($gruppe -eq 'Wiederkehrend') {
                $n = if ($m.wiederholung -eq 'nachErledigung') { ConvertFrom-Tag $m.datum } elseif ($m.wiederholung -in 'monatlich', 'jaehrlich' -or $m.abstand -gt 1) { Get-NaechsterTermin $m $script:heute }
                @($(if ($n) { $n.ToString((L 'ddd, d. MMM'), $script:Kultur) }), $m.zeit, (Get-WiederholText $m)) | Where-Object { $_ }
            }
            elseif ($quests) {
                @($(if ($m.id -eq $script:einst.verfolgt) { (L 'Verfolgt') }), $(if ($m.datum) { Get-TagText $m })) + @(Get-AngabenTexte $m) + @($(if (-not $m.datum) { Get-ErsteZeile ([string]$m.notiz) })) | Where-Object { $_ }
            } elseif ($istAktuell) { ($aktuell | Where-Object { $_.eintrag.id -eq $m.id } | Select-Object -First 1).grund } else { @((Get-SterneText $m), $(if ($m.text) { Get-ErsteZeile ([string]$m.text) } else { $m.ort })) | Where-Object { $_ } }
            if ($unten) { $u = New-Text ($unten -join ' · ') 'Leise' 12.5; $u.TextWrapping = 'NoWrap'; $u.TextTrimming = 'CharacterEllipsis'; [void]$s.Children.Add($u) }
            $k.Content = $s
            [void]$bu.Eintraege.Children.Add($k)
        }
    }

    if ($mehr) { $t = New-Text (L "{0} ältere Einträge findest du über die Suche." $mehr) 'Leise' 12.5; $t.Margin = '2,12,0,8'; [void]$bu.Eintraege.Children.Add($t) }

    $bu.Feld.Visibility = if ($eintrag) { 'Visible' } else { 'Collapsed' }
    $bu.FeldLeer.Visibility = if ($eintrag -or $istChronik) { 'Collapsed' } else { 'Visible' }
    $bu.ZFeld.Visibility = if ($istChronik -and -not $eintrag) { 'Visible' } else { 'Collapsed' }; $bu.ZKnopf.Visibility = if ($istChronik) { 'Visible' } else { 'Collapsed' }; Set-Rahmen $bu.ZKnopf ($istChronik -and -not $eintrag)
    if ($istChronik -and -not $eintrag) { Update-Zeituebersicht (-not $chronik.Count -and -not $script:chronikSuche) }
    if ($istChronik -and $script:chronikSuche.Trim() -and -not $chronik.Count) { [void]$bu.Eintraege.Children.Add((New-Text (L 'Dazu gibt es nichts in der Chronik.') 'Leise')) }
    if ($wort -and -not $alle.Count) { [void]$bu.Eintraege.Children.Add((New-Text (L "Nichts gefunden zu »{0}«." $wort) 'Leise')) }
    $bu.FeldLeer.Text = if ($quests) { (L 'Wähle links eine Quest. Ins Notizbuch kommen Quests ohne Tag, die gerade ruhen.') } else { (L 'Im Glossar hältst du fest, was du über Personen, Orte und Dinge wissen willst. Schreib links einen Namen und drück Enter, oder sag zum Beispiel: »Schreib ins Glossar unter Lisa, dass sie keine Erdnüsse verträgt.« Mit einer Adresse wird ein Eintrag zum besonderen Ort, zum Beispiel Zuhause.') }
    if (-not $eintrag) { return }
    Update-QuestBildfeld $eintrag (-not $quests); Update-Foto $eintrag (-not $quests)
    $bu.FQuest.Visibility = if ($quests) { 'Visible' } else { 'Collapsed' }
    $bu.FGlossar.Visibility = if ($quests) { 'Collapsed' } else { 'Visible' }
    $offeneQuest = $quests -and -not $eintrag.erledigtAm -and -not $eintrag.beendet
    $einmalig = $offeneQuest -and -not $eintrag.wiederholung
    $legbar = $offeneQuest -and -not (Test-FesteSerie $eintrag)
    $heuteText = ConvertTo-Tag $script:heute
    $offeneZeit = if ($quests) { Get-OffeneZeit $script:zeiten $eintrag.id }
    foreach ($paar in @('KZeit', $offeneQuest), @('KZeitWeg', [bool]$offeneZeit), @('KFertig', ([bool]$offeneZeit -and $offeneQuest -or ($quests -and -not $eintrag.beendet -and ($einmalig -or $eintrag.erledigtAm -or ($legbar -and [string]::CompareOrdinal($eintrag.datum, $heuteText) -le 0))))), @('KHeute', ($legbar -and $eintrag.datum -ne $heuteText)), @('FWiederFeld', $offeneQuest), @('KVerfolgen', $offeneQuest),
        @('KStartort', (-not $quests -and $eintrag.ort -and $eintrag.ort -ne $script:einst.startort)), @('KPlanen', $legbar), @('KNotizbuch', ($einmalig -and $eintrag.datum)), @('FZeitFeld', ($quests -and $eintrag.datum)), @('FArtFeld', ($offeneQuest -and (Test-ArtWaehlbar $eintrag)))) {
        $bu[$paar[0]].Visibility = if ($paar[1]) { 'Visible' } else { 'Collapsed' }
    }
    if ($quests) {
        $bu.KFertig.Header = if ($eintrag.erledigtAm) { (L 'Wieder öffnen') } elseif ($offeneZeit) { (L 'Beenden') } else { (L 'Erledigt') }
        $bu.KZeit.Header = if (-not $offeneZeit) { (L 'Zeit messen') } elseif ($offeneZeit.stand -eq 'laeuft') { (L 'Pausieren') } else { (L 'Weitermachen') }
        $bu.KVerfolgen.Header = if ($eintrag.id -eq $script:einst.verfolgt) { (L 'Nicht mehr verfolgen') } else { (L 'Auf der Minimap verfolgen') }
        $bu.FArt.Content = if (Test-Termin $eintrag) { (L 'Termin …') } else { (L 'Aufgabe …') }
        $bu.FWieder.Content = (Get-WiederholText $eintrag) + ' …'
        $am = if ($eintrag.datum) { (ConvertFrom-Tag $eintrag.datum).ToString((L 'ddd, d. MMM yyyy'), $script:Kultur) }
        if ((Test-FesteSerie $eintrag)) {
            # Heute schon erledigt? Dann zählt der Termin danach.
            $n = Get-NaechsterTermin $eintrag $script:heute.AddDays($(if (@($eintrag.erledigtTage) -contains $heuteText) { 1 } else { 0 }))
            $am = if ($n) { (L "Nächstes Mal: {0}" $($n.ToString((L 'ddd, d. MMM yyyy'), $script:Kultur))) } else { (L 'Serie beendet') }
        }
        $male = @($eintrag.erledigtTage | Where-Object { $_ }).Count
        $dauer = (Get-Zeitstatistik @($script:zeiten | Where-Object { $_.quest -eq $eintrag.id }) @() '0000' '9999').liste | ForEach-Object schnitt | Select-Object -First 1
        $bu.FTag.Text = $(if ($eintrag.erledigtAm) { (L "Erledigt am {0}" $((ConvertFrom-Tag $eintrag.erledigtAm).ToString((L 'ddd, d. MMM yyyy'), $script:Kultur))) }
            elseif ($eintrag.beendet) { (L 'Gelöscht') } elseif (-not $am) { (L 'Ohne Tag') }
            elseif ($eintrag.wiederholung -eq 'nachErledigung') { (L "Wieder dran: {0}" $am) } else { $am }) + $(if ($male) { (L " · {0}-mal erledigt" $male) }) + $(if ($dauer) { (L ' · im Schnitt {0}' (Get-Zeittext $dauer)) })
    }
    if ($quests) { Update-Felder $eintrag }
    else {
        $frage = Get-Frage $eintrag.kategorie @(Get-Kategorien)
        $bu.GFrage.Content = if ($frage) { (L "In Quests: {0} …" (Get-Anzeige $frage)) } else { (L 'Kein Feld in Quests …') }
        Update-Sternfeld $eintrag
    }
    if (-not $script:geaendert) {
        # Nur bei echtem Unterschied setzen, sonst springt beim Schreiben der Cursor.
        $script:laedt = $true
        $werte = @{ FTitel = $eintrag.titel }
        if ($quests) { $werte.FText = $eintrag.notiz; $werte.FZeit = $eintrag.zeit } else { $werte.FText = $eintrag.text; $werte.FKategorie = Get-Anzeige $eintrag.kategorie; $werte.GOrt = $eintrag.ort }
        foreach ($n in $werte.Keys) { if ($bu[$n].Text -cne [string]$werte[$n]) { $bu[$n].Text = [string]$werte[$n] } }
        if ($quests) { foreach ($s in @($script:felder.Keys)) { $wert = Get-Feldwert $eintrag $s; if ($script:felder[$s].Text -cne $wert) { $script:felder[$s].Text = $wert } } }
        $script:laedt = $false
    }
    Update-Bezug $eintrag $quests
    Update-OrtInfo
}

# Baut die Eingabefelder der Quest auf. Nur bei anderer Quest oder anderen Feldern, sonst verlöre das Schreiben den Cursor.
function Update-Felder($q) {
    $zeigen = @(Get-QuestFelder $q @(Get-Felder @(Get-Glossar) @(Get-Kategorien)))
    $stand = "$($q.id)|$(($zeigen | ForEach-Object { "$($_.schluessel)=$($_.frage)" }) -join '|')"
    if ($stand -eq $script:felderStand -or ($script:geaendert -and $script:felderId -eq $q.id)) { return }
    $script:laedt = $true
    Close-Vorschlag
    foreach ($s in @($script:felder.Keys)) { $bu.FQuest.Children.Remove($script:felder[$s].Parent) }
    $script:felder = [ordered]@{}
    $platz = $bu.FQuest.Children.IndexOf($bu.FZeitFeld) + 1; $nr = 0
    foreach ($f in $zeigen) {
        $nr++; $name = switch ($f.schluessel) { 'ort' { 'FOrt' } 'wer' { 'FWer' } default { "FFeld$nr" } }
        $s = New-Object Windows.Controls.StackPanel; $s.Orientation = 'Horizontal'; $s.Margin = '0,0,18,8'
        $t = New-Text (Get-Anzeige $f.frage) 'Leise'; $t.VerticalAlignment = 'Center'; $t.Margin = '0,0,6,0'; [void]$s.Children.Add($t)
        $box = New-Object Windows.Controls.TextBox; $box.Name = $name; $box.Width = $(if ($f.schluessel -eq 'ort') { 200 } else { 180 }); $box.Tag = $f; $box.Text = Get-Feldwert $q $f.schluessel
        if ($f.schluessel -ne 'ort') { $box.ToolTip = (L 'Mehrere mit Komma trennen') }
        [Windows.Automation.AutomationProperties]::SetName($box, (Get-Anzeige $f.frage)); [void]$s.Children.Add($box)
        $k = New-FlachKnopf ([string][char]0xE70D) $f.schluessel { Show-Auswahl $this.Tag }
        $k.Name = "${name}Wahl"; $k.FontFamily = 'Segoe MDL2 Assets'; $k.FontSize = 10; $k.Padding = '8'; $k.Margin = '4,0,0,0'; $k.ToolTip = (L 'Aus dem Glossar wählen')
        [Windows.Automation.AutomationProperties]::SetName($k, (L "{0} wählen" (Get-Anzeige $f.frage))); [void]$s.Children.Add($k)
        $box.Add_TextChanged({ if (-not $script:laedt) { & $script:geschrieben; Update-Vorschlag $this } })
        $box.Add_LostFocus({ if (-not $script:laedt) { Close-Vorschlag; Save-FeldEintraege } })
        $box.Add_PreviewKeyDown({ Invoke-FeldTaste $this $_ })
        $bu.FQuest.Children.Insert($platz, $s); $platz++
        $script:felder[$f.schluessel] = $box
    }
    $script:felderStand = $stand; $script:felderId = $q.id
    $script:laedt = $false
}

# --- Vorschläge beim Schreiben ---
$script:vorschlag = $null    # @{ popup; box; knoepfe; nr }
function Close-Vorschlag { if ($script:vorschlag) { $script:vorschlag.popup.IsOpen = $false; $script:vorschlag = $null } }
function Get-LetztesWort($box) { if ($box.Tag.schluessel -eq 'ort') { $box.Text.Trim() } else { ($box.Text -split $(if ($box.Tag.schluessel -eq 'wer') { $script:UndMuster } else { '[,;]' }))[-1].Trim() } }
function Update-Vorschlag($box) {
    Close-Vorschlag
    $wort = Get-LetztesWort $box
    if (-not $wort -or -not $box.IsKeyboardFocused) { return }
    $da = @(Get-Werte $box.Tag.schluessel $box.Text)
    $treffer = @(Get-Glossar | Where-Object { $_.kategorie -in $box.Tag.kategorien -and $_.titel -notin $da -and $_.titel.IndexOf($wort, [StringComparison]::CurrentCultureIgnoreCase) -ge 0 } |
        Sort-Object @{ e = { -not $_.titel.StartsWith($wort, [StringComparison]::CurrentCultureIgnoreCase) } }, titel | Select-Object -First 6)
    if (-not $treffer.Count) { return }
    $p = New-Object Windows.Controls.Primitives.Popup; $p.PlacementTarget = $box; $p.Placement = 'Bottom'; $p.VerticalOffset = 2; $p.AllowsTransparency = $true
    $rand = New-Object Windows.Controls.Border; $rand.BorderThickness = 1; $rand.CornerRadius = 4; $rand.Padding = 4; $rand.MinWidth = $box.ActualWidth
    $rand.Resources.MergedDictionaries.Add($script:farben)
    $rand.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'HinterFest'); $rand.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Rand')
    $s = New-Object Windows.Controls.StackPanel; $rand.Child = $s; $p.Child = $rand
    $knoepfe = @(foreach ($g in $treffer) {
        $k = New-FlachKnopf $g.titel $g.titel { Select-Vorschlag $this.Tag }
        $k.Focusable = $false; $k.HorizontalContentAlignment = 'Left'; $k.Margin = 0; $k.Padding = '8,4'; $k.BorderBrush = [Windows.Media.Brushes]::Transparent
        [Windows.Automation.AutomationProperties]::SetName($k, (L "{0} übernehmen" $($g.titel)))
        [void]$s.Children.Add($k); $k
    })
    $script:vorschlag = @{ popup = $p; box = $box; knoepfe = $knoepfe; nr = -1 }
    $p.IsOpen = $true
}
function Add-Feldtext($box, [string]$titel, [bool]$letztesErsetzen) {
    $box.Text = if ($box.Tag.schluessel -eq 'ort') { $titel } else {
        $werte = @(Get-Werte $box.Tag.schluessel $box.Text)
        if ($letztesErsetzen) { $werte = @($werte | Select-Object -SkipLast 1) }
        @($werte + $titel | Select-Object -Unique) -join ', '
    }
    Close-Vorschlag
    $box.CaretIndex = $box.Text.Length
    Save-Eintrag; $script:buchStand = ''; Update-Leiste
}
function Select-Vorschlag([string]$titel) { if ($script:vorschlag) { Add-Feldtext $script:vorschlag.box $titel $true } }
function Invoke-FeldTaste($box, $e) {
    $v = $script:vorschlag; $taste = [string]$e.Key
    if ($v -and $taste -in 'Down', 'Up') {
        $v.nr = ($v.nr + $(if ($taste -eq 'Down') { 1 } elseif ($v.nr -lt 1) { $v.knoepfe.Count - [Math]::Max(0, $v.nr) - 1 } else { -1 })) % $v.knoepfe.Count
        if ($v.nr -lt 0) { $v.nr = $v.knoepfe.Count - 1 }
        for ($i = 0; $i -lt $v.knoepfe.Count; $i++) { if ($i -eq $v.nr) { Set-Rahmen $v.knoepfe[$i] $true } else { $v.knoepfe[$i].BorderBrush = [Windows.Media.Brushes]::Transparent } }
        $e.Handled = $true
    }
    elseif ($v -and $taste -eq 'Escape') { Close-Vorschlag; $e.Handled = $true }
    elseif ($taste -eq 'Return') {
        if ($v -and $v.nr -ge 0) { Select-Vorschlag $v.knoepfe[$v.nr].Tag } else { Close-Vorschlag; Save-FeldEintraege }
        $e.Handled = $true
    }
}

# Verknüpfungen: bei Quests die Einträge zu ihren Feldern, im Glossar die Quests, in denen der Eintrag vorkommt.
function Update-Bezug($eintrag, [bool]$istQuest) {
    $bu.FBezug.Children.Clear()
    $links = @(if ($istQuest) {
        foreach ($g in @(Get-Glossar)) { if (Test-Nennung $eintrag $g.titel) { [pscustomobject]@{ id = $g.id; text = $g.titel } } }
    } else {
        $treffer = @(Get-Quests | Where-Object { Test-Nennung $_ $eintrag.titel })
        # Offenes zuerst, dann das zuletzt Erledigte
        foreach ($q in ($treffer | Sort-Object @{ e = { [bool]($_.erledigtAm -or $_.beendet) } }, @{ e = { $_.datum }; Descending = $true } | Select-Object -First 8)) {
            [pscustomobject]@{ id = $q.id; text = $q.titel + $(if ($q.erledigtAm) { (L ' (erledigt)') } elseif ($q.datum) { ', ' + (ConvertFrom-Tag $q.datum).ToString((L 'd. MMM'), $script:Kultur) }) }
        }
    })
    if (-not $links) { return }
    $t = New-Text $(if ($istQuest) { (L 'Im Glossar') } else { (L 'Quests') }) 'Leise'; $t.VerticalAlignment = 'Center'; $t.Margin = '0,0,8,6'; [void]$bu.FBezug.Children.Add($t)
    foreach ($l in $links) {
        $k = New-FlachKnopf $l.text $l.id $(if ($istQuest) { { Show-Glossar $this.Tag } } else { { Show-Quest $this.Tag } })
        $k.Padding = '9,3'; $k.Margin = '0,0,6,6'; $k.FontSize = 12.5
        [Windows.Automation.AutomationProperties]::SetName($k, (L "{0} öffnen" $($l.text)))
        [void]$bu.FBezug.Children.Add($k)
    }
}

# Zeigt unter der Adresse, was die Ortssuche wirklich gefunden hat.
function Update-OrtInfo {
    if (-not $script:buch -or $script:seite -ne 'Glossar' -or -not $script:offen.Glossar) { return }
    $text = $bu.GOrt.Text.Trim(); $farbe = 'Leise'
    $g = Get-Glossar | Where-Object { $_.id -eq $script:offen.Glossar }
    $bu.GOrtInfo.Text = if ($text -ne [string]$g.ort) { (L 'Mit Enter übernehmen') }
    elseif (-not $text) { $(if ((Get-FeldSchluessel (Get-Frage $g.kategorie @(Get-Kategorien)) @(Get-Kategorien)) -eq 'wer') { (L 'Mit einer Adresse führt dich die Karte zu dieser Person, wenn in der Quest kein Ort steht.') } else { (L 'Mit Adresse, Ortsnamen oder Koordinaten erscheint der Eintrag auf der Karte. Bei Quests reicht dann der Name.') }) }
    else {
        $heim = if ($script:einst.startort) { Get-Ort $script:einst.startort $null }
        if ($script:einst.startort -and -not $heim) { (L 'Wird gesucht …') }
        else {
            if ($heim.fehlt) { $heim = $null }
            $ort = Get-GlossarOrt $g $heim
            if ($ort.fehlt) { $farbe = 'Fehler'; (L 'Nicht gefunden. Versuch es genauer, zum Beispiel mit Straße, Hausnummer und Stadt.') }
            elseif ($ort) { $farbe = 'Fertig'; (L "Gefunden: {0}" $(Get-KurzName $ort.name $text)) }
            elseif ($script:sperre["ort:$(Get-OrtSchluessel $text $heim)|genau"]) { (L 'Die Ortssuche ist gerade nicht erreichbar.') } else { (L 'Wird gesucht …') }
        }
    }
    Set-Farbe $bu.GOrtInfo $farbe
}

# Auswahl neben einem Feld: Glossareinträge aus den Kategorien, die zu ihm gehören
function Show-Auswahl([string]$s) {
    Close-Vorschlag
    $box = $script:felder[$s]; $f = $box.Tag
    $menue = New-Object Windows.Controls.ContextMenu
    foreach ($g in @(Get-Glossar | Where-Object { $_.kategorie -in $f.kategorien } | Sort-Object titel)) {
        New-Menuepunkt $menue $g.titel @($s, $g.titel) { Add-Feldtext $script:felder[$this.Tag[0]] $this.Tag[1] $false; Save-FeldEintraege }
    }
    foreach ($n in $f.kategorien) {
        $text = if ($n -eq 'Besondere Orte') { (L 'Neuer besonderer Ort …') } else { (L "Neu in »{0}« …" (Get-Anzeige $n)) }
        New-Menuepunkt $menue $text $n { $n = $this.Tag; Set-Seite 'Glossar'; $script:neuKategorie = $n; $script:buchStand = ''; Update-Buch; [void]$bu.Neu.Focus() }
    }
    $menue.PlacementTarget = $box.Parent.Children[2]; $menue.Placement = 'Bottom'; $menue.IsOpen = $true
}

# Welche Felder zeigt diese Quest?
function Show-FeldWahl {
    Save-Eintrag
    $q = Get-Quests | Where-Object { $_.id -eq $script:offen[$script:seite] }
    if (-not $q) { return }
    $menue = New-Object Windows.Controls.ContextMenu
    $felder = @(Get-Felder @(Get-Glossar) @(Get-Kategorien)); $sichtbar = @(Get-QuestFelder $q $felder)
    foreach ($f in $felder + @($sichtbar | Where-Object { $_.schluessel -notin @($felder | ForEach-Object schluessel) })) {
        New-Menuepunkt $menue (Get-Anzeige $f.frage) @($q.id, $f.schluessel, (Get-Anzeige $f.frage)) {
            $id = $this.Tag[0]; $s = $this.Tag[1]; $an = -not $this.IsChecked
            $wert = Get-Feldwert (Get-Quests | Where-Object { $_.id -eq $id }) $s
            if (-not $an -and $wert -and [Windows.MessageBox]::Show((L "»{0}« aus dieser Quest entfernen? Dort steht: {1}" $($this.Tag[2]) $wert), 'Real Life Menu', 'YesNo', 'Question') -ne 'Yes') { return }
            Invoke-Aktion { Edit-Quests { param($ql, $gl, $kl) Set-FeldSichtbar ($ql | Where-Object { $_.id -eq $id }) $s $an @(Get-Felder $gl $kl) } }
            if ($an -and $script:felder[$s]) { [void]$script:felder[$s].Focus() }
        }
        $menue.Items[$menue.Items.Count - 1].IsChecked = $f.schluessel -in @($sichtbar | ForEach-Object schluessel)
    }
    New-Menuepunkt $menue (L 'Neue Kategorie …') '' { Show-Kategorien -neu }
    New-Menuepunkt $menue (L 'Kategorien verwalten …') '' { Show-Kategorien }
    $menue.PlacementTarget = $bu.FFelder; $menue.Placement = 'Bottom'; $menue.IsOpen = $true
}

function Show-KategorieWahl {
    $menue = New-Object Windows.Controls.ContextMenu
    foreach ($b in (Get-Kategoriebaum @(Get-Glossar) @(Get-Kategorien))) { New-Menuepunkt $menue (('      ' * $b.tiefe) + (Get-Anzeige $b.name)) $b.name { $bu.FKategorie.Text = Get-Anzeige $this.Tag; & $script:adresseFertig } }
    New-Menuepunkt $menue (L 'Neue Kategorie …') '' { Show-Kategorien -neu }
    New-Menuepunkt $menue (L 'Kategorien verwalten …') '' { Show-Kategorien }
    $menue.PlacementTarget = $bu.FKategorieWahl; $menue.Placement = 'Bottom'; $menue.IsOpen = $true
}

# Neue Namen aus den Feldern ins Glossar übernehmen. Erst beim Verlassen des Felds, sonst entstünden halbe Namen.
function Save-FeldEintraege {
    if (-not $script:buch -or $script:seite -notin 'Quests', 'Chronik') { return }
    Save-Eintrag
    $id = $script:felderId; $q = Get-Quests | Where-Object { $_.id -eq $id }
    if (-not $q) { return }
    $probe = New-Object 'System.Collections.Generic.List[object]'; foreach ($g in @(Get-Glossar)) { $probe.Add($g) }
    if (-not @(Add-FeldEintraege $probe @(Get-Kategorien) $q).Count) { return }
    $fertig = @{ n = @() }
    Invoke-Aktion { Edit-Quests { param($ql, $gl, $kl) $fertig.n = @(Add-FeldEintraege $gl $kl ($ql | Where-Object { $_.id -eq $id })) } }
    if ($fertig.n) { Show-Meldung (L "Neu im Glossar: {0}" $($fertig.n -join ', ')) 'Fertig' }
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
    $titel = $bu.FTitel.Text.Trim(); $text = $bu.FText.Text; $kategorie = Get-Kennung $bu.FKategorie.Text.Trim(); $adresse = $bu.GOrt.Text.Trim()
    $zeit = $bu.FZeit.Text.Trim(); $zeitOk = $true
    if ($zeit) { if ($zeit -match '^([01]?\d|2[0-3])[:.]([0-5]\d)$') { $zeit = '{0:00}:{1}' -f [int]$Matches[1], $Matches[2] } else { $zeitOk = $false } }
    $werte = @{}
    if ($quests -and $script:felderId -eq $id) { foreach ($s in $script:felder.Keys) { $werte[$s] = $script:felder[$s].Text.Trim() } }
    try {
        Edit-Quests {
            param($ql, $gl, $kl)
            $x = $(if ($quests) { $ql } else { $gl }) | Where-Object { $_.id -eq $id }
            if (-not $x) { return }
            $alt = $x.titel; $katAlt = $x.kategorie
            if ($titel) { $x.titel = $titel }
            if ($quests) { $x.notiz = $text; foreach ($s in $werte.Keys) { Set-Feldwert $x $s $werte[$s] }; if ($zeitOk -and $x.datum) { $x.zeit = $zeit } }
            else { $x.text = $text
                if ($adresse -and -not $x.ort -and $x.kategorie -eq 'Allgemein') { $x.kategorie = 'Besondere Orte' }
                $x | Add-Member ort $adresse -Force
                Rename-Bezug $ql $x $alt
                if ($kategorie -ne $katAlt) { Set-EintragKategorie $ql $gl $kl $x $kategorie }
            }
        }
        $script:geaendert = -not $zeitOk
        $bu.FStand.Text = if ($zeitOk) { (L 'Gespeichert') } else { (L 'Uhrzeit bitte so schreiben: 14:30') }
    } catch { Show-Meldung (L "Nicht gespeichert: {0}" $($_.Exception.Message)) }
}
$eintragsuhr = New-Object Windows.Threading.DispatcherTimer
$eintragsuhr.Interval = [timespan]::FromSeconds(1)
$eintragsuhr.Add_Tick({ Save-Eintrag })
# --- Optionen ---------------------------------------------------------------------------------------
# Alle Fenster sind schon beschriftet, deshalb startet die Leiste neu und öffnet wieder die Optionen.
function Switch-Sprache([string]$kuerzel) {
    if ($kuerzel -eq $script:sprache) { return }
    Save-Eintrag
    $script:einst.sprache = $kuerzel; $script:neustart = $true
    $fenster.Close()
}
function Set-Design([hashtable]$neu) {
    foreach ($k in $neu.Keys) { $script:einst[$k] = $neu[$k] }
    Update-Farben; Save-Einstellungen; Update-Karte
    if ($script:buch) { Update-DesignSeite }
}

function Update-DesignSeite {
    $bu.KarteAn.Content = if ($script:einst.karte) { (L 'Minimap ausblenden') } else { (L 'Minimap anzeigen') }
    $bu.WetterAn.Content = if ($script:einst.wetter) { (L 'Wetter ausblenden') } else { (L 'Wetter anzeigen') }
    if (-not $bu.Startort.IsKeyboardFocused) { $bu.Startort.Text = $script:einst.startort }
    $bu.SprachListe.Children.Clear()
    foreach ($kuerzel in $script:Sprachen.Keys) {
        $k = New-FlachKnopf $script:Sprachen[$kuerzel] $kuerzel { Switch-Sprache $this.Tag }; $k.Margin = '0,0,8,8'
        Set-Rahmen $k ($kuerzel -eq $script:sprache)
        [void]$bu.SprachListe.Children.Add($k)
    }
    Update-KiFeld; Update-LogoOptionen; Update-HandyOptionen
    $bu.DesignListe.Children.Clear()
    foreach ($name in $script:Designs.Keys) {
        $d = $script:Designs[$name]
        $k = New-FlachKnopf '' $name { Set-Design @{ design = $this.Tag; hinten = ''; schrift = ''; akzent = '' } }
        $k.Width = 118; $k.Height = 74; $k.Background = New-Hintergrund $d.hinten; $k.BorderThickness = 2
        Set-Rahmen $k ($name -eq $script:einst.design -and -not ($script:einst.hinten -or $script:einst.schrift -or $script:einst.akzent))
        [Windows.Automation.AutomationProperties]::SetName($k, (L "Design {0}" (L $name)))
        $s = New-Object Windows.Controls.StackPanel
        $t = New-Text (L $name); $t.Foreground = New-Pinsel (ConvertTo-Farbe $d.schrift); $t.FontWeight = 'SemiBold'; $t.HorizontalAlignment = 'Center'
        $b = New-Object Windows.Controls.Border; $b.Width = 34; $b.Height = 4; $b.Margin = '0,8,0,0'; $b.Background = New-Pinsel (ConvertTo-Farbe $d.akzent)
        [void]$s.Children.Add($t); [void]$s.Children.Add($b)
        $k.Content = $s
        [void]$bu.DesignListe.Children.Add($k)
    }
    $bu.MusterListe.Children.Clear()
    foreach ($m in $script:Muster) {
        $k = New-FlachKnopf (L $m) $m { Set-Design @{ muster = $this.Tag } }
        Set-Rahmen $k ($m -eq $script:einst.muster)
        [void]$bu.MusterListe.Children.Add($k)
    }
    $bu.FarbListe.Children.Clear()
    $p = Get-Palette
    foreach ($f in @((L 'Hintergrund'), 'hinten', $p.hinten[0]), @((L 'Schrift'), 'schrift', $p.schrift), @((L 'Akzent'), 'akzent', $p.akzent)) {
        $k = New-FlachKnopf '' @($f[1], $f[2]) {
            $welche = $this.Tag[0]; $farbe = Select-EigeneFarbe $this.Tag[1]
            if ($farbe) { Set-Design @{ $welche = $farbe } }
        }
        [Windows.Automation.AutomationProperties]::SetName($k, (L "{0} wählen" $($f[0])))
        $s = New-Object Windows.Controls.StackPanel; $s.Orientation = 'Horizontal'
        $b = New-Object Windows.Controls.Border; $b.Width = 20; $b.Height = 20; $b.CornerRadius = 3; $b.Margin = '0,0,8,0'; $b.BorderThickness = 1
        $b.Background = New-Pinsel (ConvertTo-Farbe $f[2]); $b.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Rand')
        [void]$s.Children.Add($b); [void]$s.Children.Add((New-Text $f[0] 'Schrift'))
        $k.Content = $s
        [void]$bu.FarbListe.Children.Add($k)
    }
    if ($script:einst.hinten -or $script:einst.schrift -or $script:einst.akzent) {
        [void]$bu.FarbListe.Children.Add((New-FlachKnopf (L 'Zurücksetzen') $null { Set-Design @{ hinten = ''; schrift = ''; akzent = '' } }))
    }
    $bu.Lesbarkeit.Visibility = if ($script:lesbar) { 'Collapsed' } else { 'Visible' }
    $script:laedt = $true
    $bu.Deckkraft.Value = $script:einst.deckkraft
    $script:laedt = $false
    $bu.DeckkraftText.Text = "$($script:einst.deckkraft) %"
}

# --- Klicks -----------------------------------------------------------------------------------------
function Register-BuchKlicks {
    $script:buch.Add_Closing({ Close-Vorschlag; Save-FeldEintraege; Save-Eintrag })
    $script:buch.Add_Closed({ $script:buch = $null; $script:bu.Clear() })
    $bu.Kopf.Add_MouseLeftButtonDown({ $script:buch.DragMove() })
    $bu.Zu.Add_Click({ $script:buch.Close() })
    $bu.RKalender.Add_Click({ Set-Seite 'Kalender' })
    $bu.RQuests.Add_Click({ Set-Seite 'Quests' })
    $bu.RChronik.Add_Click({ Set-Seite 'Chronik' })
    $bu.FArt.Add_Click({
        Save-Eintrag
        $q = Get-Quests | Where-Object { $_.id -eq $script:offen[$script:seite] }
        if (-not $q) { return }
        $m = New-Object Windows.Controls.ContextMenu; Add-ArtMenue $m $q
        $m.PlacementTarget = $this; $m.Placement = 'Bottom'; $m.IsOpen = $true
    })
    $bu.FWieder.Add_Click({
        Save-Eintrag
        $q = Get-Quests | Where-Object { $_.id -eq $script:offen[$script:seite] }
        if (-not $q) { return }
        $m = New-Object Windows.Controls.ContextMenu; Add-WiederholMenue $m $q
        $m.PlacementTarget = $bu.FWieder; $m.Placement = 'Bottom'; $m.IsOpen = $true
    })
    $bu.Suche.Add_TextChanged({ if (-not $script:laedt) { Save-Eintrag; $script:suche = $bu.Suche.Text; Update-Buch; $bu.Eintraege.Parent.ScrollToTop() } })
    $bu.Suche.Add_KeyDown({
        if ($_.Key -eq 'Escape') { $bu.Suche.Text = ''; $_.Handled = $true }
        elseif ($_.Key -eq 'Return' -and $script:ersterTreffer) { Open-Eintrag $script:ersterTreffer }
    })
    $bu.Neu.Add_TextChanged({ if (-not $script:laedt -and $script:seite -eq 'Chronik') { Save-Eintrag; $script:chronikSuche = $bu.Neu.Text; Update-Buch } })
    $bu.RGlossar.Add_Click({ Set-Seite 'Glossar' })
    $bu.RGourmet.Add_Click({ Set-Seite 'Gourmet' })
    Register-KartenKlicks
    Register-GourmetKlicks
    Register-KiKlicks
    Register-BildKlicks
    Register-HandyKlicks; Register-RezKlicks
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
            $script:laedt = $true; $script:suche = ''; $bu.Suche.Text = ''; $script:laedt = $false
            $script:offen[$script:seite] = $neu.id; $script:eingeklappt[$(if ($quests) { 'Notizbuch' } else { $neu.kategorie })] = $false; $bu.FStand.Text = ''
        }
        $feld = if ($script:neuKategorie -eq 'Besondere Orte') { $bu.GOrt } else { $bu.FText }
        $script:neuKategorie = ''
        [void]$feld.Focus()
    })
    $script:geschrieben = {
        if ($script:laedt) { return }
        $script:geaendert = $true; $bu.FStand.Text = ''
        $eintragsuhr.Stop(); $eintragsuhr.Start()
    }
    foreach ($n in 'FTitel', 'FText', 'FZeit') { $bu[$n].Add_TextChanged($script:geschrieben) }
    # Adressen erst mit Enter oder beim Verlassen übernehmen, sonst würde nach halben Adressen gesucht.
    $bu.GOrt.Add_TextChanged({ if (-not $script:laedt) { $script:geaendert = $true; Update-OrtInfo } })
    $script:adresseFertig = { if ($script:buch -and $script:geaendert) { Save-Eintrag; $script:buchStand = ''; Update-Leiste } }
    $bu.GOrt.Add_LostFocus($script:adresseFertig)
    $bu.GOrt.Add_KeyDown({ if ($_.Key -eq 'Return') { & $script:adresseFertig } })
    # Kategorie ebenso, sonst entstünde aus jedem halben Wort eine.
    $bu.FKategorie.Add_TextChanged({ if (-not $script:laedt) { $script:geaendert = $true } })
    $bu.FKategorie.Add_LostFocus($script:adresseFertig)
    $bu.FKategorie.Add_KeyDown({ if ($_.Key -eq 'Return') { & $script:adresseFertig } })
    $bu.FKategorieWahl.Add_Click({ Show-KategorieWahl })
    $bu.GFrage.Add_Click({ Show-Kategorien })
    $bu.FFelder.Add_Click({ Show-FeldWahl })
    $bu.KMehr.Add_Click({ $m = $bu.KMehr.ContextMenu; $m.PlacementTarget = $bu.KMehr; $m.Placement = 'Bottom'; $m.IsOpen = $true })
    $bu.KStartort.Add_Click({ Save-Eintrag; Set-Startort $bu.GOrt.Text; $script:buchStand = ''; Update-Leiste })
    $bu.ZKnopf.Add_Click({ Save-Eintrag; $script:offen.Chronik = ''; Update-Buch })
    $bu.KZeit.Add_Click({ $id = $script:offen[$script:seite]; Switch-Zeit $id $(if ((Get-OffeneZeit $script:zeiten $id).stand -eq 'laeuft') { 'pause' } else { 'start' }) })
    $bu.KZeitWeg.Add_Click({ Remove-Zeit $script:offen[$script:seite] })
    $bu.KFertig.Add_Click({
        Save-Eintrag
        $id = $script:offen[$script:seite]
        if (Get-OffeneZeit $script:zeiten $id) { Stop-Zeit $id; return }
        Invoke-Aktion { $q = Get-Quests | Where-Object { $_.id -eq $id }; Set-QuestFertig $id (-not $q.erledigtAm) $script:heute }   # Wiederholungen kommen danach von selbst wieder
    })
    $bu.KHeute.Add_Click({
        Save-Eintrag
        $id = $script:offen[$script:seite]; $neu = ConvertTo-Tag $script:heute
        Invoke-Aktion {
            Set-QuestDatum $id $neu
            # Mit Ort gleich auf der Minimap anzeigen
            if (Get-Zielort (Get-Quests | Where-Object { $_.id -eq $id })) { Set-Verfolgt $id }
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
