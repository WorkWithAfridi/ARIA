; Stillwave for Windows installer (docs/WINDOWS.md section 8).
; Built by tool/build_windows.ps1 -Installer, which passes:
;   /DAppVersion=1.0.0 /DSourceDir=<Release folder> /DOutputDir=<folder>
#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir "..\build\installer"
#endif

[Setup]
; Never change AppId: it is how upgrades find the installed copy.
AppId={{6B3D5D5E-6D0C-4D27-9B63-5E0B1C8E2A41}
AppName=Stillwave
AppVersion={#AppVersion}
AppVerName=Stillwave {#AppVersion}
AppPublisher=WorkWithAfridi
AppPublisherURL=https://github.com/WorkWithAfridi
DefaultDirName={autopf}\Stillwave
DefaultGroupName=Stillwave
UninstallDisplayIcon={app}\stillwave.exe
UninstallDisplayName=Stillwave
OutputDir={#OutputDir}
OutputBaseFilename=Stillwave-{#AppVersion}-windows-x64-setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
Compression=lzma2/ultra64
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; Per-user by default (no admin prompt); the dialog offers all users.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
WizardStyle=modern
DisableProgramGroupPage=yes
; The running app holds a mutex (windows/runner/main.cpp); ask to close it.
AppMutex=Local\com.workwithafridi.stillwave
CloseApplications=yes
RestartApplications=no
MinVersion=10.0.17763

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Stillwave"; Filename: "{app}\stillwave.exe"
Name: "{autodesktop}\Stillwave"; Filename: "{app}\stillwave.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\stillwave.exe"; Description: "Start Stillwave"; Flags: nowait postinstall skipifsilent
; In-app updates run the setup with /SILENT /RELAUNCH=1 (docs/UPDATES.md): the
; progress window shows, then Stillwave starts again.
Filename: "{app}\stillwave.exe"; Description: "Start Stillwave"; Flags: nowait postinstall; Check: ShouldRelaunch

[UninstallDelete]
; Settings, library and downloads stay; only caches that can be rebuilt go.
Type: filesandordirs; Name: "{localappdata}\Stillwave\core\cache"

[Code]
// True for the silent update started from inside Stillwave (/RELAUNCH=1).
function ShouldRelaunch: Boolean;
begin
  Result := ExpandConstant('{param:RELAUNCH|0}') = '1';
end;
