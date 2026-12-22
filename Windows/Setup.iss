[Setup]
AppId=AIUsageMonitor.Windows
AppName=AI Usage
AppVersion={#AppVersion}
AppPublisher=s1mba121
AppPublisherURL=https://github.com/s1mba121/AIUsageMonitor
DefaultDirName={localappdata}\Programs\AI Usage
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
DisableDirPage=yes
WizardStyle=modern
MinVersion=10.0.22000
ArchitecturesAllowed={#Architecture}
ArchitecturesInstallIn64BitMode={#Architecture}
SetupIconFile=AIUsage.Windows\AIUsage.ico
UninstallDisplayIcon={app}\AIUsage.exe
Compression=lzma2
SolidCompression=yes
OutputDir=artifacts
OutputBaseFilename=AI-Usage-{#AppVersion}-{#Runtime}-Setup
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#PayloadDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{userprograms}\AI Usage"; Filename: "{app}\AIUsage.exe"
Name: "{userdesktop}\AI Usage"; Filename: "{app}\AIUsage.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\AIUsage.exe"; Description: "{cm:LaunchProgram,AI Usage}"; Flags: nowait postinstall skipifsilent
Filename: "{app}\AIUsage.exe"; Flags: nowait; Check: ShouldRestart

[Code]
function ShouldRestart(): Boolean;
begin
  Result := ExpandConstant('{param:RESTARTAPP|0}') = '1';
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Value: String;
  Key: String;
begin
  if CurUninstallStep = usPostUninstall then begin
    Key := 'Software\Microsoft\Windows\CurrentVersion\Run';
    if RegQueryStringValue(HKCU, Key, 'AI Usage', Value) then
      if CompareText(Value, ExpandConstant('"{app}\AIUsage.exe" --background')) = 0 then
        RegDeleteValue(HKCU, Key, 'AI Usage');
  end;
end;
