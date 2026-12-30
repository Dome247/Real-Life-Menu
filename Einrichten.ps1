# Legt eine Verknüpfung zur Questleiste auf dem Desktop an, mit -Autostart auch für den Start bei der Anmeldung.
param([switch]$Autostart, [string]$Ziel = [Environment]::GetFolderPath('Desktop'))
$ErrorActionPreference = 'Stop'
$ordner = @($Ziel)
if ($Autostart) { $ordner += [Environment]::GetFolderPath('Startup') }
$shell = New-Object -ComObject WScript.Shell
foreach ($o in $ordner) {
    $v = $shell.CreateShortcut((Join-Path $o 'Questleiste.lnk'))
    $v.TargetPath = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $v.Arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$PSScriptRoot\Questleiste.ps1`""
    $v.WorkingDirectory = $PSScriptRoot
    $v.WindowStyle = 7
    $v.IconLocation = "$env:SystemRoot\System32\shell32.dll,43"
    $v.Description = 'Questleiste öffnen'
    $v.Save()
    "Verknüpfung angelegt: $(Join-Path $o 'Questleiste.lnk')"
}
