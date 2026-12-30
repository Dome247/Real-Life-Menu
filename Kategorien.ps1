# Fenster »Kategorien«: legt fest, unter welcher Frage eine Glossar-Kategorie in Quests erscheint. Wird von Questleiste.ps1 geladen.

$script:KategorieXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Kategorien" Width="560" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True" ShowInTaskbar="False"
        Background="Transparent" ResizeMode="NoResize" WindowStartupLocation="CenterScreen" FontFamily="Segoe UI" FontSize="14"
        Foreground="{DynamicResource Schrift}" UseLayoutRounding="True">
  RESSOURCEN
  </Window.Resources>
  <Border Background="{DynamicResource HinterFest}" BorderBrush="{DynamicResource Akzent}" BorderThickness="1" CornerRadius="8">
    <StackPanel Margin="22,18,22,20">
      <TextBlock Text="Kategorien" FontFamily="{DynamicResource Zier}" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}"/>
      <TextBlock Text="Jede Kategorie aus dem Glossar kann in Quests ein Feld sein. Rechts steht, wie es dort heißt, zum Beispiel »Womit«. Bleibt es leer, gibt es kein Feld. Gleiche Namen teilen sich ein Feld." FontSize="12.5" Foreground="{DynamicResource Leise}" TextWrapping="Wrap" Margin="0,6,0,14"/>
      <DockPanel Margin="0,0,0,4">
        <TextBlock Text="Kategorie im Glossar" Width="236" FontSize="12.5" Foreground="{DynamicResource Leise}"/>
        <TextBlock Text="Feld in Quests" FontSize="12.5" Foreground="{DynamicResource Leise}"/>
      </DockPanel>
      <ScrollViewer VerticalScrollBarVisibility="Auto" MaxHeight="340"><StackPanel x:Name="Zeilen"/></ScrollViewer>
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

# $alt ist der bisherige Name, leer bei einer neuen Kategorie.
function Add-KategorieZeile([string]$alt, [string]$frage, [int]$anzahl) {
    $z = [pscustomobject]@{ alt = $alt; frageAlt = $frage; name = New-Object Windows.Controls.TextBox; frage = New-Object Windows.Controls.TextBox; feld = New-Object Windows.Controls.StackPanel; vorher = ''; weg = $false }
    $nr = $kd.zeilen.Count + 1
    $z.name.Text = Get-Anzeige $alt; $z.name.Width = 220; $z.name.Margin = '0,0,16,0'; $z.name.MaxLength = 40; $z.name.Name = "Name$nr"
    $z.frage.Text = Get-Anzeige $frage; $z.frage.Width = 160; $z.frage.MaxLength = 30; $z.frage.Name = "Frage$nr"
    [Windows.Automation.AutomationProperties]::SetName($z.name, $(if ($alt) { (L "Kategorie {0}" (Get-Anzeige $alt)) } else { (L 'Neue Kategorie') }))
    [Windows.Automation.AutomationProperties]::SetName($z.frage, $(if ($alt) { (L "Feld für {0}" (Get-Anzeige $alt)) } else { (L 'Feld für neue Kategorie') }))
    if ($alt -in $script:Standardfragen.Keys) { $z.name.IsReadOnly = $true; $z.name.Opacity = 0.7; $z.name.ToolTip = (L 'Diese Kategorie gehört fest zur Questleiste. Wie das Feld heißt, bestimmst du.') }
    $z.feld.Orientation = 'Horizontal'; $z.feld.Margin = '0,0,0,6'
    [void]$z.feld.Children.Add($z.name); [void]$z.feld.Children.Add($z.frage)
    if ($anzahl) { $t = New-Text $(if ($anzahl -eq 1) { (L '1 Eintrag') } else { (L "{0} Einträge" $anzahl) }) 'Leise' 12.5; $t.VerticalAlignment = 'Center'; $t.Margin = '12,0,0,0'; [void]$z.feld.Children.Add($t) }
    elseif ($alt -notin $script:Standardfragen.Keys) {
        $k = New-FlachKnopf (L 'Löschen') $z { $this.Tag.weg = $true; $this.Tag.feld.Visibility = 'Collapsed' }; $k.Margin = '10,0,0,0'; [void]$z.feld.Children.Add($k)
        [Windows.Automation.AutomationProperties]::SetName($k, (L "{0} löschen" $alt).Trim())
    }
    if (-not $alt) {
        # Neue Kategorie: Das Feld heißt erst mal genauso, bis man es selbst ändert.
        $z.name.Tag = $z
        $z.name.Add_TextChanged({ $x = $this.Tag; if ($x.frage.Text -ceq $x.vorher) { $x.frage.Text = $this.Text }; $x.vorher = $this.Text })
    }
    $kd.zeilen.Add($z); [void]$kd.Zeilen_.Children.Add($z.feld)
    $z
}

function Save-Kategorien {
    $zeilen = $kd.zeilen
    Edit-Quests {
        param($ql, $gl, $kl)
        $namen = @{}
        foreach ($z in $zeilen) {
            $neu = Get-Kennung $z.name.Text.Trim(); $frage = Get-Kennung $z.frage.Text.Trim()
            if ($z.weg) { foreach ($k in @($kl | Where-Object { $z.alt -and $_.name -eq $z.alt })) { [void]$kl.Remove($k) }; continue }
            if (-not $neu) { if ($z.alt -or $frage) { throw (L 'Einer Kategorie fehlt noch der Name.') }; continue }
            if ($namen[$neu]) { throw (L "»{0}« gibt es doppelt." $neu) }; $namen[$neu] = $true
            if (-not $z.alt) {
                if ($neu -in @(Get-KategorieNamen $gl $kl)) { throw (L "»{0}« gibt es schon." $neu) }
                $kl.Add([pscustomobject]@{ name = $neu; frage = '' })
            } elseif ($neu -cne $z.alt) { Rename-Kategorie $ql $gl $kl $z.alt $neu }
            if (-not $z.alt -or $frage -cne $z.frageAlt) { Set-Frage $ql $gl $kl $neu $frage }
        }
    }
}

function Show-Kategorien([switch]$neu) {
    Save-Eintrag
    $stile = [regex]::Match($script:BuchXaml, '(?s)<Window\.Resources>.*?(?=</Window\.Resources>)').Value
    $dialog = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml](Convert-Xaml $script:KategorieXaml).Replace('RESSOURCEN', $stile))))
    $dialog.Resources.MergedDictionaries.Add($script:farben)
    $script:kd = @{ fenster = $dialog; zeilen = New-Object 'System.Collections.Generic.List[object]'; Zeilen_ = $dialog.FindName('Zeilen'); Fehler = $dialog.FindName('Fehler') }
    $gl = @(Get-Glossar); $kl = @(Get-Kategorien)
    foreach ($n in (Get-KategorieNamen $gl $kl)) { [void](Add-KategorieZeile $n (Get-Frage $n $kl) @($gl | Where-Object { $_.kategorie -eq $n }).Count) }
    if ($neu) { $kd.erste = Add-KategorieZeile '' '' 0 }
    $dialog.FindName('Dazu').Add_Click({ $z = Add-KategorieZeile '' '' 0; $z.feld.BringIntoView(); [void]$z.name.Focus() })
    $dialog.FindName('Speichern').Add_Click({
        try { Save-Kategorien } catch { $kd.Fehler.Text = $_.Exception.Message; return }
        $kd.fenster.Close()
        $script:buchStand = ''; Update-Leiste
    })
    $dialog.Add_MouseLeftButtonDown({ $kd.fenster.DragMove() })
    $dialog.Add_ContentRendered({ if ($kd.erste) { [void]$kd.erste.name.Focus() } })
    $dialog.Owner = if ($script:buch) { $script:buch } else { $fenster }
    [void]$dialog.ShowDialog()
}
