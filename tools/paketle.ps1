# Kurulum dosyası: IsGunlugu-<sürüm>-setup.exe (Inno Setup). Derleme yapmaz: verilen exe'yi paketler.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\paketle.ps1 -Surum 0.9.2 -Exe publish\IsGunlugu.exe -Cikis publish\github\v0.9.2
# tools\yayinla.ps1 -Yayin/-GitHub sonunda çağırır; GitHub'a göndermez.
param(
    [Parameter(Mandatory)][string]$Surum,
    [Parameter(Mandatory)][string]$Exe,
    [Parameter(Mandatory)][string]$Cikis,
    [string]$Kok = ''
)
$ErrorActionPreference = 'Stop'
if (-not $Kok) { $Kok = Split-Path $PSScriptRoot }
if ($Surum -notmatch '^\d+\.\d+\.\d+$') { throw "Sürüm üç parçalı olmalı (0.9.2): $Surum" }
if (-not (Test-Path -LiteralPath $Exe)) { throw "Paketlenecek exe yok: $Exe" }
$iscc = @(
    (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'),
    (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe'),
    (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe')
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { throw 'Inno Setup (ISCC.exe) kurulu değil. winget install JRSoftware.InnoSetup' }
New-Item -ItemType Directory -Force $Cikis | Out-Null
$exeFull = (Resolve-Path -LiteralPath $Exe).Path
& $iscc "/DAppVer=$Surum" "/DSrc=$Kok" "/DExe=$exeFull" "/O$Cikis" /Qp (Join-Path $Kok 'installer\IsGunlugu.iss') | Out-Host
if ($LASTEXITCODE) { throw "Inno Setup derlemesi başarısız (çıkış $LASTEXITCODE)" }
$setup = Join-Path $Cikis "IsGunlugu-$Surum-setup.exe"
if (-not (Test-Path $setup)) { throw "Kurulum dosyası oluşmadı: $setup" }
"setup: $setup"
