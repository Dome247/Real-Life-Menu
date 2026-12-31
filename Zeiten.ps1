# Zeitmessung im Fenster: laufende Messung in der Leiste, Zeitübersicht in der Chronik, Dauer verbessern. Gerechnet wird in questlib.ps1.

$script:zeitRaum = '30'      # Zeitraum der Übersicht: heute, 7, 30 oder alles
$script:laufZeit = $null     # die in der Leiste gezeigte Messung

function Switch-Zeit([string]$id, [string]$was) {
    Save-Eintrag
    Invoke-Aktion { Edit-Quests { param($ql, $gl, $kl, $el, $zl) $q = $ql | Where-Object { $_.id -eq $id }; if (-not $q) { throw (L 'Diese Quest gibt es nicht mehr.') }; Set-Zeit $zl $q $was } }
}
function Stop-Zeit([string]$id) {
    Save-Eintrag; $vor = Get-OffeneZeit @(Get-Zeiten) $id; $script:zeitGut = $false
    Invoke-Aktion { Edit-Quests { param($ql, $gl, $kl, $el, $zl) Complete-Zeit $ql $zl $id $script:heute }; $script:zeitGut = $true }
    if (-not $script:zeitGut) { return }
    $z = Get-Zeiten | Where-Object { $_.id -eq $vor.id }; if ($z) { Show-Meldung (L '»{0}« erledigt in {1}' $z.titel (Get-Zeittext (Get-Zeitsumme $z 0))) 'Fertig' }
}
# Abbrechen verwirft die Messung, die Quest bleibt offen. Rückgängig holt sie zurück.
function Remove-Zeit([string]$id) {
    $vor = Get-DatenText; Switch-Zeit $id 'abbruch'; $nach = Get-DatenText; if ($vor -ceq $nach) { return }
    $script:rueck = @{ vorher = $vor; nachher = $nach }; Show-Meldung (L 'Zeitmessung abgebrochen.') 'Leise'; $ui.Rueck.Visibility = 'Visible'
}

# Die laufende Messung, sonst die zuletzt angehaltene
function Update-Lauf($quests) {
    $offen = @($script:zeiten | Where-Object { $_.stand -ne 'fertig' } | Sort-Object { $_.stand -ne 'laeuft' }, { -[int64]$_.geaendert })
    $script:laufZeit = $offen | Select-Object -First 1; $z = $script:laufZeit
    $ui.Lauf.Visibility = if ($z) { 'Visible' } else { 'Collapsed' }; if (-not $z) { $laufuhr.Stop(); return }
    $laeuft = $z.stand -eq 'laeuft'; $q = $quests | Where-Object { $_.id -eq $z.quest } | Select-Object -First 1
    $ui.LaufTitel.Text = if ($q) { [string]$q.titel } else { [string]$z.titel }; $ui.LaufPause.Content = if ($laeuft) { (L 'Pausieren') } else { (L 'Weitermachen') }
    $ui.LaufStand.Text = if ($laeuft) { (L 'Läuft seit {0}' ([DateTimeOffset]::FromUnixTimeSeconds([int64]$z.seit).LocalDateTime.ToString('HH:mm', $script:Inv))) } else { (L 'Pausiert') }
    Set-Farbe $ui.LaufZeit $(if ($laeuft) { 'Akzent' } else { 'Leise' }); Update-Laufzeit
    if ($laeuft) { $laufuhr.Start() } else { $laufuhr.Stop() }
}
function Update-Laufzeit { if ($script:laufZeit) { $ui.LaufZeit.Text = Get-Uhrtext (Get-Zeitsumme $script:laufZeit (Get-Jetzt)) } }
$laufuhr = New-Object Windows.Threading.DispatcherTimer; $laufuhr.Interval = [timespan]::FromSeconds(1); $laufuhr.Add_Tick({ Update-Laufzeit })
function Register-Laufklicks {
    $ui.LaufPause.Add_Click({ Switch-Zeit $script:laufZeit.quest $(if ($script:laufZeit.stand -eq 'laeuft') { 'pause' } else { 'start' }) })
    $ui.LaufFertig.Add_Click({ Stop-Zeit $script:laufZeit.quest })
    $ui.LaufWeg.Add_Click({ Remove-Zeit $script:laufZeit.quest })
    $ui.LaufTitel.Add_MouseLeftButtonUp({ Show-Quest $script:laufZeit.quest })
}
# Kleiner Startknopf an offenen Aufgaben in der Leiste
function New-Startknopf($q) {
    $k = New-Object Windows.Controls.Button; $k.Style = $fenster.FindResource('Knopf'); $k.Content = [string][char]0xE768; $k.FontSize = 12; $k.VerticalAlignment = 'Top'; $k.Margin = '0,2,0,0'; $k.Tag = [string]$q.id
    [Windows.Automation.AutomationProperties]::SetName($k, (L 'Zeit messen: {0}' $q.titel)); $k.Add_Click({ Switch-Zeit $this.Tag 'start' }); $k
}

# --- Übersicht in der Chronik ---
function Get-Zeitgrenzen { $bis = ConvertTo-Tag $script:heute; $von = switch ($script:zeitRaum) { 'heute' { $bis } '7' { ConvertTo-Tag $script:heute.AddDays(-6) } '30' { ConvertTo-Tag $script:heute.AddDays(-29) } default { '0000-01-01' } }; @($von, $bis) }
function Update-Zeituebersicht([bool]$leer) {
    $feld = $bu.ZInhalt.Children; $feld.Clear()
    $u = New-Text (L 'Womit du deine Zeit verbringst') 'Akzent' 22; $u.FontWeight = 'SemiBold'; $u.SetResourceReference([Windows.Documents.TextElement]::FontFamilyProperty, 'Zier'); [void]$feld.Add($u)
    $wahl = New-Object Windows.Controls.WrapPanel; $wahl.Margin = '0,12,0,14'
    foreach ($r in @('heute', (L 'Heute')), @('7', (L '7 Tage')), @('30', (L '30 Tage')), @('alles', (L 'Alles'))) {
        $k = New-FlachKnopf $r[1] $r[0] { $script:zeitRaum = $this.Tag; $script:buchStand = ''; Update-Buch }; Set-Rahmen $k ($r[0] -eq $script:zeitRaum); $k.Margin = '0,0,8,0'; [void]$wahl.Children.Add($k)
    }
    [void]$feld.Add($wahl)
    $grenzen = Get-Zeitgrenzen; $st = Get-Zeitstatistik $script:zeiten @(Get-Quests) $grenzen[0] $grenzen[1]
    if (-not $st.liste.Count) {
        $t = New-Text $(if (@($script:zeiten).Count) { (L 'In diesem Zeitraum hast du nichts gemessen.') } else { (L 'Starte in der Leiste eine Aufgabe mit dem Dreieck. Hier siehst du dann, wie lange du für was brauchst.') }) 'Leise'; $t.MaxWidth = 460; $t.HorizontalAlignment = 'Left'; [void]$feld.Add($t)
        if ($leer) { $t = New-Text (L 'Noch leer. Sobald du eine Quest abhakst, steht sie hier.') 'Leise'; $t.Margin = '0,10,0,0'; [void]$feld.Add($t) }
        return
    }
    $t = New-Text (L 'Gemessen: {0}' (Get-Zeittext $st.summe)) 'Schrift' 16; $t.FontWeight = 'SemiBold'; [void]$feld.Add($t)
    if ($script:zeitRaum -in '7', '30') { [void]$feld.Add((New-Tagessaeulen $st.tage ([int]$script:zeitRaum))) }
    $max = [double]$st.liste[0].sek
    foreach ($e in $st.liste) {
        $k = New-FlachKnopf '' $e.titel { Show-Zeiten $this.Tag }; $k.Background = [Windows.Media.Brushes]::Transparent; $k.BorderThickness = '0'; $k.HorizontalContentAlignment = 'Stretch'; $k.Padding = '6,7'; $k.Margin = '-6,6,0,0'
        [Windows.Automation.AutomationProperties]::SetName($k, (L 'Zeiten zu {0}' $e.titel))
        $s = New-Object Windows.Controls.StackPanel; $kopf = New-Object Windows.Controls.DockPanel
        $r = New-Text "$(Get-Zeittext $e.sek) · $([int](100 * $e.anteil)) %" 'Akzent'; $r.Margin = '12,0,0,0'; [Windows.Controls.DockPanel]::SetDock($r, 'Right'); [void]$kopf.Children.Add($r)
        $n = New-Text $e.titel 'Schrift'; $n.TextWrapping = 'NoWrap'; $n.TextTrimming = 'CharacterEllipsis'; [void]$kopf.Children.Add($n); [void]$s.Children.Add($kopf)
        $b = New-Object Windows.Controls.Grid; $b.Height = 6; $b.Margin = '0,5,0,4'
        foreach ($w in $e.sek, ($max - $e.sek)) { $c = New-Object Windows.Controls.ColumnDefinition; $c.Width = New-Object Windows.GridLength ([Math]::Max(0.0, [double]$w)), 'Star'; $b.ColumnDefinitions.Add($c) }
        $grund = New-Object Windows.Controls.Border; $grund.CornerRadius = 3; $grund.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'Feld'); [Windows.Controls.Grid]::SetColumnSpan($grund, 2); [void]$b.Children.Add($grund)
        $voll = New-Object Windows.Controls.Border; $voll.CornerRadius = 3; $voll.MinWidth = 3; $voll.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'Akzent'); [void]$b.Children.Add($voll); [void]$s.Children.Add($b)
        [void]$s.Children.Add((New-Text $(if ($e.male) { (L '{0}-mal beendet, im Schnitt {1}' $e.male (Get-Zeittext $e.schnitt)) } else { (L 'Noch nicht beendet') }) 'Leise' 12.5))
        $k.Content = $s; [void]$feld.Add($k)
    }
    $t = New-Text (L 'Klick auf eine Zeile, um gemessene Zeiten zu verbessern oder zu löschen.') 'Leise' 12.5; $t.Margin = '0,14,0,4'; [void]$feld.Add($t)
}
# Eine Säule je Tag
function New-Tagessaeulen($tage, [int]$anzahl) {
    $g = New-Object Windows.Controls.Primitives.UniformGrid; $g.Rows = 1; $g.Margin = '0,10,0,10'; $g.MaxWidth = 640; $g.HorizontalAlignment = 'Stretch'
    $max = [double]($tage.Values | Measure-Object -Maximum).Maximum
    for ($i = $anzahl - 1; $i -ge 0; $i--) {
        $d = $script:heute.AddDays(-$i); $sek = [int64]$tage[(ConvertTo-Tag $d)]; $s = New-Object Windows.Controls.DockPanel; $s.Height = 116; $s.LastChildFill = $false; $s.Margin = if ($anzahl -gt 7) { '1,0' } else { '5,0' }
        $n = New-Text $(if ($anzahl -le 7) { $d.ToString('ddd', $script:Kultur) } elseif ($i % 7 -eq 0) { "$($d.Day)." }) $(if ($i) { 'Leise' } else { 'Schrift' }) 12; $n.TextWrapping = 'NoWrap'; $n.HorizontalAlignment = 'Center'; $n.Height = 18; [Windows.Controls.DockPanel]::SetDock($n, 'Bottom'); [void]$s.Children.Add($n)
        $b = New-Object Windows.Controls.Border; $b.CornerRadius = '2,2,0,0'; $b.Height = if ($sek) { [Math]::Max(3.0, 74 * $sek / $max) } else { 1.0 }; $b.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, $(if ($sek) { 'Akzent' } else { 'Rand' })); [Windows.Controls.DockPanel]::SetDock($b, 'Bottom'); [void]$s.Children.Add($b)
        if ($sek -and $anzahl -le 7) { $m = [int64][Math]::Floor($sek / 60 + 0.5); $w = New-Text ('{0}:{1:00}' -f [Math]::Floor($m / 60), ($m % 60)) 'Leise' 12; $w.HorizontalAlignment = 'Center'; [Windows.Controls.DockPanel]::SetDock($w, 'Bottom'); [void]$s.Children.Add($w) }
        [void]$g.Children.Add($s)
    }
    $g
}

# --- Einzelne Durchgänge verbessern, zum Beispiel wenn das Beenden vergessen wurde ---
$script:ZeitenXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Gemessene Zeiten" Width="460" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True" ShowInTaskbar="False"
        Background="Transparent" ResizeMode="NoResize" WindowStartupLocation="CenterOwner" FontFamily="Segoe UI" FontSize="14"
        Foreground="{DynamicResource Schrift}" UseLayoutRounding="True">
  RESSOURCEN
  <Border Background="{DynamicResource HinterFest}" BorderBrush="{DynamicResource Akzent}" BorderThickness="1" CornerRadius="8">
    <StackPanel Margin="22,18,22,20">
      <TextBlock x:Name="Titel" FontFamily="{DynamicResource Zier}" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}" TextWrapping="Wrap"/>
      <TextBlock Text="Beenden vergessen? Trag hier die richtigen Minuten ein." FontSize="12.5" Foreground="{DynamicResource Leise}" TextWrapping="Wrap" Margin="0,6,0,8"/>
      <ScrollViewer VerticalScrollBarVisibility="Auto" MaxHeight="380"><StackPanel x:Name="Zeilen" Margin="0,0,8,0"/></ScrollViewer>
      <TextBlock x:Name="Fehler" Foreground="{DynamicResource Fehler}" FontSize="12.5" TextWrapping="Wrap" Margin="0,8,0,0"/>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,12,0,0">
        <Button x:Name="Abbrechen" Style="{StaticResource Flach}" Content="Abbrechen" IsCancel="True"/>
        <Button x:Name="Speichern" Style="{StaticResource Flach}" Content="Speichern" IsDefault="True" Margin="0"/>
      </StackPanel>
    </StackPanel>
  </Border>
</Window>
'@
function Show-Zeiten([string]$titel) {
    $namen = @{}; foreach ($q in @(Get-Quests)) { $namen[[string]$q.id] = [string]$q.titel }
    $liste = @(Get-Zeiten | Where-Object { $_.stand -eq 'fertig' -and "$(if ($namen[[string]$_.quest]) { $namen[[string]$_.quest] } else { $_.titel })".Trim() -eq $titel } | Sort-Object { -[int64]$_.geaendert })
    if (-not $liste.Count) { Show-Meldung (L 'Diese Messung läuft noch. Verbessern kannst du sie nach dem Beenden.') 'Leise'; return }
    $stile = [regex]::Match($script:BuchXaml, '(?s)<Window\.Resources>.*?</Window\.Resources>').Value
    $dialog = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml](Convert-Xaml $script:ZeitenXaml).Replace('RESSOURCEN', $stile))))
    $dialog.Resources.MergedDictionaries.Add($script:farben); $script:zd = @{ fenster = $dialog; felder = @{}; weg = @{} }
    foreach ($n in 'Titel', 'Zeilen', 'Fehler', 'Speichern') { $zd[$n] = $dialog.FindName($n) }
    $zd.Titel.Text = $titel
    foreach ($z in $liste | Sort-Object { -[string]::Join('', (@($_.teile)[-1].tag -split '-')) } | Select-Object -First 100) {
        $d = New-Object Windows.Controls.DockPanel; $d.Margin = '0,4,0,0'; $min = [string][Math]::Max(1, [Math]::Floor((Get-Zeitsumme $z 0) / 60 + 0.5)); $tagT = (ConvertFrom-Tag @($z.teile)[-1].tag).ToString((L 'ddd, d. MMM yyyy'), $script:Kultur)
        $x = New-FlachKnopf (L 'Löschen') ([string]$z.id) { $script:zd.weg[$this.Tag] = $true; $this.Parent.Visibility = 'Collapsed' }; $x.Margin = '10,0,0,0'; [Windows.Controls.DockPanel]::SetDock($x, 'Right'); [void]$d.Children.Add($x)
        $t = New-Text (L 'Min.') 'Leise'; $t.VerticalAlignment = 'Center'; $t.Margin = '6,0,0,0'; [Windows.Controls.DockPanel]::SetDock($t, 'Right'); [void]$d.Children.Add($t)
        $b = New-Object Windows.Controls.TextBox; $b.Width = 64; $b.MaxLength = 5; $b.Text = $min; $b.TextAlignment = 'Right'; [Windows.Automation.AutomationProperties]::SetName($b, (L 'Minuten am {0}' $tagT)); [Windows.Controls.DockPanel]::SetDock($b, 'Right'); [void]$d.Children.Add($b)
        $n = New-Text $tagT 'Schrift'; $n.VerticalAlignment = 'Center'; [void]$d.Children.Add($n); [void]$zd.Zeilen.Children.Add($d); $zd.felder[[string]$z.id] = @{ feld = $b; vorher = $min }
    }
    $zd.Speichern.Add_Click({
        $neuZ = @{}; foreach ($id in $zd.felder.Keys) {
            if ($zd.weg[$id]) { continue }; $f = $zd.felder[$id]; $m = 0; if ($f.feld.Text.Trim() -eq $f.vorher) { continue }
            if (-not [int]::TryParse($f.feld.Text.Trim(), [ref]$m) -or $m -lt 1) { $zd.Fehler.Text = (L 'Bitte eine Zahl ab 1 eintragen.'); [void]$f.feld.Focus(); return }; $neuZ[$id] = $m }
        $wegZ = $zd.weg; $zd.fenster.Close(); if (-not $neuZ.Count -and -not $wegZ.Count) { return }
        Invoke-Aktion { Edit-Quests { param($ql, $gl, $kl, $el, $zl) foreach ($z in $zl.ToArray()) { if ($wegZ[$z.id]) { [void]$zl.Remove($z) } elseif ($neuZ[$z.id]) { Set-Zeitdauer $z (60 * $neuZ[$z.id]) } } } }
    })
    $dialog.Add_MouseLeftButtonDown({ $zd.fenster.DragMove() }); $dialog.Owner = if ($script:buch) { $script:buch } else { $fenster }
    [void]$dialog.ShowDialog()
}
