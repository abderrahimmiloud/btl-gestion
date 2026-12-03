; Installateur Windows de BTL Gestion (Inno Setup 6)
; Construit automatiquement par GitHub Actions.

[Setup]
AppId={{F5E43811-1532-4F6C-99AB-66F30C389FFA}
AppName=BTL Gestion
AppVersion=1.0.0
AppPublisher=BTL Training Center
DefaultDirName={autopf}\BTL Gestion
DefaultGroupName=BTL Gestion
DisableProgramGroupPage=yes
OutputDir=..\dist
OutputBaseFilename=BTL-Gestion-Setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\btl_gestion.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "french"; MessagesFile: "compiler:Languages\French.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\BTL Gestion"; Filename: "{app}\btl_gestion.exe"
Name: "{autodesktop}\BTL Gestion"; Filename: "{app}\btl_gestion.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\btl_gestion.exe"; Description: "{cm:LaunchProgram,BTL Gestion}"; Flags: nowait postinstall skipifsilent
