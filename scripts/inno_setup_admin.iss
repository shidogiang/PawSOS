; Inno Setup script for Paws SOS Admin (Admin Portal)
; Chay truoc: .\scripts\build_apps.ps1 -Target windows-admin
; Sau do mo file nay bang Inno Setup Compiler va bam Compile -> dist\installers\PawsSOS-Admin-Setup.exe

[Setup]
AppId={{7A6B5C4D-3E2F-41A0-8B9C-AABBCCDDEEFF}
AppName=Paws SOS Admin
AppVersion=0.1.0
AppPublisher=Paws SOS Team
DefaultDirName={autopf}\Paws SOS Admin
DefaultGroupName=Paws SOS Admin
OutputDir=..\dist\installers
OutputBaseFilename=PawsSOS-Admin-Setup
SetupIconFile=..\windows\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
ArchitecturesInstallIn64BitMode=x64compatible
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "Tao bieu tuong ngoai Desktop"; GroupDescription: "Tuy chon:"

[Files]
Source: "..\dist\windows\PawsSOS-Admin\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Paws SOS Admin"; Filename: "{app}\PawsSOS_Admin.exe"
Name: "{autodesktop}\Paws SOS Admin"; Filename: "{app}\PawsSOS_Admin.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\PawsSOS_Admin.exe"; Description: "Mo Paws SOS Admin ngay"; Flags: nowait postinstall skipifsilent
