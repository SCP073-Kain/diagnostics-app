#define AppName "Диагностика приёмки"
#define AppVersion "2.4.5-beta.2"
#define AppExeName "phone_intake_flutter.exe"

[Setup]
AppId={{A7E5C3D1-4F2B-4C8E-9A10-2B4C6D8E0F12}}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=SCP073-Kain
DefaultDirName={localappdata}\Programs\DiagnosticsApp
DefaultGroupName=Диагностика приёмки
UninstallDisplayIcon={app}\{#AppExeName}
OutputDir=..\..\dist\windows-fix
OutputBaseFilename=diagnostics-2.4.5-beta.2-windows-x86_64-setup
Compression=lzma2/max
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
CloseApplications=force
RestartApplications=no
UsePreviousAppDir=yes
UsePreviousGroup=yes
UsePreviousTasks=yes
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\..\dist\win-stage\diagnostics-app\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExeName}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; Tasks: desktopicon
