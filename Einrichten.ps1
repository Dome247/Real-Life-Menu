# Legt eine Verknüpfung zu Real Life Menu auf dem Desktop an, mit -Autostart auch für den Start bei der Anmeldung.
param([switch]$Autostart, [string]$Ziel = [Environment]::GetFolderPath('Desktop'))
$ErrorActionPreference = 'Stop'
$ordner = @($Ziel)
if ($Autostart) { $ordner += [Environment]::GetFolderPath('Startup') }
$shell = New-Object -ComObject WScript.Shell
foreach ($o in $ordner) {
    $v = $shell.CreateShortcut((Join-Path $o 'Real Life Menu.lnk'))
    # conhost --headless startet PowerShell ganz ohne Konsolenfenster. Direkt gestartet öffnet Windows 11 dafür das Terminal.
    $v.TargetPath = "$env:SystemRoot\System32\conhost.exe"
    $v.Arguments = "--headless `"$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe`" -NoProfile -ExecutionPolicy Bypass -STA -File `"$PSScriptRoot\Questleiste.ps1`""
    $v.WorkingDirectory = $PSScriptRoot
    $v.WindowStyle = 1
    $v.IconLocation = "$PSScriptRoot\zeichen.ico,0"
    $v.Description = 'Real Life Menu öffnen'
    $v.Save()
    # Die Verknüpfung unter dem früheren Namen geht weg, wenn sie auf dieses Programm zeigt.
    $alt = Join-Path $o 'Questleiste.lnk'
    if ((Test-Path -LiteralPath $alt) -and $shell.CreateShortcut($alt).Arguments -eq $v.Arguments) { Remove-Item -LiteralPath $alt }
    "Verknüpfung angelegt: $(Join-Path $o 'Real Life Menu.lnk')"
}
