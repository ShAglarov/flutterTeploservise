[Setup]
AppName=Pulse
AppVersion=5.1.202
DefaultDirName={autopf}\Pulse
DefaultGroupName=Pulse
OutputDir=installer
OutputBaseFilename=Pulse_Installer
SetupIconFile=windows\runner\resources\app_icon.ico
Compression=lzma2
SolidCompression=yes
PrivilegesRequired=lowest
SetupMutex=PulseUpdate_3AF9328A

[Files]
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Pulse"; Filename: "{app}\Pulse.exe"; AppUserModelID: "ShAglarov.Pulse.Desktop"
Name: "{autodesktop}\Pulse"; Filename: "{app}\Pulse.exe"; AppUserModelID: "ShAglarov.Pulse.Desktop"; Tasks: desktopicon

[Registry]
; Register the unpackaged notifier for this user before launching Pulse.
; Do not change the user's notification preferences or the Store identity.
Root: HKCU64; Subkey: "Software\Classes\AppUserModelId\ShAglarov.Pulse.Desktop"; ValueType: string; ValueName: "DisplayName"; ValueData: "Pulse"; Flags: uninsdeletevalue uninsdeletekeyifempty; Check: IsWin64
Root: HKCU64; Subkey: "Software\Classes\AppUserModelId\ShAglarov.Pulse.Desktop"; ValueType: string; ValueName: "IconUri"; ValueData: "{app}\data\flutter_assets\assets\icon\app_icon.png"; Flags: uninsdeletevalue uninsdeletekeyifempty; Check: IsWin64

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop icon"; GroupDescription: "Additional icons:"; Flags: unchecked

[Run]
Filename: "{app}\Pulse.exe"; Description: "Launch Pulse"; Flags: nowait postinstall skipifsilent
Filename: "{app}\Pulse.exe"; Flags: nowait skipifnotsilent; Check: IsPulseUpdate

[Code]
function IsPulseUpdate: Boolean;
begin
  Result := ExpandConstant('{param:PulseUpdate|0}') = '1';
end;
