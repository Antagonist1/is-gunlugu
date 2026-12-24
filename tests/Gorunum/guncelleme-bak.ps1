# Güncelleme yoklaması: GitHub'daki gerçek sürümü sorar, indirir, hash'i doğrular ve exe'yi değiştirir; ama yalnız geçici
# klasördeki bir KOPYAYI. Gerçek programa dokunmaz. Ağ gerekir.
#   powershell -STA -NoProfile -ExecutionPolicy Bypass -File tests\Gorunum\guncelleme-bak.ps1
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('guncelleme-bak-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $tmp | Out-Null
dotnet build (Join-Path $root 'src\IsGunlugu\IsGunlugu.csproj') -c Release -o (Join-Path $tmp 'bin') -v q -nologo | Out-Null
if ($LASTEXITCODE) { throw 'Derleme başarısız.' }
$copy = Join-Path $tmp 'kopya\IsGunlugu.exe'
New-Item -ItemType Directory (Split-Path $copy) | Out-Null
Copy-Item (Join-Path $tmp 'bin\IsGunlugu.exe') $copy
$before = (Get-FileHash $copy -Algorithm SHA256).Hash.ToLower()

Add-Type -AssemblyName PresentationFramework, WindowsBase, PresentationCore, System.Net.Http
$asm = [Reflection.Assembly]::LoadFrom($copy)
$svc = $asm.GetType('IsGunlugu.UpdateService')
$svc.GetProperty('ExePath').SetValue($null, $copy)
$fail = 0
function Check($ok, $what) { if (-not $ok) { $script:fail++ }; "{0}  {1}" -f $(if ($ok) { 'tamam' } else { 'KALDI' }), $what }

# Eski sürümmüş gibi sor: en yeni yayın dönmeli.
$info = $svc.GetMethod('FindAsync').Invoke($null, @([Version]'0.0.1.0')).GetAwaiter().GetResult()
Check ($null -ne $info) 'GitHub en yeni sürümü buldu'
"   sürüm: " + $info.Text + "  hash: " + $info.Sha256
# Çok yeni sürümmüş gibi sor: güncelleme çıkmamalı.
$none = $svc.GetMethod('FindAsync').Invoke($null, @([Version]'99.0.0.0')).GetAwaiter().GetResult()
Check ($null -eq $none) 'çok yeni sürümde güncelleme önerilmedi'

$svc.GetMethod('DownloadAsync').Invoke($null, @($info)).GetAwaiter().GetResult()
Check (Test-Path "$copy.yeni") 'indirilen dosya .yeni olarak yazıldı'
Check ((Get-FileHash $copy -Algorithm SHA256).Hash.ToLower() -eq $before) 'indirme çalışan exe''ye dokunmadı'
$svc.GetMethod('Swap').Invoke($null, @())
$after = (Get-FileHash $copy -Algorithm SHA256).Hash.ToLower()
Check ($after -eq $info.Sha256) 'exe indirilen sürümle değişti (hash GitHub''ınkiyle aynı)'
Check ((Get-FileHash "$copy.eski" -Algorithm SHA256).Hash.ToLower() -eq $before) 'eski exe .eski olarak duruyor'
Check (-not (Test-Path "$copy.yeni")) '.yeni kalmadı'
# .eski burada silinemez: bu süreç onu (eski exe'yi) yüklemiş durumda. Gerçekte eski süreç kapanmıştır; .yeni artığıyla denenir.
Set-Content "$copy.yeni" 'artık'
$svc.GetMethod('CleanUp').Invoke($null, @())
Check (-not (Test-Path "$copy.yeni")) 'CleanUp artık .yeni dosyasını sildi'
if ($fail) { "KALDI: $fail"; exit 1 } else { 'Hepsi tamam.' }
