<#
  Developer ID Application certificate for the Mac desktop app (6 Dec 2026). Run on Windows, no Mac needed.

    .\desktop\build\mac-cert.ps1 -Step csr    # 1. makes a private key + CSR in $HOME\mac-signing (key never leaves this PC)
        -> developer.apple.com > Certificates > + > Developer ID Application (G2 Sub-CA) > upload mac-signing\developerid.csr
        -> Download the .cer into $HOME\mac-signing
    .\desktop\build\mac-cert.ps1 -Step p12    # 2. joins key + .cer into a password-protected .p12 and walks you through
                                              #    the two GitHub secrets (clipboard, nothing printed)

  GitHub secrets (AEMSYSTEMSUK/aem-softphone > Settings > Secrets and variables > Actions):
    MAC_CERT_P12_B64   MAC_CERT_PASSWORD
  Afterwards keep developerid.p12 + its password in Keeper and delete the mac-signing folder.
#>
param([Parameter(Mandatory)][ValidateSet('csr', 'p12')][string]$Step)
$ErrorActionPreference = 'Stop'
$dir = Join-Path $HOME 'mac-signing'
$openssl = @('C:\Program Files\Git\usr\bin\openssl.exe', 'C:\Program Files\Git\mingw64\bin\openssl.exe') | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $openssl) { $openssl = (Get-Command openssl -ErrorAction SilentlyContinue).Source }
if (-not $openssl) { throw 'openssl not found (it comes with Git for Windows)' }
New-Item -ItemType Directory -Force $dir | Out-Null
$key = Join-Path $dir 'developerid.key'; $csr = Join-Path $dir 'developerid.csr'

if ($Step -eq 'csr') {
  if (Test-Path $key) { throw "$key already exists - delete the mac-signing folder first if you really want a new one" }
  & $openssl req -new -newkey rsa:2048 -nodes -keyout $key -out $csr -subj '/CN=AEM SYSTEMS (YORKSHIRE) LTD/C=GB'
  if ($LASTEXITCODE) { throw 'openssl req failed' }
  Write-Host "CSR ready: $csr" -ForegroundColor Green
  Write-Host 'Upload it at developer.apple.com > Certificates > + > Developer ID Application, then save the .cer into this folder.'
  return
}

$cer = Get-ChildItem $dir -Filter '*.cer' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (-not $cer) { $cer = Get-ChildItem (Join-Path $HOME 'Downloads') -Filter 'developerID_application*.cer' | Sort-Object LastWriteTime -Descending | Select-Object -First 1 }
if (-not $cer) { throw "No .cer found in $dir or Downloads - download it from developer.apple.com first" }
if (-not (Test-Path $key)) { throw "$key is missing - the .cer only works with the key made by -Step csr on this PC" }
$pem = Join-Path $dir 'developerid.pem'; $p12 = Join-Path $dir 'developerid.p12'
& $openssl x509 -inform DER -in $cer.FullName -out $pem; if ($LASTEXITCODE) { throw 'could not read the .cer' }
$pw = -join ((48..57) + (65..90) + (97..122) | Get-Random -Count 32 | ForEach-Object { [char]$_ })
# 3DES + SHA1 MAC = the .p12 format macOS's keychain import always accepts. Spelled out instead of -legacy because Git's
# openssl can't load the legacy provider (6 Dec: "unable to load provider legacy"); 3DES is in the default provider.
& $openssl pkcs12 -export -inkey $key -in $pem -out $p12 -name 'Developer ID Application: AEM SYSTEMS (YORKSHIRE) LTD' -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1 -passout "pass:$pw"
if ($LASTEXITCODE) { throw 'openssl pkcs12 failed' }
[Convert]::ToBase64String([IO.File]::ReadAllBytes($p12)) | Set-Clipboard
Write-Host '1/2  Clipboard = MAC_CERT_P12_B64. In GitHub: New repository secret, name MAC_CERT_P12_B64, paste, Add secret.' -ForegroundColor Cyan
Read-Host 'Press Enter when that is saved'
$pw | Set-Clipboard
Write-Host '2/2  Clipboard = MAC_CERT_PASSWORD. New repository secret, name MAC_CERT_PASSWORD, paste, Add secret.' -ForegroundColor Cyan
Write-Host '     Also save the password + developerid.p12 in Keeper (the clipboard still has the password).'
Read-Host 'Press Enter when done (clears the clipboard)'
Set-Clipboard -Value ' '
Write-Host "Done. After Keeper has it: Remove-Item -Recurse '$dir'" -ForegroundColor Green
