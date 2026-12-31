# Baut die Handy-App: handy\Questleiste.apk. Braucht ein JDK 17 und vom Android SDK nur "build-tools" 35 und "platforms" 35.
# Standardmäßig liegen sie in ~\Questleiste-Werkzeuge (Unterordner jdk, sdk_b, sdk_p), jeweils ausgepackt.
param([string]$Werkzeuge = (Join-Path $HOME 'Questleiste-Werkzeuge'), [switch]$NurOberflaeche)
trap { $env:QUEST_KENNWORT = $null; break }
$ErrorActionPreference = 'Stop'; [Console]::OutputEncoding = [Text.Encoding]::UTF8
$app = Split-Path $PSScriptRoot; $u = New-Object Text.UTF8Encoding($false)
$bau = Join-Path $PSScriptRoot 'bau'; $web = Join-Path $bau 'assets\web'
if (Test-Path $bau) { Remove-Item $bau -Recurse -Force }
[void][IO.Directory]::CreateDirectory("$web\symbole"); [void][IO.Directory]::CreateDirectory("$web\saison")

# --- Oberfläche: Texte und Symbole kommen aus den Dateien der PC-App ---
Copy-Item "$PSScriptRoot\web\*" $web; Copy-Item "$app\symbole\*.jpg" "$web\symbole"; Copy-Item "$app\saison\bilder\*.jpg" "$web\saison"
Add-Type -AssemblyName System.Web.Extensions
$js = New-Object Web.Script.Serialization.JavaScriptSerializer; $js.MaxJsonLength = 20MB
# JSON von Hand, der .NET-Schreiber kommt mit Objekten aus PowerShell nicht zurecht.
function J($x) {
    if ($x -is [Collections.IDictionary]) { '{' + (($x.Keys | Sort-Object -CaseSensitive | ForEach-Object { "$(J ([string]$_)):$(J $x[$_])" }) -join ',') + '}' }
    elseif ($x -is [array]) { '[' + (($x | ForEach-Object { J ([string]$_) }) -join ',') + ']' }
    else { $js.Serialize([string]$x) }
}
. (Join-Path $PSScriptRoot 'texte.ps1')
$gebraucht = Get-HandyTexte; $sprachen = @('de'); $und = @{ de = 'und' }; $texte = @{}; $stichworte = @{}; $essen = @{}
foreach ($f in Get-ChildItem "$app\sprachen" -Filter *.json) {
    $d = $js.DeserializeObject([IO.File]::ReadAllText($f.FullName, $u)); $sprachen += $f.BaseName
    $t = New-Object 'System.Collections.Generic.Dictionary[string,object]'; foreach ($k in $gebraucht) { if ($d['texte'].ContainsKey($k)) { $t[$k] = [string]$d['texte'][$k] } }
    $texte[$f.BaseName] = $t; $und[$f.BaseName] = [string]$d['und']; $essen[$f.BaseName] = $d['lebensmittel']
    $s = @{}; foreach ($k in $d['symbole'].Keys) { $s[$k] = @($d['symbole'][$k] | ForEach-Object { $(if ($_[0] -eq '=') { '=' }) + $_.TrimStart('=') }) }; $stichworte[$f.BaseName] = $s
}
$symbole = [IO.File]::ReadAllText("$app\symbole\stichworte.json", $u)
[IO.File]::WriteAllText("$web\texte.js", "const SPRACHEN = $(J $sprachen);`nconst UND = $(J $und);`nconst TEXTE = $(J $texte);`nconst LEBENSMITTEL = $(J $essen);`nconst SYMBOLE = $symbole;`nconst KARTENSTIL = $($js.Serialize([IO.File]::ReadAllText("$app\kartenstil.txt", $u)));`nconst SYMBOLE_SPRACHE = $(J $stichworte);`nfor (const s of Object.values(SYMBOLE_SPRACHE)) for (const n in s) s[n] = s[n].map(w => (w[0] === '=' ? '=' : '') + Logik.suchform(w).trim());`n", $u)
# Texte für das Übernehmen aus Kalender und Kontakten
$q = @{ de = @{ person = 'Person:'; ort = 'Ort:'; bis = 'Bis {0}'; geburtstag = 'Geburtstag von {0}' } }
foreach ($s in $texte.Keys) { $q[$s] = @{ person = $texte[$s]['Person:']; ort = $texte[$s]['Ort:']; bis = $texte[$s]['Bis {0}']; geburtstag = $texte[$s]['Geburtstag von {0}'] } }
[IO.File]::WriteAllText("$web\quellen.json", (J $q), $u)
if ($NurOberflaeche) { "Oberfläche: $web"; return }

# --- App ---
$jdk = (Get-ChildItem "$Werkzeuge\jdk" -Directory | Select-Object -Last 1).FullName; $sdk = (Get-ChildItem "$Werkzeuge\sdk_b" -Directory | Select-Object -Last 1).FullName
$android = (Get-ChildItem "$Werkzeuge\sdk_p\*\android.jar" | Select-Object -Last 1).FullName
if (-not $jdk -or -not $sdk -or -not $android) { throw "Werkzeuge fehlen in $Werkzeuge" }
function Aufruf([string]$programm, [string[]]$werte) {
    $alt = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    $aus = & $programm @werte 2>&1 | ForEach-Object { "$_" }; $code = $LASTEXITCODE; $ErrorActionPreference = $alt
    if ($code) { throw "$(Split-Path $programm -Leaf): $($aus -join "`n")" }
}
Aufruf "$sdk\aapt2.exe" @('compile', '--dir', "$PSScriptRoot\res", '-o', "$bau\res.zip")
Aufruf "$sdk\aapt2.exe" @('link', '-o', "$bau\roh.apk", '-I', $android, '--manifest', "$PSScriptRoot\AndroidManifest.xml", '--java', "$bau\gen", "$bau\res.zip")
$quellen = @(Get-ChildItem "$PSScriptRoot\java", "$bau\gen" -Recurse -Filter *.java | ForEach-Object FullName)
Aufruf "$jdk\bin\javac.exe" (@('-encoding', 'UTF-8', '-source', '11', '-target', '11', '-nowarn', '-classpath', $android, '-d', "$bau\klassen") + $quellen)
$klassen = @(Get-ChildItem "$bau\klassen" -Recurse -Filter *.class | ForEach-Object FullName)
Aufruf "$jdk\bin\java.exe" (@('-cp', "$sdk\lib\d8.jar", 'com.android.tools.r8.D8', '--release', '--min-api', '26', '--lib', $android, '--output', $bau) + $klassen)
# Eigener Schlüssel zum Unterschreiben, bei den persönlichen Daten und nie im Repo. Ohne ihn lässt sich die App am Handy nicht aktualisieren.
$ordner = Join-Path $HOME 'Questleiste-Daten\handy-schluessel'; $speicher = "$ordner\app.p12"; $merk = "$ordner\kennwort.txt"
if (-not (Test-Path $speicher)) {
    [void][IO.Directory]::CreateDirectory($ordner)
    $b = New-Object byte[] 24; $r = [Security.Cryptography.RandomNumberGenerator]::Create(); $r.GetBytes($b); $r.Dispose()
    $env:QUEST_KENNWORT = [BitConverter]::ToString($b).Replace('-', '').ToLower()
    # Verschlüsselt, nur mit diesem Windows-Konto lesbar
    [IO.File]::WriteAllText($merk, (ConvertFrom-SecureString (ConvertTo-SecureString $env:QUEST_KENNWORT -AsPlainText -Force)))
    Aufruf "$jdk\bin\keytool.exe" @('-genkeypair', '-keystore', $speicher, '-storetype', 'PKCS12', '-storepass:env', 'QUEST_KENNWORT', '-alias', 'app', '-keyalg', 'RSA', '-keysize', '3072', '-validity', '10950', '-dname', 'CN=Questleiste')
} else { $env:QUEST_KENNWORT = (New-Object Net.NetworkCredential '', (ConvertTo-SecureString ([IO.File]::ReadAllText($merk)))).Password }
# --- Das Programm für den PC reist mit ---
# So kann ein PC mit älterer Version sich vom Handy die neuere holen, siehe "Neuere Version übernehmen" in Handyapp.ps1.
Add-Type -AssemblyName System.Security
$ausweis = New-Object Security.Cryptography.X509Certificates.X509Certificate2 $speicher, $env:QUEST_KENNWORT, 'EphemeralKeySet'
[IO.File]::WriteAllBytes("$PSScriptRoot\unterschrift.cer", $ausweis.Export('Cert'))
$programm = @(Get-ChildItem $app -Filter *.ps1 -File) + @('.gitignore', 'CLAUDE.md', 'LICENSE', 'README.md', 'sprachbefehl.txt', 'kartenstil.txt', 'zeichen.ico', 'zeichen.png', 'Kartenmaler.cs' | ForEach-Object { Get-Item -LiteralPath "$app\$_" -Force }) +
    @(Get-ChildItem "$app\saison", "$app\sprachen", "$app\symbole", "$PSScriptRoot\java", "$PSScriptRoot\res", "$PSScriptRoot\web" -Recurse -File) + @(Get-ChildItem $PSScriptRoot -File | Where-Object Name -ne 'Questleiste.apk')
$dateien = @(foreach ($f in $programm) {
    $ziel = $f.FullName.Substring($app.Length + 1).Replace('\', '/')
    # Was die Oberfläche ohnehin enthält, steckt nicht doppelt in der App.
    $quelle = if ($ziel -like 'symbole/*.jpg') { "assets/web/$ziel" } elseif ($ziel -like 'saison/bilder/*') { "assets/web/saison/$($f.Name)" } elseif ($ziel -like 'handy/web/*') { "assets/web/$($f.Name)" } else { "assets/pc/$ziel" }
    if ($quelle -like 'assets/pc/*') { $k = "$bau\$($quelle.Replace('/', '\'))"; [void][IO.Directory]::CreateDirectory((Split-Path $k)); [IO.File]::Copy($f.FullName, $k, $true) }
    @{ ziel = $ziel; quelle = $quelle }
})
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$z = [IO.Compression.ZipFile]::Open("$bau\roh.apk", 'Update'); [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, "$bau\classes.dex", 'classes.dex')
# aapt2 legt unter Windows Namen mit \ an, die Android nicht findet. Deshalb kommt die Oberfläche hier dazu.
foreach ($f in Get-ChildItem "$bau\assets" -Recurse -File) { [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, $f.FullName, $f.FullName.Substring($bau.Length + 1).Replace('\', '/')) }
$z.Dispose()
# Jede Datei der App mit Prüfsumme, dazu die Unterschrift. Der PC nimmt nur eine App an, in der alles dazu passt.
# Zum Lesen nur lesend öffnen: Sonst packt .NET beim Schließen alles neu, und Android verlangt resources.arsc ungepackt.
$z = [IO.Compression.ZipFile]::OpenRead("$bau\roh.apk"); $sha = [Security.Cryptography.SHA256]::Create()
$summen = @(foreach ($e in $z.Entries) { $s = $e.Open(); try { @{ name = $e.FullName; summe = [BitConverter]::ToString($sha.ComputeHash($s)).Replace('-', '').ToLower() } } finally { $s.Dispose() } }); $z.Dispose()
$manifest = [IO.File]::ReadAllText("$PSScriptRoot\AndroidManifest.xml")
$liste = $u.GetBytes((ConvertTo-Json @{ nr = [int][regex]::Match($manifest, 'versionCode="(\d+)"').Groups[1].Value; name = [regex]::Match($manifest, 'versionName="([^"]+)"').Groups[1].Value; dateien = $dateien; summen = $summen } -Depth 4 -Compress))
$rsa = [Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($ausweis)
$unterschrift = $rsa.SignData($liste, [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)
$z = [IO.Compression.ZipFile]::Open("$bau\roh.apk", 'Update')
foreach ($x in @(@('liste.json', $liste), @('liste.sig', $unterschrift))) { $s = $z.CreateEntry("assets/pc/$($x[0])").Open(); $s.Write($x[1], 0, $x[1].Length); $s.Dispose() }
$z.Dispose()
$z = [IO.Compression.ZipFile]::OpenRead("$bau\roh.apk"); $namen = @($z.Entries | ForEach-Object FullName); $r = $z.GetEntry('resources.arsc'); $gepackt = $r.CompressedLength -ne $r.Length; $z.Dispose()
if ($gepackt) { throw 'resources.arsc ist gepackt, so installiert Android die App nicht.' }
if ($namen -match '\\' -or 'assets/web/index.html' -cnotin $namen) { throw 'Die Dateinamen in der App stimmen nicht.' }
Aufruf "$sdk\zipalign.exe" @('-f', '4', "$bau\roh.apk", "$bau\fertig.apk")

try { Aufruf "$jdk\bin\java.exe" @('-jar', "$sdk\lib\apksigner.jar", 'sign', '--ks', $speicher, '--ks-key-alias', 'app', '--ks-pass', 'env:QUEST_KENNWORT', '--v1-signing-enabled', 'false', '--v4-signing-enabled', 'false', '--out', "$PSScriptRoot\Questleiste.apk", "$bau\fertig.apk") }
finally { $env:QUEST_KENNWORT = $null }
Aufruf "$jdk\bin\java.exe" @('-jar', "$sdk\lib\apksigner.jar", 'verify', "$PSScriptRoot\Questleiste.apk")
"Fertig: $PSScriptRoot\Questleiste.apk, $([int]((Get-Item "$PSScriptRoot\Questleiste.apk").Length / 1KB)) KB"
