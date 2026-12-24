; Inno Setup script for Paws SOS (User App)
; Chay truoc: .\scripts\build_apps.ps1 -Target windows-user
; Sau do mo file nay bang Inno Setup Compiler va bam Compile -> dist\installers\PawsSOS-User-Setup.exe

[Setup]
AppId={{8F9E4A12-1B2C-4D5E-9F60-112233445566}
AppName=Paws SOS
AppVersion=0.1.0
AppPublisher=Paws SOS Team
DefaultDirName={autopf}\Paws SOS
DefaultGroupName=Paws SOS
OutputDir=..\dist\installers
OutputBaseFilename=PawsSOS-User-Setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64compatible
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "Tao bieu tuong ngoai Desktop"; GroupDescription: "Tuy chon:"

[Files]
Source: "..\dist\windows\PawsSOS-User\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Paws SOS"; Filename: "{app}\PawsSOS.exe"
Name: "{autodesktop}\Paws SOS"; Filename: "{app}\PawsSOS.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\PawsSOS.exe"; Description: "Mo Paws SOS ngay"; Flags: nowait postinstall skipifsilent
