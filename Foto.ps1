# Fotos zu Glossareinträgen. Der Eintrag merkt sich nur den Namen (Feld "foto"), die Datei liegt in Questleiste-Daten\fotos.
# Eine Datei ändert sich nie, ein anderes Foto bekommt einen neuen Namen. So reicht beim Abgleich der Vergleich der Namen.
# Gespeichert wird eine Kopie mit höchstens 1600 Pixeln und ohne Zusatzangaben, also auch ohne den Aufnahmeort.

$script:FotoOrdner = Join-Path (Split-Path $script:QuestDatei) 'fotos'
$script:FotoKante = 1600
$script:fotoZeigt = $null

function Test-Fotoname([string]$name) { $name -cmatch '^[a-z0-9]{8,40}$' }
function Get-FotoDatei([string]$name) {
    if (Test-Fotoname $name) { $d = Join-Path $script:FotoOrdner "$name.jpg"; if ([IO.File]::Exists($d)) { $d } }
}
function Get-Fotonamen($glossar) { @($glossar | ForEach-Object { [string]$_.foto } | Where-Object { Test-Fotoname $_ } | Select-Object -Unique) }

# Verkleinert eine Bilddatei, dreht sie richtig herum und gibt den Namen der Kopie zurück.
function Import-Foto([string]$datei) {
    try {
        $s = [IO.File]::OpenRead($datei)
        try { $b = [Windows.Media.Imaging.BitmapDecoder]::Create($s, 'None', 'OnLoad').Frames[0] } finally { $s.Dispose() }
        $lage = try { [int]$b.Metadata.GetQuery('/app1/ifd/{ushort=274}') } catch { 1 }
        $m = [Math]::Min(1.0, $script:FotoKante / [Math]::Max($b.PixelWidth, $b.PixelHeight))
        $g = New-Object Windows.Media.TransformGroup
        $g.Children.Add((New-Object Windows.Media.ScaleTransform $m, $m))
        $grad = switch ($lage) { 3 { 180 } 6 { 90 } 8 { 270 } default { 0 } }
        if ($grad) { $g.Children.Add((New-Object Windows.Media.RotateTransform $grad)) }
        $k = New-Object Windows.Media.Imaging.TransformedBitmap $b, $g
        # Neu gepackt aus den Bildpunkten allein, dabei bleiben Aufnahmeort und andere Angaben zurück.
        $enc = New-Object Windows.Media.Imaging.JpegBitmapEncoder; $enc.QualityLevel = 85
        $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($k, $null, $null, $null))
        [void][IO.Directory]::CreateDirectory($script:FotoOrdner)
        $name = [guid]::NewGuid().ToString('N'); $ziel = Join-Path $script:FotoOrdner "$name.jpg"
        $d = [IO.File]::Create("$ziel.neu"); try { $enc.Save($d) } finally { $d.Dispose() }
        [IO.File]::Move("$ziel.neu", $ziel)
    } catch { throw (L 'Diese Datei lässt sich nicht als Bild öffnen.') }
    $name
}
function Set-Foto([string]$id, [string]$name) {
    Edit-Quests { param($ql, $gl) $x = $gl | Where-Object { $_.id -eq $id }; if ($x) { $x | Add-Member foto $name -Force } }
}
# Räumt Fotos weg, die seit 30 Tagen kein Eintrag mehr nennt. Bis dahin klappen Rückgängig und ein später Abgleich.
function Clear-Fotos {
    if (-not [IO.Directory]::Exists($script:FotoOrdner)) { return }
    $gl = @(Get-Glossar); if (-not $gl.Count) { return }
    $da = Get-Fotonamen $gl
    foreach ($f in Get-ChildItem -LiteralPath $script:FotoOrdner -Filter *.jpg -File) {
        if ($f.BaseName -in $da) { $f.LastWriteTime = Get-Date } elseif ($f.LastWriteTime -lt (Get-Date).AddDays(-30)) { $f.Delete() }
    }
}

# --- Im Questbuch ---
function Update-Foto($e, [bool]$glossar) {
    $name = if ($glossar -and $e) { [string]$e.foto } else { '' }
    $bu.KFoto.Visibility = if ($glossar -and $e) { 'Visible' } else { 'Collapsed' }
    $bu.KFoto.Content = if ($name) { (L 'Foto ändern …') } else { (L 'Foto hinzufügen …') }
    $bu.KFotoWeg.Visibility = if ($name) { 'Visible' } else { 'Collapsed' }
    $bu.FFoto.Visibility = $bu.KFotoWeg.Visibility
    if (-not $name) { $script:fotoZeigt = $null; $bu.FFoto.Content = $null; return }
    if ($name -ceq $script:fotoZeigt) { return }
    $script:fotoZeigt = $null
    $datei = Get-FotoDatei $name
    $b = if ($datei) { try { Read-Bild $datei 600 } catch { } }
    if ($b) {
        $r = New-Object Windows.Controls.Border; $r.CornerRadius = 5; $m = [Math]::Min(270.0 / $b.PixelWidth, 330 / $b.PixelHeight)
        $r.Width = $b.PixelWidth * $m; $r.Height = $b.PixelHeight * $m
        $p = New-Object Windows.Media.ImageBrush $b; $p.Stretch = 'UniformToFill'; [Windows.Media.RenderOptions]::SetBitmapScalingMode($r, 'HighQuality'); $r.Background = $p
        $bu.FFoto.Content = $r; $script:fotoZeigt = $name
    } else { $t = New-Text (L 'Das Foto kommt beim nächsten Abgleich.') 'Leise' 12.5; $t.TextWrapping = 'Wrap'; $t.Width = 160; $t.Margin = '10'; $bu.FFoto.Content = $t }
}
function Show-Foto([string]$name) {
    $datei = Get-FotoDatei $name; if (-not $datei) { return }
    $b = Read-Bild $datei 0; $platz = [Windows.SystemParameters]::WorkArea
    $m = [Math]::Min(1.0, [Math]::Min($platz.Width * 0.9 / $b.PixelWidth, $platz.Height * 0.9 / $b.PixelHeight))
    $f = New-Object Windows.Window; $f.Title = (L 'Foto'); $f.WindowStyle = 'None'; $f.ResizeMode = 'NoResize'; $f.ShowInTaskbar = $false
    $f.SizeToContent = 'WidthAndHeight'; $f.WindowStartupLocation = 'CenterScreen'; $f.Background = [Windows.Media.Brushes]::Black
    $i = New-Object Windows.Controls.Image; $i.Source = $b; $i.Width = $b.PixelWidth * $m; $i.Height = $b.PixelHeight * $m; $f.Content = $i
    $f.Add_MouseLeftButtonUp({ $this.Close() }); $f.Add_KeyDown({ if ($_.Key -in 'Escape', 'Return', 'Space') { $this.Close() } })
    $f.Owner = $script:buch; $f.Show(); [void]$f.Activate()
}
function Update-NachFoto { $script:buchStand = ''; Update-Buch }
function Register-FotoKlicks {
    $bu.FFoto.Add_Click({ $id = $script:offen.Glossar; $e = Get-Glossar | Where-Object { $_.id -eq $id }; if ($e) { Show-Foto ([string]$e.foto) } })
    $bu.KFoto.Add_Click({
        $id = $script:offen.Glossar
        $d = New-Object Microsoft.Win32.OpenFileDialog; $d.Filter = 'Bilder|*.jpg;*.jpeg;*.png;*.bmp;*.gif;*.tif;*.tiff;*.heic;*.webp'
        if (-not $d.ShowDialog($script:buch)) { return }
        try { Save-Eintrag; Set-Foto $id (Import-Foto $d.FileName); Update-NachFoto } catch { $bu.FStand.Text = $_.Exception.Message }
    })
    $bu.KFotoWeg.Add_Click({ Save-Eintrag; Set-Foto $script:offen.Glossar ''; Update-NachFoto })
}
