# Ekran yoklaması: gerçek MainWindow'u geçici klasörde açar, bugünün sayfasını, Ayarlar > Yardım'ı ve sürüm notlarından
# geri dönüşü görüntüler. Gerçek notlara/ayarlara dokunmaz. Çıktı: %TEMP%\ekran-bak-*\*.png ve konsolda ölçüm satırları.
#   powershell -STA -NoProfile -ExecutionPolicy Bypass -File tests\Gorunum\ekran-bak.ps1 [-Tema Light]
param([string]$Tema = 'Dark')
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$root = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('ekran-bak-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $tmp | Out-Null
$bin = Join-Path $tmp 'bin'
dotnet build (Join-Path $root 'src\IsGunlugu\IsGunlugu.csproj') -c Release -o $bin -v q -nologo | Out-Null
if ($LASTEXITCODE) { throw 'Derleme başarısız.' }

$today = [DateTime]::Today; $old = $today.AddDays(-14); $up = [char]::ConvertFromUtf32(0x1F44D); $al = [char]::ConvertFromUtf32(0x1F6A8)
$inv = [Globalization.CultureInfo]::InvariantCulture  # tarih ayracı kültüre göre değişmesin
$d = $today.ToString('dd/MM/yyyy', $inv); $o = $old.ToString('dd/MM/yyyy', $inv); $td = $today.ToString('dd/MM', $inv)
$text = "----$d`r`n${al}Açık iş bir`r`n${al}Açık iş iki`r`n${up}[Done $td]Bugün biten iş`r`n`r`n" +
  "----$o`r`n${al}Eski günde duran iş`r`n`t${up}[Done $td]bugün biten alt iş`r`n`t${al}açık alt iş`r`n${up}[Done $td]Eski günden bugün biten`r`n`r`n"
$file = Join-Path $tmp 'not.txt'
[IO.File]::WriteAllText($file, $text, (New-Object Text.UTF8Encoding $false))

Add-Type -AssemblyName PresentationFramework, WindowsBase, PresentationCore
$asm = [Reflection.Assembly]::LoadFrom((Join-Path $bin 'IsGunlugu.exe'))
$bf = [Reflection.BindingFlags]'NonPublic,Public,Static,Instance'
$st = $asm.GetType('IsGunlugu.Settings')
$st.GetField('Directory', $bf).SetValue($null, $tmp)
$st.GetField('FilePath', $bf).SetValue($null, (Join-Path $tmp 'settings.json'))
$asm.GetType('IsGunlugu.DpapiTokenStore').GetField('FilePath', $bf).SetValue($null, (Join-Path $tmp 'google.bin'))
$vmT = $asm.GetType('IsGunlugu.MainViewModel')
$vmT.GetField('BackupDirectory', $bf).SetValue($null, (Join-Path $tmp 'yedekler'))
$vmT.GetField('DefaultNotesFolder', $bf).SetValue($null, (Join-Path $tmp 'notes'))

$app = New-Object System.Windows.Application
$app.ShutdownMode = 'OnExplicitShutdown'
foreach ($u in "Themes/$Tema.xaml", 'Themes/Styles.xaml') {
  $app.Resources.MergedDictionaries.Add([System.Windows.Application]::LoadComponent([Uri]::new("/IsGunlugu;component/$u", [UriKind]::Relative)))
}
$disp = [System.Windows.Threading.Dispatcher]::CurrentDispatcher
function Settle { $disp.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::ContextIdle) }
$paths = New-Object 'System.Collections.Generic.List[string]'; $paths.Add($file)
$vm = $vmT.GetConstructors()[0].Invoke(@([System.Collections.Generic.IList[string]]$paths, $null))
$win = [Activator]::CreateInstance($asm.GetType('IsGunlugu.MainWindow'), @($vm))
$win.Width = 1100; $win.Height = 760
$win.Show(); Settle
function Shot($name) {
  Settle
  $b = New-Object Windows.Media.Imaging.RenderTargetBitmap([int]$win.ActualWidth, [int]$win.ActualHeight, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
  $b.Render($win)
  $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($b))
  $fs = [IO.File]::Create((Join-Path $tmp "$name.png")); $enc.Save($fs); $fs.Close()
}
function Prop($n) { $vm.GetType().GetProperty($n).GetValue($vm) }
function Cmd($n) { (Prop $n).Execute($null) }
$fail = 0
function Check($ok, $what) { if (-not $ok) { $script:fail++ }; "{0}  {1}" -f $(if ($ok) { 'tamam' } else { 'KALDI' }), $what }

# 1. Bugün: açık işler üstte, biten ve başka günden biten işler tek katlamada.
Shot '1-bugun-kapali'
Check ((Prop 'ShowEchoRows') -eq $false) 'katlama kapalıyken başka günden biten satırlar gizli'
$fold = @($vm.Groups | Where-Object { $_.IsDoneFold })
Check ($fold.Count -eq 1) 'tek "bitti" katlaması var'
if ($fold.Count) { "   başlık: " + $fold[0].Title; $fold[0].OpenCommand.Execute($null); Settle; Shot '2-bugun-acik'; Check ((Prop 'ShowEchoRows') -eq $true) 'katlama açılınca başka günden biten satırlar görünür' }

# 2. Ayarlar > Yardım > Sürüm notları > geri.
Cmd 'ToggleSettingsCommand'; Settle
$win.FindName('SettingsTabHelp').IsChecked = $true; Shot '3-yardim'
Cmd 'ShowReleaseNotesCommand'; Settle; Shot '4-surum-notlari'
Check ((Prop 'IsSettingsOpen') -eq $false -and (Prop 'IsReleaseNotesOpen') -eq $true -and (Prop 'HasSettingsToReturn') -eq $true) 'sürüm notları açık, geri oku var'
Cmd 'CloseReleaseNotesCommand'; Settle; Shot '5-geri'
Check ((Prop 'IsSettingsOpen') -eq $true -and $win.FindName('SettingsTabHelp').IsChecked) 'kapanınca Ayarlar Yardım sekmesinde geri geldi'
Cmd 'OpenUserGuideCommand'; Settle
Check ((Prop 'IsUserGuideOpen') -eq $true -and (Prop 'HasSettingsToReturn') -eq $true) 'kılavuz açık, geri oku var'
Cmd 'CloseUserGuideCommand'; Settle
Check ((Prop 'IsSettingsOpen') -eq $true -and $win.FindName('SettingsTabHelp').IsChecked) 'kılavuzdan Ayarlar Yardım sekmesine dönüldü'
$vm.OpenHelpFromSettings(); Settle
Check ((Prop 'IsHelpOpen') -eq $true -and (Prop 'HasSettingsToReturn') -eq $true) 'kısayollar açık, geri oku var'
$vm.IsHelpOpen = $false; Settle
Check ((Prop 'IsSettingsOpen') -eq $true -and $win.FindName('SettingsTabHelp').IsChecked) 'kısayollardan Ayarlar Yardım sekmesine dönüldü'
Cmd 'ToggleSettingsCommand'; Settle
Check ((Prop 'HasSettingsToReturn') -eq $false) 'Ayarlar kapatılınca geri oku kalmaz'
# 3. Yeni sürüm şeridi: bulunmuş gibi kurulur (ağa gitmez).
$infoT = $asm.GetType('IsGunlugu.Core.UpdateInfo')
$vmType = $vm.GetType()
$vmType.GetField('_update', $bf).SetValue($vm, [Activator]::CreateInstance($infoT, @([Version]'0.9.2.0', 'https://example.test/x.exe', $null, 'https://example.test')))
$stateT = $vmType.GetNestedType('UpdateState', $bf)
$vmType.GetField('_updateState', $bf).SetValue($vm, [Enum]::Parse($stateT, 'Found'))
$vmType.GetMethod('NotifyUpdate', $bf).Invoke($vm, @()); Settle; Shot '6-yeni-surum'
Check ((Prop 'ShowUpdateBanner') -eq $true -and (Prop 'UpdateBannerTitle') -eq 'Yeni sürüm: 0.9.2' -and (Prop 'CanUpdateNow')) 'yeni sürüm şeridi görünür, düğme açık'
(Prop 'DismissUpdateCommand').Execute($null); Settle
Check ((Prop 'ShowUpdateBanner') -eq $false) '"Sonra" şeridi kapatır'
"Görüntüler: $tmp"
if ($fail) { "KALDI: $fail"; exit 1 } else { 'Hepsi tamam.' }
