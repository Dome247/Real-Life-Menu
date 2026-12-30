# Fenster »Bild ändern«: Vorschläge von ChatGPT, mitgelieferte Symbole oder ein eigenes Bild, für Quests und Glossareinträge.
# Gezeichnet wird in Questbild.ps1. Vorschläge je Eintrag stehen in bilder-vorschlaege.json bei den persönlichen Daten.

$script:VorschlagDatei = Join-Path (Split-Path $script:QuestDatei) 'bilder-vorschlaege.json'
$script:vorschlaege = $null
$script:bw = $null      # das offene Fenster: fenster, id und die benannten Teile

$script:BildXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Bild ändern" Width="640" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True" ShowInTaskbar="False"
        Background="Transparent" ResizeMode="NoResize" WindowStartupLocation="CenterOwner" FontFamily="Segoe UI" FontSize="14"
        Foreground="{DynamicResource Schrift}" UseLayoutRounding="True">
  RESSOURCEN
  <Border x:Name="Rahmen" Background="{DynamicResource HinterFest}" BorderBrush="{DynamicResource Akzent}" BorderThickness="1" CornerRadius="8">
    <StackPanel Margin="22,18,22,20">
      <DockPanel>
        <Button x:Name="Zu" DockPanel.Dock="Right" Style="{StaticResource Flach}" FontFamily="Segoe MDL2 Assets" Content="&#xE711;" Padding="8" Margin="0" VerticalAlignment="Top" IsCancel="True" AutomationProperties.Name="Schließen"/>
        <ContentControl x:Name="Jetzt" Margin="0,0,14,0" Focusable="False"/>
        <TextBlock x:Name="Titel" FontFamily="{DynamicResource Zier}" FontSize="20" FontWeight="SemiBold" Foreground="{DynamicResource Akzent}" TextWrapping="Wrap" VerticalAlignment="Center"/>
      </DockPanel>
      <TextBlock Text="Vorschläge" FontWeight="SemiBold" Margin="0,16,0,8"/>
      <ScrollViewer MaxHeight="196" VerticalScrollBarVisibility="Auto"><WrapPanel x:Name="Vorschlaege"/></ScrollViewer>
      <DockPanel Margin="0,6,0,0">
        <Button x:Name="Zeichnen" DockPanel.Dock="Right" Style="{StaticResource Flach}" Margin="8,0,0,0"/>
        <TextBlock Text="Wunsch" DockPanel.Dock="Left" Foreground="{DynamicResource Leise}" VerticalAlignment="Center" Margin="0,0,8,0"/>
        <TextBox x:Name="Wunsch" MaxLength="120" AutomationProperties.Name="Wunsch, freiwillig"/>
      </DockPanel>
      <TextBlock x:Name="Info" Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Margin="0,8,0,0"/>
      <DockPanel Margin="0,16,0,8">
        <Button x:Name="Bearbeiten" DockPanel.Dock="Right" Style="{StaticResource Flach}" Margin="8,0,0,0"/>
        <Button x:Name="Dazu" DockPanel.Dock="Right" Style="{StaticResource Flach}" Content="Bild hinzufügen" Margin="8,0,0,0"/>
        <TextBlock Text="Allgemeine Bilder" FontWeight="SemiBold" VerticalAlignment="Center"/>
      </DockPanel>
      <TextBlock x:Name="BearbeitenInfo" Foreground="{DynamicResource Leise}" FontSize="12.5" TextWrapping="Wrap" Margin="0,0,0,8" Text="Mit dem Plus kommt ein Vorschlag zu den allgemeinen Bildern, mit dem X löschst du ein Bild."/>
      <ScrollViewer Height="200" VerticalScrollBarVisibility="Auto"><WrapPanel x:Name="Symbole"/></ScrollViewer>
      <StackPanel Orientation="Horizontal" Margin="0,14,0,0">
        <Button x:Name="Eigenes" Style="{StaticResource Flach}" Content="Eigenes Bild …"/>
        <Button x:Name="Zurueck" Style="{StaticResource Flach}" Content="Zurücksetzen"/>
        <Button x:Name="Wiederholen" Style="{StaticResource Flach}" Content="Gelöschte Symbole zurückholen"/>
      </StackPanel>
    </StackPanel>
  </Border>
</Window>
'@

# --- Vorschläge merken ---
function Get-AlleVorschlaege {
    if ($null -eq $script:vorschlaege) {
        $script:vorschlaege = @{}
        if (Test-Path -LiteralPath $script:VorschlagDatei) { try { foreach ($p in (ConvertFrom-Json ([IO.File]::ReadAllText($script:VorschlagDatei, $script:Utf8))).PSObject.Properties) { $script:vorschlaege[$p.Name] = @($p.Value | ForEach-Object { [string]$_ }) } } catch { } }
    }
    $script:vorschlaege
}
function Get-Vorschlaege([string]$id) { @((Get-AlleVorschlaege)[$id] | Where-Object { $_ -and (Get-SymbolDatei $_) }) }
# Neues zuerst, höchstens zwölf je Eintrag. Ältere Dateien gehen weg, wenn sie nirgends mehr gebraucht werden.
function Add-Vorschlag([string]$id, [string]$name) {
    $alle = Get-AlleVorschlaege; $liste = @($name) + @(Get-Vorschlaege $id | Where-Object { $_ -ne $name })
    $alle[$id] = @($liste | Select-Object -First 12)
    foreach ($n in @($liste | Select-Object -Skip 12)) { Remove-UnbenutztesBild $n }
    [IO.File]::WriteAllText($script:VorschlagDatei, (ConvertTo-Json $alle), $script:Utf8)
}
function Remove-Vorschlag([string]$id, [string]$name) {
    $alle = Get-AlleVorschlaege; $alle[$id] = @($alle[$id] | Where-Object { $_ -and $_ -ne $name }); if (-not $alle[$id].Count) { $alle.Remove($id) }
    [IO.File]::WriteAllText($script:VorschlagDatei, (ConvertTo-Json $alle), $script:Utf8)
    if ((Get-QuestBilder)[$id] -eq $name) { Set-QuestBild $id '' }
    Remove-UnbenutztesBild $name
}
# Eine Bilddatei geht erst weg, wenn kein Eintrag, kein Vorschlag und die allgemeinen Bilder sie nicht mehr brauchen.
function Remove-UnbenutztesBild([string]$name) {
    if ($name -notmatch '^eigen-[a-z0-9]+$' -or $name -in @((Get-QuestBilder).Values) + @((Get-AlleVorschlaege).Values | ForEach-Object { $_ }) + (Get-Sammlung).bilder) { return }
    try { [IO.File]::Delete((Join-Path $script:LogoOrdner "$name.jpg")); $script:symbolSpeicher.Remove($name) } catch { }
}
# --- Allgemeine Bilder: für alle Einträge wählbar ---
# bildersammlung.json: bilder = eigene Bilder darin, ohne = mitgelieferte Symbole, die nicht mehr angeboten werden.
# Gelöschte Symbole bleiben in der App und passen weiter von selbst zu Titeln, sie lassen sich zurückholen.
$script:SammlungDatei = Join-Path (Split-Path $script:QuestDatei) 'bildersammlung.json'
$script:sammlung = $null
function Get-Sammlung {
    if ($null -eq $script:sammlung) {
        $s = $null; if (Test-Path -LiteralPath $script:SammlungDatei) { try { $s = ConvertFrom-Json ([IO.File]::ReadAllText($script:SammlungDatei, $script:Utf8)) } catch { } }
        $script:sammlung = @{ bilder = [string[]]@($s.bilder | Where-Object { $_ }); ohne = [string[]]@($s.ohne | Where-Object { $_ }) }
    }
    $script:sammlung
}
function Save-Sammlung { [IO.File]::WriteAllText($script:SammlungDatei, (ConvertTo-Json (Get-Sammlung)), $script:Utf8) }
function Set-Allgemein([string]$name, [bool]$an) {
    $s = Get-Sammlung; $rest = @($s.bilder | Where-Object { $_ -ne $name })
    if ($an -and ($name -notlike 'eigen-*' -or -not (Get-SymbolDatei $name))) { return }
    $s.bilder = [string[]]@(if ($an) { $name }; $rest); Save-Sammlung
    if (-not $an) { Remove-UnbenutztesBild $name }
}
function Set-SymbolOhne([string]$name) { if ($script:Symbole.Contains($name)) { $s = Get-Sammlung; $s.ohne = [string[]]@(@($s.ohne) + $name | Select-Object -Unique); Save-Sammlung } }
function Reset-SymbolOhne { (Get-Sammlung).ohne = [string[]]@(); Save-Sammlung }
# Kategorien haben die Kennung "kat:" und den Namen, neue im offenen Fenster »Kategorien« vorläufig "kat:*" und eine Nummer.
function Get-BildEintrag([string]$id) {
    if ($id -like 'kat:*') {
        $n = $id.Substring(4); $z = if ($script:kd) { $script:kd.zeilen | Where-Object { $_.schluessel -eq $id } | Select-Object -First 1 }
        return @{ art = 'kategorie'; name = $n; e = [pscustomobject]@{ id = $id; titel = $(if ($z) { $z.name.Text.Trim() } else { Get-Anzeige $n }); kategorie = $n } }
    }
    $q = Get-Quests | Where-Object { $_.id -eq $id } | Select-Object -First 1; if ($q) { return @{ art = 'quest'; e = $q } }
    $g = Get-Glossar | Where-Object { $_.id -eq $id } | Select-Object -First 1; if ($g) { @{ art = 'glossar'; e = $g } }
}
# Was ChatGPT über den Eintrag erfährt. Namen von Personen und alles aus Handy-Kontakten bleiben hier.
# Kategorien für Personen können wie eine Familie heißen, ihr Name bleibt deshalb hier.
function Test-Personenkategorie($b, $kl) {
    $z = if ($script:kd) { $script:kd.zeilen | Where-Object { $_.schluessel -eq $b.e.id } | Select-Object -First 1 }
    if (-not $z) { return (Get-FeldSchluessel (Get-Frage $b.name $kl) $kl) -eq 'wer' }
    while ($o = Get-OberZeile $z) { $z = $o }; $wer = $script:kd.zeilen | Where-Object { $_.alt -eq 'Besondere Personen' } | Select-Object -First 1
    $z.alt -in 'Personen', 'Besondere Personen' -or ($z.frage.Text.Trim() -and $z.frage.Text.Trim() -eq $wer.frage.Text.Trim())
}
function Get-Bildthema($b) {
    if ($b.art -eq 'quest') { if ($b.e.quelle -eq 'kontakt') { return 'Geburtstag' }; return [string]$b.e.titel }
    $kl = @(Get-Kategorien); if ($b.art -eq 'kategorie') { return $(if (Test-Personenkategorie $b $kl) { 'Freundschaft' } elseif ($b.e.titel) { [string]$b.e.titel } else { 'Ort' }) }
    if ($b.e.quelle -eq 'kontakt' -or (Get-FeldSchluessel (Get-Frage $b.e.kategorie $kl) $kl) -eq 'wer') { return 'Freundschaft' }
    [string]$b.e.titel
}
function Get-Eintragsbild($b) { if ($b.art -eq 'quest') { Get-BildName $b.e } elseif ($b.art -eq 'kategorie') { Get-KategorieZeilenbild $b } else { Get-GlossarBild $b.e @(Get-Kategorien) } }

# --- Fenster ---
function Set-Bildwahl([string]$bild) {
    Set-QuestBild $script:bw.id $bild; Update-Buch; Update-Leiste; if ($script:kd) { Update-Kategorienbilder }; Update-Bildfenster
}
# Kleiner Knopf auf der Ecke eines Bildes, nur beim Bearbeiten zu sehen
function New-Bildecke([string]$zeichen, [string]$name, [string]$seite, $tag, [scriptblock]$tun) {
    $k = New-FlachKnopf $zeichen $tag $tun; $k.FontFamily = 'Segoe MDL2 Assets'; $k.FontSize = 11; $k.Padding = '5'; $k.Margin = '2'; $k.HorizontalAlignment = $seite; $k.VerticalAlignment = 'Top'
    $k.SetResourceReference([Windows.Controls.Control]::BackgroundProperty, 'HinterFest'); [Windows.Automation.AutomationProperties]::SetName($k, $name); $k
}
function New-Bildkachel([string]$bild, [int]$groesse, [string]$name, [string]$ist, $ecken) {
    $k = New-FlachKnopf '' $bild { if (-not $script:bw.bearbeitenAn) { Set-Bildwahl $this.Tag } }; $k.Content = New-Bildfeld (Get-Symbolbild $bild) $groesse; $k.Padding = '0'; $k.Margin = '0'; $k.BorderThickness = 2; Set-Rahmen $k ($bild -eq $ist)
    [Windows.Automation.AutomationProperties]::SetName($k, $name)
    $g = New-Object Windows.Controls.Grid; $g.Margin = '0,0,5,5'; $g.Tag = $bild; [void]$g.Children.Add($k); foreach ($e in $ecken) { [void]$g.Children.Add($e) }; $g
}
function Update-AllgemeineBilder([string]$ist) {
    $w = $script:bw; $s = Get-Sammlung; $stand = "$($s.bilder) | $($s.ohne) | $($w.bearbeitenAn)"
    if ($w.stand -eq $stand) { foreach ($g in $w.Symbole.Children) { Set-Rahmen $g.Children[0] ($g.Tag -eq $ist) }; return }
    $w.stand = $stand; $w.Symbole.Children.Clear(); $nr = 0
    foreach ($n in @($s.bilder | Where-Object { Get-SymbolDatei $_ })) {
        $nr++; $ecke = if ($w.bearbeitenAn) { New-Bildecke ([string][char]0xE711) (L 'Bild löschen') 'Right' $n { Set-Allgemein $this.Tag $false; Update-Bildfenster } }
        [void]$w.Symbole.Children.Add((New-Bildkachel $n 54 (L 'Eigenes Bild {0}' $nr) $ist $ecke))
    }
    foreach ($n in $script:Symbole.Keys) {
        if ($n -in $s.ohne) { continue }
        $ecke = if ($w.bearbeitenAn) { New-Bildecke ([string][char]0xE711) (L 'Bild löschen') 'Right' $n { Set-SymbolOhne $this.Tag; Update-Bildfenster } }
        [void]$w.Symbole.Children.Add((New-Bildkachel $n 54 (L "Symbol {0}" $n) $ist $ecke))
    }
}
function Update-Bildfenster {
    $w = $script:bw; if (-not $w) { return }
    $b = Get-BildEintrag $w.id; if (-not $b) { $w.fenster.Close(); return }
    $ist = Get-Eintragsbild $b; $w.Titel.Text = (L 'Bild für »{0}«' $b.e.titel); $w.Jetzt.Content = New-Bildfeld (Get-Symbolbild $ist) 64
    $w.Vorschlaege.Children.Clear(); $nr = 0
    $offen = @(@($script:zeichnung) + @($script:zeichenSchlange) | Where-Object { $_ -and $_.id -eq $w.id -and $_.vorschlag }).Count
    for ($i = 0; $i -lt $offen; $i++) {
        $f = New-Object Windows.Controls.Grid; $f.Width = 90; $f.Height = 90; $f.Margin = '0,0,8,8'; [void]$f.Children.Add((New-Bildfeld $null 90))
        $t = New-Text $(if ($i -eq 0 -and $script:zeichnung.id -eq $w.id) { (L 'Wird gezeichnet …') } else { (L 'Vorgemerkt') }) 'Leise' 12; $t.Foreground = New-Pinsel (ConvertTo-Farbe '#C9BDA8'); $t.TextAlignment = 'Center'; $t.HorizontalAlignment = 'Center'; $t.VerticalAlignment = 'Center'; $t.Margin = '4'; [void]$f.Children.Add($t); [void]$w.Vorschlaege.Children.Add($f)
    }
    foreach ($n in (Get-Vorschlaege $w.id)) {
        $nr++; $drin = $n -in (Get-Sammlung).bilder
        $ecken = @(if ($w.bearbeitenAn) {
            New-Bildecke ([string][char]0xE711) (L 'Bild löschen') 'Right' $n { Remove-Vorschlag $script:bw.id $this.Tag; Update-Buch; Update-Leiste; Update-Bildfenster }
            if ($n -like 'eigen-*') { New-Bildecke ([string][char]$(if ($drin) { 0xE73E } else { 0xE710 })) $(if ($drin) { (L 'Aus den allgemeinen Bildern nehmen') } else { (L 'Zu den allgemeinen Bildern legen') }) 'Left' $n { Set-Allgemein $this.Tag ($this.Tag -notin (Get-Sammlung).bilder); Update-Bildfenster } }
        })
        $g = New-Bildkachel $n 86 ((L 'Vorschlag {0}' $nr) + $(if ($n -eq $ist) { (L ', gewählt') })) $ist $ecken; $g.Margin = '0,0,8,8'; [void]$w.Vorschlaege.Children.Add($g)
    }
    if (-not $offen -and -not $nr) { [void]$w.Vorschlaege.Children.Add((New-Text (L 'Noch keine. Lass dir drei zeichnen oder nimm ein Symbol von unten.') 'Leise' 13)) }
    $w.Zeichnen.Content = if ($offen) { (L 'Abbrechen') } else { (L 'Drei neue Vorschläge zeichnen') }
    $w.Info.Text = if ($w.fehler) { $w.fehler } else { (L 'ChatGPT zeichnet drei verschiedene Bilder, eins dauert etwa eine Minute. Hinaus gehen nur der Titel und dein Wunsch, bei Personen nur der Wunsch.') }
    if ($b.art -eq 'kategorie' -and -not $w.fehler) { $w.Info.Text = (L 'Das Bild gilt für alle Einträge dieser Kategorie, die kein eigenes haben.') + ' ' + $(if (Test-Personenkategorie $b @(Get-Kategorien)) { (L 'ChatGPT zeichnet drei verschiedene Bilder, eins dauert etwa eine Minute. Hinaus geht nur dein Wunsch.') } else { (L 'ChatGPT zeichnet drei verschiedene Bilder, eins dauert etwa eine Minute. Hinaus gehen nur der Name der Kategorie und dein Wunsch.') }) }
    Set-Farbe $w.Info $(if ($w.fehler) { 'Fehler' } else { 'Leise' })
    Update-AllgemeineBilder $ist
    $w.Bearbeiten.Content = if ($w.bearbeitenAn) { (L 'Fertig') } else { (L 'Bilder bearbeiten') }; $w.BearbeitenInfo.Visibility = if ($w.bearbeitenAn) { 'Visible' } else { 'Collapsed' }
    $w.Wiederholen.Visibility = if ($w.bearbeitenAn -and (Get-Sammlung).ohne.Count) { 'Visible' } else { 'Collapsed' }
    $w.Zurueck.Visibility = if ((Get-QuestBilder)[$w.id]) { 'Visible' } else { 'Collapsed' }
}
function Add-Vorschlagsrunde {
    $w = $script:bw; $w.fehler = ''; $b = Get-BildEintrag $w.id; if (-not $b) { return }
    if (-not (Get-Zeichenweg)) { try { Start-Zeichnung '' } catch { $w.fehler = $_.Exception.Message }; Update-Bildfenster; return }
    Add-Vorschlaege $b $w.Wunsch.Text.Trim(); Update-Bildfenster
}
function Add-Vorschlaege($b, [string]$wunsch) {
    $nr = @(Get-Vorschlaege $b.e.id).Count
    foreach ($i in 0..2) { $script:zeichenSchlange.Enqueue(@{ id = [string]$b.e.id; titel = [string]$b.e.titel; thema = Get-Bildthema $b; wunsch = $wunsch; variante = $nr + $i; still = $true; vorschlag = $true }) }
    $zeichenuhr.Start()
}
# Nur die Vorschläge dieses Eintrags, andere vorgemerkte Logos bleiben in der Reihe.
function Stop-Vorschlagsrunde([string]$id) {
    $rest = @($script:zeichenSchlange | Where-Object { -not ($_.vorschlag -and $_.id -eq $id) }); $script:zeichenSchlange.Clear(); foreach ($z in $rest) { $script:zeichenSchlange.Enqueue($z) }
    if ($script:zeichnung -and $script:zeichnung.vorschlag -and $script:zeichnung.id -eq $id) { Close-KiLauf $script:zeichnung.lauf; $script:zeichnung = $null }
    $a = Get-Zeichenauftraege; if ($a[$id].stand -eq 'offen') { $a.Remove($id); Save-Zeichenauftraege $a }
}
# --- Aufträge vom Handy ---
# Am Handy gelöschte, aufgehobene und hinzugefügte Bilder, der Reihe nach. Liefert, was noch auf ein Foto wartet.
function Merge-Bildaktionen($liste) {
    foreach ($a in @($liste | Where-Object { $_ })) {
        $n = [string]$a.n; $id = [string]$a.id; if ($n -notmatch '^[a-z0-9-]{0,40}$' -or $id -notmatch '^[a-z0-9]{0,40}$') { continue }
        if ($n -cmatch '^[a-f0-9]{32}$') {   # ein Foto vom Handy
            $logo = if ($a.a -eq 'weg') { 'eigen-' + $n.Substring(0, 12) } else { Import-Handybild $n }; if (-not $logo) { if ($a.a -in 'dazu', 'heraus') { $a }; continue }; $n = $logo
        }
        switch ([string]$a.a) {
            'dazu' { Set-Allgemein $n $true }
            'heraus' { if ($n -in (Get-Sammlung).bilder) { Set-Allgemein $n $false } }
            'weg' { if ($id -and $n -in @((Get-AlleVorschlaege)[$id]) + (Get-QuestBilder)[$id]) { Remove-Vorschlag $id $n } }
            'ohne' { Set-SymbolOhne $n }
            'alle' { Reset-SymbolOhne }
        }
    }
}
# Ein Foto vom Handy als Bild ablegen, immer unter demselben Namen. $null: noch nicht da
function Import-Handybild([string]$foto) {
    $logo = 'eigen-' + $foto.Substring(0, 12); if (Get-SymbolDatei $logo) { return $logo }
    $datei = Get-FotoDatei $foto; if (-not $datei) { return }
    try { $n = Import-Bild $datei $script:LogoOrdner; [IO.File]::Move((Join-Path $script:LogoOrdner "$n.jpg"), (Join-Path $script:LogoOrdner "$logo.jpg")); $logo } catch { }
}
# Das Handy ist nie online. Es merkt sich nur den Wunsch, gezeichnet wird hier nach dem Abgleich, die Vorschläge gehen mit dem nächsten zurück.
# zeichenauftraege.json: Kennung -> wunsch, stand (offen, fertig, fehler), text (warum es nicht ging), zeit
$script:AuftragDatei = Join-Path (Split-Path $script:QuestDatei) 'zeichenauftraege.json'
function Get-Zeichenauftraege {
    $a = @{}; if (Test-Path -LiteralPath $script:AuftragDatei) { try { foreach ($p in (ConvertFrom-Json ([IO.File]::ReadAllText($script:AuftragDatei, $script:Utf8))).PSObject.Properties) { $a[$p.Name] = @{ wunsch = [string]$p.Value.wunsch; stand = [string]$p.Value.stand; text = [string]$p.Value.text; zeit = [string]$p.Value.zeit } } } catch { } }
    $a
}
function Save-Zeichenauftraege($a) { [IO.File]::WriteAllText($script:AuftragDatei, (ConvertTo-Json $a -Depth 4), $script:Utf8) }
# Neue Aufträge dazu, $null heißt am Handy abgebrochen. Von den erledigten bleiben die letzten zehn, damit das Handy nicht zu viel schleppt.
function Merge-Zeichenauftraege($neu) {
    $a = Get-Zeichenauftraege; $zeit = (Get-Date).ToString('s')
    if ($neu) { foreach ($p in $neu.PSObject.Properties) {
        if ($p.Name -notmatch '^[a-z0-9]{1,40}$') { continue }
        if ($null -eq $p.Value) { $a.Remove($p.Name); continue }
        $w = ([string]$p.Value).Trim(); if ($w.Length -gt 120) { $w = $w.Substring(0, 120) }
        $geht = [bool](Get-Zeichenweg)
        $a[$p.Name] = @{ wunsch = $w; stand = $(if ($geht) { 'offen' } else { 'fehler' }); text = [string]$(if (-not $geht) { (L 'Dafür braucht es ChatGPT: entweder das Programm Codex von OpenAI mit deinem ChatGPT-Konto oder einen Schlüssel von OpenAI in den Optionen.') }); zeit = $zeit }
    } }
    $da = @(@(Get-Quests) + @(Get-Glossar) | ForEach-Object id); foreach ($id in @($a.Keys)) { if ($id -notin $da) { $a.Remove($id) } }
    foreach ($id in @($a.Keys | Where-Object { $a[$_].stand -ne 'offen' } | Sort-Object { $a[$_].zeit } -Descending | Select-Object -Skip 10)) { $a.Remove($id) }
    $a
}
function Start-Zeichenauftraege($neu) {
    if ($neu) { foreach ($p in $neu.PSObject.Properties) { if ($null -eq $p.Value) { Stop-Vorschlagsrunde $p.Name } } }
    $a = Merge-Zeichenauftraege $neu; if (-not $a.Count -and -not (Test-Path -LiteralPath $script:AuftragDatei)) { return }
    Save-Zeichenauftraege $a
    foreach ($id in @($a.Keys | Where-Object { $a[$_].stand -eq 'offen' } | Sort-Object { $a[$_].zeit })) {
        if (@(@($script:zeichnung) + @($script:zeichenSchlange) | Where-Object { $_ -and $_.id -eq $id -and $_.vorschlag }).Count) { continue }
        $b = Get-BildEintrag $id; if ($b) { Add-Vorschlaege $b $a[$id].wunsch }
    }
}
# Fertig oder gescheitert: gleich ans Handy, falls es noch angesteckt ist. Gescheitertes beginnt nie von selbst neu, sonst kostet es immer wieder.
function Complete-Zeichenauftrag([string]$id, [string]$fehler) {
    $a = Get-Zeichenauftraege; $offen = @($a.Keys | Where-Object { $a[$_].stand -eq 'offen' -and ($fehler -or $_ -eq $id) }); if (-not $offen.Count) { return }
    foreach ($i in $offen) { $a[$i].stand = if ($fehler) { 'fehler' } else { 'fertig' }; $a[$i].text = $fehler; $a[$i].zeit = (Get-Date).ToString('s') }
    Save-Zeichenauftraege $a; Send-Zeichenstand
}
# Auch jedes einzelne Bild geht gleich ans Handy, falls es angesteckt ist.
function Send-Zeichenstand {
    if ($script:handyLauf -and $script:handyLauf.modus -ne 'horchen') { $script:handyNochmal = $true } elseif ($script:handyApp) { Start-Handy }
}
function Show-Bildfenster([string]$id) {
    Save-Eintrag; if ($script:bw) { $script:bw.fenster.Close() }
    if (-not (Get-BildEintrag $id)) { return }
    # Ein eigenes Bild bleibt als Vorschlag stehen, damit man zurückwechseln kann.
    $jetzt = (Get-QuestBilder)[$id]; if ($jetzt -like 'eigen-*' -and $jetzt -notin @(Get-Vorschlaege $id)) { Add-Vorschlag $id $jetzt }
    $stile = [regex]::Match($script:BuchXaml, '(?s)<Window\.Resources>.*?(?=</Window\.Resources>)').Value + '</Window.Resources>'
    $f = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader ([xml](Convert-Xaml $script:BildXaml.Replace('RESSOURCEN', $stile)))))
    $f.Resources.MergedDictionaries.Add($script:farben); $script:bw = @{ fenster = $f; id = $id; fehler = '' }
    foreach ($m in [regex]::Matches($script:BildXaml, 'x:Name="(\w+)"')) { $script:bw[$m.Groups[1].Value] = $f.FindName($m.Groups[1].Value) }
    $script:bw.Bearbeiten.Add_Click({ $script:bw.bearbeitenAn = -not $script:bw.bearbeitenAn; Update-Bildfenster })
    $script:bw.Wiederholen.Add_Click({ Reset-SymbolOhne; Update-Bildfenster })
    $script:bw.Dazu.Add_Click({
        $d = New-Object Microsoft.Win32.OpenFileDialog; $d.Filter = 'Bilder|*.jpg;*.jpeg;*.png;*.bmp;*.gif;*.tif;*.tiff'; $d.Multiselect = $true
        if (-not $d.ShowDialog($script:bw.fenster)) { return }
        $script:bw.fehler = ''; foreach ($x in $d.FileNames) { try { Set-Allgemein (Import-Bild $x $script:LogoOrdner) $true } catch { $script:bw.fehler = $_.Exception.Message } }; Update-Bildfenster
    })
    $script:bw.Rahmen.Add_MouseLeftButtonDown({ $script:bw.fenster.DragMove() })
    $script:bw.Zu.Add_Click({ $script:bw.fenster.Close() })
    $script:bw.Zeichnen.Add_Click({ if ($this.Content -eq (L 'Abbrechen')) { Stop-Vorschlagsrunde $script:bw.id; $script:buchStand = ''; Update-Buch; Update-Bildfenster } else { Add-Vorschlagsrunde } })
    $script:bw.Zurueck.Add_Click({ Set-Bildwahl '' })
    $script:bw.Eigenes.Add_Click({
        $d = New-Object Microsoft.Win32.OpenFileDialog; $d.Filter = 'Bilder|*.jpg;*.jpeg;*.png;*.bmp;*.gif;*.tif;*.tiff'
        if (-not $d.ShowDialog($script:bw.fenster)) { return }
        try { $n = Import-Bild $d.FileName $script:LogoOrdner; Add-Vorschlag $script:bw.id $n; Set-Bildwahl $n } catch { $script:bw.fehler = $_.Exception.Message; Update-Bildfenster }
    })
    $f.Add_Closed({ $script:bw = $null }); $f.Owner = if ($script:kd) { $script:kd.fenster } else { $script:buch }; Update-Bildfenster; $f.Show()
}
