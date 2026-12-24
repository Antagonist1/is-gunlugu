; İş Günlüğü kurulum dosyası (Inno Setup 6). Elle derlenmez; tools\paketle.ps1 ISCC'yi bu dosyayla çağırır:
;   ISCC /DAppVer=0.9.2 /DExe=<IsGunlugu.exe yolu> /DSrc=<proje kökü> /O<çıktı klasörü> installer\IsGunlugu.iss
; AppId bir kez üretildi ve DEĞİŞMEZ: değişirse Windows eski kurulumu ayrı program sanır.
; Kurulum kullanıcıya özel (yönetici istemez): program kendi exe'sini değiştirerek güncellenir, Program Files'ta bu yazılamazdı.
#ifndef AppVer
  #error AppVer verilmedi (/DAppVer=0.9.2)
#endif
#ifndef Src
  #define Src ".."
#endif
#ifndef Exe
  #define Exe Src + "\publish\IsGunlugu.exe"
#endif

[Setup]
AppId={{7B3E2A64-5D1F-4C8A-9E07-2F6A81C4B953}
AppName=İş Günlüğü
AppVersion={#AppVer}
AppVerName=İş Günlüğü {#AppVer}
AppPublisher=antagonist.g
AppPublisherURL=https://github.com/Antagonist1/is-gunlugu
AppSupportURL=https://github.com/Antagonist1/is-gunlugu/issues
AppUpdatesURL=https://github.com/Antagonist1/is-gunlugu/releases
AppCopyright=© 2026 antagonist.g
VersionInfoVersion={#AppVer}.0
VersionInfoCompany=antagonist.g
VersionInfoDescription=İş Günlüğü kurulumu
DefaultDirName={autopf}\IsGunlugu
DefaultGroupName=İş Günlüğü
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesInstallIn64BitMode=x64compatible
SetupIconFile={#Src}\src\IsGunlugu\app.ico
UninstallDisplayIcon={app}\IsGunlugu.exe
LicenseFile={#Src}\LICENSE
OutputBaseFilename=IsGunlugu-{#AppVer}-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
; Program açıkken kurma ve kaldırma uyarır (programın tek kopya kilidi)
AppMutex=IsGunlugu-tek-kopya

[Languages]
Name: "turkish"; MessagesFile: "compiler:Languages\Turkish.isl"

[CustomMessages]
turkish.DesktopIcon=Masaüstü kısayolu oluştur
turkish.LaunchApp=İş Günlüğü'nü başlat
turkish.KeepSettings=Ayarların ve günlük yedeklerin silinsin mi?%n%nNotların kendi klasöründe durur, bu işlem onlara dokunmaz. Hayır dersen ayarlar saklanır; İş Günlüğü'nü yeniden kurunca yerinde bulursun.

[Tasks]
Name: "desktopicon"; Description: "{cm:DesktopIcon}"; Flags: unchecked

[Files]
Source: "{#Exe}"; DestDir: "{app}"; DestName: "IsGunlugu.exe"; Flags: ignoreversion
Source: "{#Src}\LICENSE"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\İş Günlüğü"; Filename: "{app}\IsGunlugu.exe"
Name: "{autodesktop}\İş Günlüğü"; Filename: "{app}\IsGunlugu.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\IsGunlugu.exe"; Description: "{cm:LaunchApp}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
; Otomatik güncelleme exe'nin yanında .eski ve .yeni artıkları bırakabilir
Type: filesandordirs; Name: "{app}"

[Code]
// Ayar klasörünü silmek sorulur; varsayılan cevap Hayır. Sessiz kaldırmada hiç sorulmaz, ayarlar kalır.
// Windows ile başlat kaydı yalnız kurulu exe'yi gösteriyorsa silinir (başka yerdeki exe'ye ait kayda dokunulmaz).
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  RunValue: String;
begin
  if CurUninstallStep = usPostUninstall then
  begin
    if RegQueryStringValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Run', 'IsGunlugu', RunValue) then
      if Pos(Lowercase(ExpandConstant('{app}')), Lowercase(RunValue)) > 0 then
        RegDeleteValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Run', 'IsGunlugu');
    if not UninstallSilent then
      if MsgBox(ExpandConstant('{cm:KeepSettings}'), mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
        DelTree(ExpandConstant('{userappdata}\IsGunlugu'), True, True, True);
  end;
end;
