; Installateur Windows (Inno Setup 6) — construit par GitHub Actions.
; Valeurs passées par /D… ; valeurs par défaut = BTL Gestion.

#ifndef AppName
  #define AppName "BTL Gestion"
#endif
#ifndef ExeName
  #define ExeName "btl_gestion.exe"
#endif
#ifndef Publisher
  #define Publisher "BTL Training Center"
#endif
#ifndef SrcDir
  #define SrcDir "..\build\windows\x64\runner\Release"
#endif
#ifndef IconFile
  #define IconFile "..\windows\runner\resources\app_icon.ico"
#endif
#ifndef OutName
  #define OutName "BTL-Gestion-Setup"
#endif
#ifndef AppGuid
  #define AppGuid "F5E43811-1532-4F6C-99AB-66F30C389FFA"
#endif

[Setup]
AppId={{{#AppGuid}}
AppName={#AppName}
AppVersion=1.0.0
AppPublisher={#Publisher}
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
OutputDir=..\dist
OutputBaseFilename={#OutName}
SetupIconFile={#IconFile}
UninstallDisplayIcon={app}\{#ExeName}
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
Source: "{#SrcDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#ExeName}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#ExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#ExeName}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent
