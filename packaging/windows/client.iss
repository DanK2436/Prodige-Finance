; Script Inno Setup 6 — Installateur professionnel Prodige Finance (Client Windows 64-bit)
#ifndef MyAppVersion
  #define MyAppVersion "1.0.0"
#endif

[Setup]
AppId={{8E9B7A21-4F3C-4E81-9F1A-2B3C4D5E6F01}
AppName=Prodige Finance
AppVersion={#MyAppVersion}
AppVerName=Prodige Finance {#MyAppVersion}
AppPublisher=Prodige Finance
AppPublisherURL=https://prodigefinance.cd
DefaultDirName={autopf}\Prodige Finance
DefaultGroupName=Prodige Finance
AllowNoIcons=yes
OutputDir=..\..\dist\client\windows
OutputBaseFilename=ProdigeFinance-Client-Setup
SetupIconFile=..\icons\app_icon.ico
UninstallDisplayIcon={app}\prodige_finance_app.exe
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
Source: "..\..\prodige_finance_app\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Prodige Finance"; Filename: "{app}\prodige_finance_app.exe"
Name: "{group}\Désinstaller Prodige Finance"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Prodige Finance"; Filename: "{app}\prodige_finance_app.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\prodige_finance_app.exe"; Description: "{cm:LaunchProgram,Prodige Finance}"; Flags: nowait postinstall skipifsilent
