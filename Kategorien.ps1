# Fenster »Kategorien«: verschachtelt die Glossar-Kategorien, gibt ihnen Bilder und legt fest, unter welcher Frage sie in Quests erscheinen. Wird von Questleiste.ps1 geladen.

$script:KategorieXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Kategorien" Width="780" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True" ShowInTaskbar="False"
        Background="Transparent" ResizeMode="NoResize" WindowStartupLocation="CenterScreen" FontFamily="Segoe UI" FontSize="14"
        Foreground="{DynamicResource Schrift}" UseLayoutRounding="True">
  RESSOURCEN
  </Window.Resources>
  <Border Background="{DynamicResource HinterFest}" BorderBrush="{DynamicResource Akzent}" BorderThickness="1" CornerRadius="8">
    <StackPanel Margin="22,18,22,20">
      <TextBlock Text="Kategorien" FontFamily="{DynamicResource Zier}" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}"/>
      <TextBlock Text="Unter »Gehört zu« legst du eine Kategorie in eine andere, zum Beispiel Restaurants in Orte. Ihr Bild bekommen alle Einträge, die kein eigenes haben. Das Feld heißt so, wie Quests danach fragen, zum Beispiel »Womit«. Bleibt es leer, gibt es keins." FontSize="12.5" Foreground="{DynamicResource Leise}" TextWrapping="Wrap" Margin="0,6,0,14"/>
      <StackPanel Orientation="Horizontal" Margin="0,0,0,4">
        <TextBlock Text="Bild" Width="50" FontSize="12.5" Foreground="{DynamicResource Leise}"/>
        <TextBlock Text="Kategorie im Glossar" Width="236" FontSize="12.5" Foreground="{DynamicResource Leise}"/>
        <TextBlock Text="Gehört zu" Width="176" FontSize="12.5" Foreground="{DynamicResource Leise}"/>
        <TextBlock Text="Feld in Quests" FontSize="12.5" Foreground="{DynamicResource Leise}"/>
      </StackPanel>
      <ScrollViewer VerticalScrollBarVisibility="Auto" MaxHeight="420"><StackPanel x:Name="Zeilen"/></ScrollViewer>
      <Button x:Name="Dazu" Style="{StaticResource Flach}" Content="Neue Kategorie" HorizontalAlignment="Left" Margin="0,6,0,0"/>
      <TextBlock x:Name="Fehler" Foreground="{DynamicResource Fehler}" FontSize="12.5" TextWrapping="Wrap" Margin="0,10,0,0" MinHeight="18"/>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,8,0,0">
        <Button x:Name="Abbrechen" Style="{StaticResource Flach}" Content="Abbrechen" IsCancel="True"/>
        <Button x:Name="Speichern" Style="{StaticResource Flach}" Content="Speichern" IsDefault="True" Margin="0"/>
      </StackPanel>
    </StackPanel>
  </Border>
</Window>
'@

# $alt ist der bisherige Name, leer bei einer neuen Kategorie. $ober ist die Zeile der Kategorie darüber.
function Add-KategorieZeile([string]$alt, [string]$frage, [int]$anzahl, $ober, [int]$tiefe) {
    $nr = $kd.zeilen.Count + 1; $fest = $alt -in $script:Standardfragen.Keys
    $z = [pscustomobject]@{ alt = $alt; frageAlt = $frage; name = New-Object Windows.Controls.TextBox; frage = New-Object Windows.Controls.TextBox; feld = New-Object Windows.Controls.StackPanel; vorher = ''; weg = $false
        ober = $ober; schluessel = $(if ($alt) { "kat:$alt" } else { "kat:*$nr" }); bild = $null; wahl = $null; geerbt = $null }
    $z.bild = New-FlachKnopf '' $z.schluessel { Show-Bildfenster $this.Tag }; $z.bild.Padding = '0'; $z.bild.Margin = "$(18 * [Math]::Min(4, $tiefe)),0,12,0"; $z.bild.BorderThickness = 1
    $z.name.Text = Get-Anzeige $alt; $z.name.Width = 220 - 18 * [Math]::Min(4, $tiefe); $z.name.Margin = '0,0,16,0'; $z.name.MaxLength = 40; $z.name.Name = "Name$nr"; $z.name.VerticalAlignment = 'Center'
    $z.frage.Text = Get-Anzeige $frage; $z.frage.Width = 140; $z.frage.MaxLength = 30; $z.frage.Name = "Frage$nr"; $z.frage.VerticalAlignment = 'Center'
    [Windows.Automation.AutomationProperties]::SetName($z.name, $(if ($alt) { (L "Kategorie {0}" (Get-Anzeige $alt)) } else { (L 'Neue Kategorie') }))
    [Windows.Automation.AutomationProperties]::SetName($z.frage, $(if ($alt) { (L "Feld für {0}" (Get-Anzeige $alt)) } else { (L 'Feld für neue Kategorie') }))
    if ($fest) { $z.name.IsReadOnly = $true; $z.name.Opacity = 0.7 }
    $z.wahl = New-FlachKnopf '' $z { Show-OberWahl $this }; $z.wahl.Width = 160; $z.wahl.Margin = '0,0,16,0'; $z.wahl.Padding = '10,6'; $z.wahl.HorizontalContentAlignment = 'Left'; $z.wahl.VerticalAlignment = 'Center'
    if ($fest) { $z.wahl.Visibility = 'Hidden' }
    $z.geerbt = New-Text '' 'Leise' 12.5; $z.geerbt.Width = 140; $z.geerbt.VerticalAlignment = 'Center'
    $z.feld.Orientation = 'Horizontal'; $z.feld.Margin = '0,0,0,6'
    foreach ($teil in $z.bild, $z.name, $z.wahl, $z.frage, $z.geerbt) { [void]$z.feld.Children.Add($teil) }
    if ($anzahl) { $t = New-Text $(if ($anzahl -eq 1) { (L '1 Eintrag') } else { (L "{0} Einträge" $anzahl) }) 'Leise' 12.5; $t.VerticalAlignment = 'Center'; $t.Margin = '12,0,0,0'; [void]$z.feld.Children.Add($t) }
    elseif (-not $fest) {
        $k = New-FlachKnopf (L 'Löschen') $z { $this.Tag.weg = $true; $this.Tag.feld.Visibility = 'Collapsed'; Update-Kategorienzeilen }; $k.Margin = '10,0,0,0'; $k.VerticalAlignment = 'Center'; [void]$z.feld.Children.Add($k)
        [Windows.Automation.AutomationProperties]::SetName($k, (L "{0} löschen" (Get-Anzeige $alt)).Trim())
    }
    $z.name.Tag = $z
    if (-not $alt) {
        # Neue Kategorie: Das Feld heißt erst mal genauso, bis man es selbst ändert.
        $z.name.Add_TextChanged({ $x = $this.Tag; if ($x.frage.Text -ceq $x.vorher) { $x.frage.Text = $this.Text }; $x.vorher = $this.Text })
    }
    $z.name.Add_LostFocus({ Update-Kategorienzeilen })
    $kd.zeilen.Add($z); [void]$kd.Zeilen_.Children.Add($z.feld)
    $z
}
# Die nächste Kategorie darüber, die es noch gibt
function Get-OberZeile($z) { $o = $z.ober; while ($o -and $o.weg) { $o = $o.ober }; $o }
function Test-ZeileDarunter($z, $ueber) { $o = $z; $n = 0; while ($o -and $n++ -lt 50) { if ([object]::ReferenceEquals($o, $ueber)) { return $true }; $o = Get-OberZeile $o }; $false }
function Update-Kategorienzeilen {
    foreach ($z in $kd.zeilen) {
        $o = Get-OberZeile $z; $z.wahl.Content = $(if ($o) { $o.name.Text.Trim() } else { (L 'eigenständig') }) + '  ▾'
        [Windows.Automation.AutomationProperties]::SetName($z.wahl, (L '{0} gehört zu: {1}' $z.name.Text.Trim() $(if ($o) { $o.name.Text.Trim() } else { (L 'eigenständig') })))
        [Windows.Automation.AutomationProperties]::SetName($z.bild, (L 'Bild für »{0}«' $z.name.Text.Trim()))
        $z.frage.Visibility = if ($o) { 'Collapsed' } else { 'Visible' }; $z.geerbt.Visibility = if ($o) { 'Visible' } else { 'Collapsed' }
        if ($o) { $w = $o; while ($x = Get-OberZeile $w) { $w = $x }; $z.geerbt.Text = if ($w.frage.Text.Trim()) { (L 'wie {0}: {1}' $w.name.Text.Trim() $w.frage.Text.Trim()) } else { (L 'kein Feld') } }
    }
    Update-Kategorienbilder
}
function Get-KategorieZeilenbild($b) {
    $z = $script:kd.zeilen | Where-Object { $_.schluessel -eq $b.e.id } | Select-Object -First 1; if (-not $z) { return Get-KategorieBild $b.name @(Get-Kategorien) }
    $o = $z; while ($o) {
        $eigen = (Get-QuestBilder)[$o.schluessel]; if ($eigen -and (Get-SymbolDatei $eigen)) { return $eigen }
        if ($o.alt -notin $script:Standardfragen.Keys) { $s = Find-Symbol $o.name.Text; if ($s) { return $s } }
        $wurzel = $o; $o = Get-OberZeile $o
    }
    if ($wurzel.alt -in 'Personen', 'Besondere Personen') { 'freunde' } else { 'reise' }
}
function Update-Kategorienbilder { foreach ($z in $kd.zeilen) { $z.bild.Content = New-Bildfeld (Get-Symbolbild (Get-KategorieZeilenbild @{ e = @{ id = $z.schluessel }; name = $z.alt })) 36 } }
function Show-OberWahl($knopf) {
    $z = $knopf.Tag; $m = New-Object Windows.Controls.ContextMenu
    New-Menuepunkt $m (L 'eigenständig') @($z, $null) { $x = $this.Tag; $x[0].ober = $null; if (-not $x[0].frage.Text.Trim()) { $x[0].frage.Text = $x[0].name.Text.Trim() }; Update-Kategorienzeilen }
    foreach ($o in $kd.zeilen) {
        if ($o.weg -or -not $o.name.Text.Trim() -or (Test-ZeileDarunter $o $z)) { continue }
        $tief = 0; $p = $o; while ($p = Get-OberZeile $p) { $tief++ }
        New-Menuepunkt $m (('      ' * $tief) + $o.name.Text.Trim()) @($z, $o) { $x = $this.Tag; $x[0].ober = $x[1]; Update-Kategorienzeilen }
    }
    $m.PlacementTarget = $knopf; $m.Placement = 'Bottom'; $m.IsOpen = $true
}

function Save-Kategorien {
    $zeilen = $kd.zeilen; $neueNamen = @{}
    Edit-Quests {
        param($ql, $gl, $kl)
        $namen = @{}
        foreach ($z in $zeilen) {
            $neu = Get-Kennung $z.name.Text.Trim(); $frage = Get-Kennung $z.frage.Text.Trim()
            if ($z.weg) { if ($z.alt) { Remove-Kategorie $kl $z.alt }; continue }
            if (-not $neu) { if ($z.alt -or $frage) { throw (L 'Einer Kategorie fehlt noch der Name.') }; continue }
            if ($namen[$neu]) { throw (L "»{0}« gibt es doppelt." $neu) }; $namen[$neu] = $true; $neueNamen[$z.schluessel] = $neu
            if (-not $z.alt) {
                if ($neu -in @(Get-KategorieNamen $gl $kl)) { throw (L "»{0}« gibt es schon." $neu) }
                $kl.Add([pscustomobject]@{ name = $neu; frage = '' })
            } elseif ($neu -cne $z.alt) { Rename-Kategorie $ql $gl $kl $z.alt $neu }
        }
        # Erst alles lösen, dann neu einhängen: So lassen sich zwei Kategorien auch tauschen.
        $soll = @(foreach ($z in $zeilen) { if ($neueNamen[$z.schluessel]) { $o = Get-OberZeile $z; $n = $neueNamen[$z.schluessel]; $ober = if ($o) { [string]$neueNamen[$o.schluessel] } else { '' }; $war = Get-Ober $n $kl; if ($war -ne $ober) { [pscustomobject]@{ n = $n; ober = $ober; war = $war } } } })
        foreach ($s in $soll) { if ($s.war) { Set-Ober $ql $gl $kl $s.n '' } }
        foreach ($s in $soll) { if ($s.ober) { Set-Ober $ql $gl $kl $s.n $s.ober } }
        foreach ($z in $zeilen) {
            $n = $neueNamen[$z.schluessel]; if (-not $n -or (Get-OberZeile $z)) { continue }
            $frage = Get-Kennung $z.frage.Text.Trim(); if (-not $z.alt -or $frage -cne $z.frageAlt) { Set-Frage $ql $gl $kl $n $frage }
        }
    }
    # Bilder und Kartenauswahl hängen am Namen und ziehen mit um.
    $bilder = Get-QuestBilder; $um = @{}; foreach ($z in $zeilen) { if ($bilder[$z.schluessel]) { $um[$z.schluessel] = $bilder[$z.schluessel] } }
    foreach ($s in $um.Keys) { if ("kat:$($neueNamen[$s])" -cne $s) { Set-QuestBild $s '' } }
    foreach ($s in $um.Keys) { if ($neueNamen[$s] -and "kat:$($neueNamen[$s])" -cne $s) { Set-QuestBild "kat:$($neueNamen[$s])" $um[$s] } }
    foreach ($l in 'karteAus', 'karteAuf') { $script:einst[$l] = [string[]]@($script:einst[$l] | Where-Object { $_ } | ForEach-Object { if ($neueNamen["kat:$_"]) { $neueNamen["kat:$_"] } else { $_ } }) }
    Save-Einstellungen
}

function Show-Kategorien([switch]$neu) {
    Save-Eintrag
    $stile = [regex]::Match($script:BuchXaml, '(?s)<Window\.Resources>.*?(?=</Window\.Resources>)').Value
    $dialog = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml](Convert-Xaml $script:KategorieXaml).Replace('RESSOURCEN', $stile))))
    $dialog.Resources.MergedDictionaries.Add($script:farben)
    $script:kd = @{ fenster = $dialog; zeilen = New-Object 'System.Collections.Generic.List[object]'; Zeilen_ = $dialog.FindName('Zeilen'); Fehler = $dialog.FindName('Fehler') }
    $gl = @(Get-Glossar); $kl = @(Get-Kategorien); $da = @{}
    foreach ($b in (Get-Kategoriebaum $gl $kl)) { $da[$b.name] = Add-KategorieZeile $b.name (Get-Frage $b.name $kl) @($gl | Where-Object { $_.kategorie -eq $b.name }).Count $(if ($b.ober) { $da[$b.ober] }) $b.tiefe }
    if ($neu) { $kd.erste = Add-KategorieZeile '' '' 0 }
    Update-Kategorienzeilen
    $dialog.FindName('Dazu').Add_Click({ $z = Add-KategorieZeile '' '' 0; Update-Kategorienzeilen; $z.feld.BringIntoView(); [void]$z.name.Focus() })
    $dialog.FindName('Speichern').Add_Click({
        try { Save-Kategorien } catch { $kd.Fehler.Text = $_.Exception.Message; return }
        $kd.fenster.Close()
        $script:buchStand = ''; Update-Leiste
    })
    $dialog.Add_MouseLeftButtonDown({ $kd.fenster.DragMove() })
    $dialog.Add_ContentRendered({ if ($kd.erste) { [void]$kd.erste.name.Focus() } })
    $dialog.Owner = if ($script:buch) { $script:buch } else { $fenster }
    [void]$dialog.ShowDialog()
    # Bilder für neue Kategorien, die dann doch nicht gespeichert wurden
    foreach ($s in @((Get-QuestBilder).Keys | Where-Object { $_ -like 'kat:`**' })) { Set-QuestBild $s '' }
    $script:kd = $null; $script:buchStand = ''; Update-Buch
}
