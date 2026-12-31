# Fenster »Eigener Abstand«: alle 3 Wochen, alle 2 Monate oder 10 Tage nach dem Abhaken. Wird von Questleiste.ps1 geladen.

$script:WiederXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Wiederholung" Width="460" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True" ShowInTaskbar="False"
        Background="Transparent" ResizeMode="NoResize" WindowStartupLocation="CenterScreen" FontFamily="Segoe UI" FontSize="14"
        Foreground="{DynamicResource Schrift}" UseLayoutRounding="True">
  RESSOURCEN
  <Border Background="{DynamicResource HinterFest}" BorderBrush="{DynamicResource Akzent}" BorderThickness="1" CornerRadius="8">
    <StackPanel Margin="22,18,22,20">
      <TextBlock x:Name="Titel" FontFamily="{DynamicResource Zier}" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}" TextWrapping="Wrap"/>
      <StackPanel x:Name="Rhythmus" Orientation="Horizontal" Margin="0,16,0,0">
        <TextBlock Text="Alle" VerticalAlignment="Center" Margin="0,0,10,0"/>
        <TextBox x:Name="Zahl" Width="48" TextAlignment="Center" MaxLength="3" Margin="0,0,10,0" AutomationProperties.Name="Anzahl"/>
        <RadioButton x:Name="Tage" GroupName="Einheit" Style="{StaticResource Wahl}" Content="Tage"/>
        <RadioButton x:Name="Wochen" GroupName="Einheit" Style="{StaticResource Wahl}" Content="Wochen"/>
        <RadioButton x:Name="Monate" GroupName="Einheit" Style="{StaticResource Wahl}" Content="Monate"/>
        <RadioButton x:Name="Jahre" GroupName="Einheit" Style="{StaticResource Wahl}" Content="Jahre"/>
      </StackPanel>
      <RadioButton x:Name="Fest" GroupName="Art" Style="{StaticResource Wahl}" Margin="0,16,0,6" HorizontalContentAlignment="Left">
        <StackPanel><TextBlock Text="Nach Kalender"/><TextBlock Text="Immer im gleichen Rhythmus. Verpasst du einen Tag, geht es beim nächsten Termin weiter." FontSize="12.5" Foreground="{DynamicResource Leise}" TextWrapping="Wrap"/></StackPanel>
      </RadioButton>
      <RadioButton x:Name="Nach" GroupName="Art" Style="{StaticResource Wahl}" Margin="0" HorizontalContentAlignment="Left">
        <StackPanel><TextBlock Text="Ab dem Abhaken"/><TextBlock Text="Bleibt stehen, bis du sie abhakst. Erst dann läuft der Abstand." FontSize="12.5" Foreground="{DynamicResource Leise}" TextWrapping="Wrap"/></StackPanel>
      </RadioButton>
      <RadioButton x:Name="Raum" GroupName="Art" Style="{StaticResource Wahl}" Margin="0,6,0,0" HorizontalContentAlignment="Left">
        <StackPanel><TextBlock Text="Über mehrere Tage"/><TextBlock Text="Ein Ereignis am Stück, zum Beispiel ein Urlaub. Es steht unter »Geplant«." FontSize="12.5" Foreground="{DynamicResource Leise}" TextWrapping="Wrap"/></StackPanel>
      </RadioButton>
      <Grid Margin="0,16,0,0">
        <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="16"/><ColumnDefinition/></Grid.ColumnDefinitions>
        <StackPanel><TextBlock x:Name="StartText" FontSize="12.5" Margin="0,0,0,4"/><TextBox x:Name="Start" AutomationProperties.Name="Erster Tag"/></StackPanel>
        <StackPanel x:Name="EndeFeld" Grid.Column="2"><TextBlock x:Name="EndeText" FontSize="12.5" Margin="0,0,0,4"/><TextBox x:Name="Ende" AutomationProperties.Name="Letzter Tag"/></StackPanel>
      </Grid>
      <TextBlock x:Name="Vorschau" FontSize="12.5" TextWrapping="Wrap" Margin="0,12,0,0" MinHeight="34"/>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,12,0,0">
        <Button x:Name="Abbrechen" Style="{StaticResource Flach}" Content="Abbrechen" IsCancel="True"/>
        <Button x:Name="Speichern" Style="{StaticResource Flach}" Content="Speichern" IsDefault="True" Margin="0"/>
      </StackPanel>
    </StackPanel>
  </Border>
</Window>
'@
$script:WahlStil = @'
    <Style x:Key="Wahl" TargetType="RadioButton">
      <Setter Property="Foreground" Value="{DynamicResource Schrift}"/><Setter Property="Margin" Value="0,0,6,0"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="RadioButton">
          <Border x:Name="b" Background="{DynamicResource Feld}" BorderBrush="{DynamicResource Rand}" BorderThickness="1.5" CornerRadius="4" Padding="10,6">
            <ContentPresenter HorizontalAlignment="{TemplateBinding HorizontalContentAlignment}"/>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
            <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
            <Trigger Property="IsChecked" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="{DynamicResource Akzent}"/></Trigger>
            <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.4"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
  </Window.Resources>
'@

function ConvertFrom-DatumText([string]$text) {
    $d = [datetime]::MinValue; $t = $text.Trim()
    foreach ($f in (L 'd.M.yyyy'), 'yyyy-M-d', 'd.M.yyyy', 'd.M.yy', 'd.M.', 'd.M') {
        if ([datetime]::TryParseExact($t, $f, $script:Kultur, 'None', [ref]$d)) {
            if ($f -in 'd.M.', 'd.M' -and $d -lt $script:heute) { $d = $d.AddYears(1) }
            return $d
        }
    }
    throw (L 'Das Datum bitte so schreiben: 18.1.2027')
}

# Liest die Felder und liefert Art, Abstand und ersten Tag. Unklares wird zur Fehlermeldung.
function Get-WiederWahl {
    $n = 0; $letzter = ''
    if (-not $wd.Nach.IsChecked -and $wd.Ende.Text.Trim()) {
        $letzter = ConvertTo-Tag (ConvertFrom-DatumText $wd.Ende.Text)
        if ([string]::CompareOrdinal($letzter, (ConvertTo-Tag (ConvertFrom-DatumText $wd.Start.Text))) -lt $(if ($wd.Raum.IsChecked) { 1 } else { 0 })) { throw (L 'Der letzte Tag muss nach dem ersten liegen.') }
    }
    if ($wd.Raum.IsChecked) {
        if (-not $letzter) { throw (L 'Wann ist der letzte Tag?') }
        return [pscustomobject]@{ wiederholung = 'taeglich'; abstand = 0; datum = ConvertTo-Tag (ConvertFrom-DatumText $wd.Start.Text); bis = $letzter; termin = $true }
    }
    if (-not [int]::TryParse($wd.Zahl.Text.Trim(), [ref]$n) -or $n -lt 1) { throw (L 'Bitte eine Zahl ab 1 eintragen.') }
    $start = ConvertFrom-DatumText $wd.Start.Text
    if ($wd.Nach.IsChecked) { return [pscustomobject]@{ wiederholung = 'nachErledigung'; abstand = $(if ($wd.Wochen.IsChecked) { 7 * $n } else { $n }); datum = ConvertTo-Tag $start; bis = '' } }
    $art = if ($wd.Tage.IsChecked) { 'taeglich' } elseif ($wd.Wochen.IsChecked) { 'woechentlich' } elseif ($wd.Monate.IsChecked) { 'monatlich' } else { 'jaehrlich' }
    [pscustomobject]@{ wiederholung = $art; abstand = $n; datum = ConvertTo-Tag $start; bis = $letzter }
}

function Update-WiederVorschau {
    $raum = [bool]$wd.Raum.IsChecked
    $wd.Rhythmus.Visibility = if ($raum) { 'Collapsed' } else { 'Visible' }; $wd.EndeFeld.Visibility = if ($wd.Nach.IsChecked) { 'Collapsed' } else { 'Visible' }
    $wd.StartText.Text = if ($raum) { (L 'Erster Tag') } else { (L 'Nächstes Mal am') }; $wd.EndeText.Text = if ($raum) { (L 'Letzter Tag') } else { (L 'Letzter Tag, freiwillig') }
    # Nach dem Abhaken wird in Tagen gezählt, Monate und Jahre gibt es nur nach Kalender.
    foreach ($e in 'Monate', 'Jahre') { $wd[$e].IsEnabled = -not $wd.Nach.IsChecked }
    if ($wd.Nach.IsChecked -and ($wd.Monate.IsChecked -or $wd.Jahre.IsChecked)) { $wd.Wochen.IsChecked = $true }
    try {
        $w = Get-WiederWahl
        $tag = ConvertFrom-Tag $w.datum
        $wd.Vorschau.Text = if ($w.wiederholung -eq 'nachErledigung') { (L "Ab {0}, dann {1}." $($tag.ToString((L 'ddd, d. MMM yyyy'), $script:Kultur)) $(Get-WiederholText $w)) }
        elseif ($raum) { ($w.datum, $w.bis | ForEach-Object { (ConvertFrom-Tag $_).ToString((L 'ddd, d. MMM yyyy'), $script:Kultur) }) -join ' – ' }
        else {
            $termine = foreach ($i in 1..3) { $tag = Get-NaechsterTermin $w $tag; if (-not $tag) { break }; $tag.ToString((L 'ddd, d. MMM yyyy'), $script:Kultur); $tag = $tag.AddDays(1) }
            (L "Termine: {0}" $($termine -join '  ·  '))
        }
        Set-Farbe $wd.Vorschau 'Schrift'; $wd.Speichern.IsEnabled = $true
    } catch { $wd.Vorschau.Text = $_.Exception.Message; Set-Farbe $wd.Vorschau 'Fehler'; $wd.Speichern.IsEnabled = $false }
}

function Show-Wiederholung([string]$id, [bool]$alsZeitraum) {
    $q = Get-Quests | Where-Object { $_.id -eq $id }
    if (-not $q) { return }
    # Knöpfe und Felder sehen aus wie im Questbuch
    $stile = [regex]::Match($script:BuchXaml, '(?s)<Window\.Resources>.*?(?=</Window\.Resources>)').Value + $script:WahlStil
    $dialog = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml](Convert-Xaml $script:WiederXaml).Replace('RESSOURCEN', $stile))))
    $dialog.Resources.MergedDictionaries.Add($script:farben)
    $script:wd = @{ fenster = $dialog; id = $id }
    foreach ($m in [regex]::Matches($script:WiederXaml, 'x:Name="(\w+)"')) { $n = $m.Groups[1].Value; $script:wd[$n] = $dialog.FindName($n) }

    $abstand = [Math]::Max(1, [int]$q.abstand); $einheit = 'Wochen'
    switch ($q.wiederholung) {
        'taeglich' { $einheit = 'Tage' } 'woechentlich' { } 'monatlich' { $einheit = 'Monate' } 'jaehrlich' { $einheit = 'Jahre' }
        'nachErledigung' { if ($abstand % 7) { $einheit = 'Tage' } else { $abstand /= 7 } }
        default { $abstand = 2 }
    }
    $start = if (Test-FesteSerie $q) { Get-NaechsterTermin $q $script:heute } elseif ($q.datum) { ConvertFrom-Tag $q.datum }
    if (-not $start -or $start -lt $script:heute) { $start = $script:heute }
    $alsZeitraum = $alsZeitraum -or (Test-Zeitraum $q); if (Test-Zeitraum $q) { $start = ConvertFrom-Tag $q.datum }
    if ($q.bis) { $wd.Ende.Text = (ConvertFrom-Tag $q.bis).ToString((L 'd.M.yyyy'), $script:Kultur) }
    $wd.Titel.Text = $q.titel; $wd.Zahl.Text = "$abstand"; $wd.Start.Text = $start.ToString((L 'd.M.yyyy'), $script:Kultur)
    $wd[$einheit].IsChecked = $true
    $wd[$(if ($alsZeitraum) { 'Raum' } elseif ($q.wiederholung -eq 'nachErledigung') { 'Nach' } else { 'Fest' })].IsChecked = $true
    Update-WiederVorschau

    foreach ($f in 'Zahl', 'Start', 'Ende') { $wd[$f].Add_TextChanged({ Update-WiederVorschau }) }
    foreach ($f in 'Tage', 'Wochen', 'Monate', 'Jahre', 'Fest', 'Nach', 'Raum') { $wd[$f].Add_Checked({ Update-WiederVorschau }) }
    $wd.Speichern.Add_Click({
        $wdWahl = Get-WiederWahl; $wdId = $wd.id
        $wd.fenster.Close()
        Invoke-Aktion { Edit-Quests { param($l) $x = $l | Where-Object { $_.id -eq $wdId }; Set-Wiederholung $x $wdWahl.wiederholung $wdWahl.abstand $wdWahl.datum; $x.bis = $wdWahl.bis; if ($wdWahl.termin) { Set-Termin $x $true } } }
    })
    $dialog.Add_MouseLeftButtonDown({ $wd.fenster.DragMove() })
    $dialog.Owner = if ($script:buch -and $script:buch.IsActive) { $script:buch } else { $fenster }
    $dialog.Add_ContentRendered({ $fokus = if ($wd.Raum.IsChecked) { $wd.Ende } else { $wd.Zahl }; [void]$fokus.Focus(); $fokus.SelectAll() })
    [void]$dialog.ShowDialog()
}
