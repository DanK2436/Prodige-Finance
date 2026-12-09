; Script Inno Setup 6 — Installateur professionnel Prodige Finance Admin (Windows 64-bit)
#ifndef MyAppVersion
  #define MyAppVersion "1.0.0"
#endif

[Setup]
AppId={{A12C4567-89AB-4CDE-8123-456789ABCDEF}
AppName=Prodige Finance Admin
AppVersion={#MyAppVersion}
AppVerName=Prodige Finance Admin {#MyAppVersion}
AppPublisher=Prodige Finance
DefaultDirName={autopf}\Prodige Finance Admin
DefaultGroupName=Prodige Finance Admin
AllowNoIcons=yes
OutputDir=..\..\dist\admin\windows
OutputBaseFilename=ProdigeFinance-Admin-Setup
SetupIconFile=..\icons\admin_icon.ico
UninstallDisplayIcon={app}\prodige_finance_admin.exe
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "french"; MessagesFile: "compiler:Languages\French.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\..\prodige_finance_admin\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Prodige Finance Admin"; Filename: "{app}\prodige_finance_admin.exe"
Name: "{group}\Désinstaller Prodige Finance Admin"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Prodige Finance Admin"; Filename: "{app}\prodige_finance_admin.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\prodige_finance_admin.exe"; Description: "{cm:LaunchProgram,Prodige Finance Admin}"; Flags: nowait postinstall skipifsilent
