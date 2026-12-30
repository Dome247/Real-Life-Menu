# Legt eine Verknüpfung zur Questleiste auf dem Desktop an, mit -Autostart auch für den Start bei der Anmeldung.
param([switch]$Autostart, [string]$Ziel = [Environment]::GetFolderPath('Desktop'))
$ErrorActionPreference = 'Stop'
$ordner = @($Ziel)
if ($Autostart) { $ordner += [Environment]::GetFolderPath('Startup') }
$shell = New-Object -ComObject WScript.Shell
foreach ($o in $ordner) {
    $v = $shell.CreateShortcut((Join-Path $o 'Questleiste.lnk'))
    # conhost --headless startet PowerShell ganz ohne Konsolenfenster. Direkt gestartet öffnet Windows 11 dafür das Terminal.
    $v.TargetPath = "$env:SystemRoot\System32\conhost.exe"
    $v.Arguments = "--headless `"$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe`" -NoProfile -ExecutionPolicy Bypass -STA -File `"$PSScriptRoot\Questleiste.ps1`""
    $v.WorkingDirectory = $PSScriptRoot
    $v.WindowStyle = 1
    $v.IconLocation = "$env:SystemRoot\System32\shell32.dll,43"
    $v.Description = 'Questleiste öffnen'
    $v.Save()
    "Verknüpfung angelegt: $(Join-Path $o 'Questleiste.lnk')"
}
