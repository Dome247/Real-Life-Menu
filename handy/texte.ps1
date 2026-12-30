# Alle deutschen Texte, die in der Handy-App stehen: L('…') und die festen Namen.
function Get-HandyTexte {
    $quelltext = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'web\app.js'))
    @([regex]::Matches($quelltext, "\bL\('([^']+)'") | ForEach-Object { $_.Groups[1].Value }) + 'Besondere Orte', 'Besondere Personen', 'Orte', 'Personen', 'Allgemein', 'Dinge', 'Wo', 'Wer', 'Person:', 'Ort:', 'Bis {0}', 'Geburtstag von {0}' | Sort-Object -Unique -CaseSensitive
}
