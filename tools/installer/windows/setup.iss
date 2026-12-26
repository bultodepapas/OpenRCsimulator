; DT-INS-11..15. Only generated entries from the qualified Windows ZIP enter game.
#include "identity.iss"
#define Product "OpenRC Simulator"
#define Key "Software\OpenRC Simulator\Setup"
[Setup]
AppId=OpenRC.Simulator.Windows.x64
AppName={#Product}
AppVersion={#Tag}
AppPublisher={#Product}
AppPublisherURL=https://github.com/bultodepapas/OpenRCsimulator
AppUpdatesURL=https://github.com/bultodepapas/OpenRCsimulator/releases
VersionInfoVersion={#Numeric}.0
VersionInfoProductTextVersion={#Tag}
SetupArchitecture=x64
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\{#Product}
DisableDirPage=auto
DisableProgramGroupPage=yes
DisableReadyPage=no
UsePreviousTasks=yes
CloseApplications=no
RestartApplications=no
SetupIconFile=openrc.ico
UninstallDisplayIcon={app}\openrc.ico
UninstallDisplayName={#Product}
OutputBaseFilename={#OutputName}
Compression=lzma2/normal
SolidCompression=yes
WizardStyle=modern dynamic

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[CustomMessages]
english.Running=Another OpenRC installation or uninstall is running. Close it and try again.
spanish.Running=Hay otra instalación o desinstalación de OpenRC en curso. Ciérrala y vuelve a intentarlo.
english.Admin=Start Setup normally from your own account without administrator privileges.
spanish.Admin=Abre el instalador desde tu cuenta sin usar permisos de administrador.
english.Busy=Save your flight and close all copies of OpenRC Simulator, then try again.
spanish.Busy=Guarda el vuelo y cierra todas las copias de OpenRC Simulator. Vuelve a intentarlo.
english.Invalid=Choose an empty local folder separate from portable copies and saved data. For a repair, use the original folder and the same Setup or a newer one.
spanish.Invalid=Elige una carpeta local vacía separada de las copias portátiles y de tus datos. Para reparar, usa la carpeta original y el mismo instalador o uno más reciente.
english.Conflict=This Setup is older or differs from the installed release. Download the same or a newer release.
spanish.Conflict=Este instalador es anterior o no coincide con la versión instalada. Descarga la misma versión o una más reciente.
english.Recover=An installation was interrupted. Close the simulator and run the same Setup again.
spanish.Recover=Se interrumpió la instalación. Cierra el simulador y ejecuta de nuevo el mismo instalador.
english.Kept=Additional files remain in %1
spanish.Kept=Se han conservado archivos adicionales en %1
english.Update=&Update
spanish.Update=&Actualizar
english.Repair=&Repair
spanish.Repair=&Reparar
english.Profile=Settings and flights stay in %1
spanish.Profile=Tus ajustes y vuelos se conservan en %1

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[Files]
Source: "openrc.ico"; DestDir: "{app}"; Flags: ignoreversion
Source: "compiler:license.txt"; DestDir: "{app}"; DestName: "Inno-Setup-license.txt"; Flags: ignoreversion
#include "files.iss"

[Icons]
Name: "{userprograms}\{#Product}"; Filename: "{app}\game\{#Product}.exe"; WorkingDir: "{app}\game"; IconFilename: "{app}\openrc.ico"
Name: "{userdesktop}\{#Product}"; Filename: "{app}\game\{#Product}.exe"; WorkingDir: "{app}\game"; IconFilename: "{app}\openrc.ico"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "{#Key}"; ValueType: string; ValueName: "Root"; ValueData: "{app}"; Flags: uninsdeletevalue uninsdeletekeyifempty
Root: HKCU; Subkey: "{#Key}"; ValueType: string; ValueName: "Order"; ValueData: "{#OrderKey}"; Flags: uninsdeletevalue
Root: HKCU; Subkey: "{#Key}"; ValueType: string; ValueName: "Digest"; ValueData: "{#ZipDigest}"; Flags: uninsdeletevalue

[Run]
Filename: "{app}\game\{#Product}.exe"; WorkingDir: "{app}\game"; Description: "{cm:LaunchProgram,{#Product}}"; Flags: nowait postinstall skipifsilent; Check: CanLaunch

[Code]
const
  StateKey = '{#Key}';
  UninstallKey = 'Software\Microsoft\Windows\CurrentVersion\Uninstall\OpenRC.Simulator.Windows.x64_is1';
  Profile = '{userappdata}\Godot\app_userdata\{#Product}';
var
  Files, Dirs: TStringList;
  Verified: Integer;
  Started, Swapped, Committed, Registered: Boolean;

{ Hold the same kernel mutex until process exit, including during uninstall. }
function CreateLock(Security: NativeUInt; Owner: Boolean; Name: String): THandle;
  external 'CreateMutexW@kernel32.dll stdcall';

function Exclusive: Boolean;
var
  Handle: THandle;
  Status: Integer;
begin
  Handle := CreateLock(0, False, 'Global\OpenRC.Simulator.Windows.Setup');
  Status := DLLGetLastError;
  Result := (Handle <> 0) and (Status <> 183);
  if not Result then SuppressibleMsgBox(CustomMessage('Running'), mbError, MB_OK, IDOK);
end;

function Attributes(Path: String): Cardinal;
  external 'GetFileAttributesW@kernel32.dll stdcall';
function DriveType(Path: String): Cardinal;
  external 'GetDriveTypeW@kernel32.dll stdcall';

procedure LoadInventory;
begin
  Files := TStringList.Create;
  Dirs := TStringList.Create;
  #include "inventory.iss"
end;

function ReadState(Name: String): String;
begin
  if not RegQueryStringValue(HKCU, StateKey, Name, Result) then Result := '';
end;

function Closed: Boolean;
var
  Locator, Service, Processes: Variant;
begin
  Result := False;
  try
    Locator := CreateOleObject('WbemScripting.SWbemLocator');
    Service := Locator.ConnectServer('.', 'root\CIMV2');
    Processes := Service.ExecQuery('SELECT ProcessId FROM Win32_Process WHERE Name="OpenRC Simulator.exe"');
    Result := Processes.Count = 0;
  except
    Log(GetExceptionMessage);
  end;
end;

function CanLaunch: Boolean;
begin
  Result := Committed and (ReadState('Pending') = '') and not IsAdmin and Closed;
end;

function SafePath(Path: String): Boolean;
var
  A: Cardinal;
begin
  Result := False;
  while Length(Path) > 3 do begin
    A := Attributes(Path);
    if (A <> $FFFFFFFF) and ((A and $400) <> 0) then Exit;
    Path := ExtractFileDir(Path);
  end;
  Result := True;
end;

function SafeTree(Base: String): Boolean;
var
  I: Integer;
begin
  Result := False;
  if not SafePath(Base) then Exit;
  for I := 0 to Dirs.Count - 1 do
    if not SafePath(Base + '\' + Dirs[I]) then Exit;
  for I := 0 to Files.Count - 1 do
    if not SafePath(Base + '\' + Files[I]) then Exit;
  Result := True;
end;

function EmptyFolder(Path: String): Boolean;
var
  Entry: TFindRec;
begin
  Result := not FileExists(Path);
  if FindFirst(Path + '\*', Entry) then try
    repeat
      if (Entry.Name <> '.') and (Entry.Name <> '..') then begin
        Result := False;
        Exit;
      end;
    until not FindNext(Entry);
  finally
    FindClose(Entry);
  end;
end;

function SafeRoot(Root: String): Boolean;
var
  Data: String;
begin
  Data := AddBackslash(ExpandConstant(Profile));
  Result := (Length(Root) > 3) and (Copy(Root, 2, 2) = ':\') and
    (DriveType(Copy(Root, 1, 3)) = 3) and
    (Pos('~', Root) = 0) and
    (Pos(Uppercase(Data), Uppercase(AddBackslash(Root))) <> 1) and
    (Pos(Uppercase(AddBackslash(Root)), Uppercase(Data)) <> 1) and
    SafePath(Root + '\openrc.ico') and SafePath(Root + '\Inno-Setup-license.txt') and
    SafeTree(Root + '\game') and SafeTree(Root + '\incoming') and SafeTree(Root + '\previous');
end;

{ Delete only the compiled inventory, never a recursive wildcard. }
procedure RemovePayload(Base: String);
var
  I: Integer;
begin
  if not DirExists(Base) then Exit;
  if not SafeTree(Base) then RaiseException(CustomMessage('Invalid'));
  for I := 0 to Files.Count - 1 do DeleteFile(Base + '\' + Files[I]);
  for I := 0 to Dirs.Count - 1 do RemoveDir(Base + '\' + Dirs[I]);
  RemoveDir(Base);
end;

procedure Retire(Base: String);
var
  Saved: String;
  Index: Integer;
begin
  RemovePayload(Base);
  if not DirExists(Base) then Exit;
  Index := 0;
  repeat
    Index := Index + 1;
    Saved := Base + '-saved-' + IntToStr(Index);
  until not (FileExists(Saved) or DirExists(Saved));
  if not RenameFile(Base, Saved) then RaiseException(CustomMessage('Recover'));
  SuppressibleMsgBox(FmtMessage(CustomMessage('Kept'), [Saved]), mbInformation, MB_OK, IDOK);
end;

function CompareKey(A, B: String): Integer;
var
  I: Integer;
begin
  for I := 1 to Length(A) do begin
    if I > Length(B) then begin Result := 1; Exit; end;
    Result := Ord(A[I]) - Ord(B[I]);
    if Result <> 0 then Exit;
  end;
  Result := Length(A) - Length(B);
end;

function CheckTarget(Root: String): String;
var
  Old, Pending, Location: String;
  Order: Integer;
begin
  Result := CustomMessage('Invalid');
  if not SafeRoot(Root) then Exit;
  Old := ReadState('Root');
  Pending := ReadState('Pending');
  if Pending <> '' then begin
    Result := CustomMessage('Recover');
    if Pending <> '{#ZipDigest}|' + Root then Exit;
  end else if Old = '' then begin
    if RegKeyExists(HKCU, UninstallKey) or not EmptyFolder(Root) then Exit;
  end else begin
    if not FileExists(Root + '\unins000.dat') or not SafePath(Root + '\unins000.dat') then Exit;
    if DirExists(Root + '\incoming') or DirExists(Root + '\previous') then Exit;
    if not RegQueryStringValue(HKCU, UninstallKey, 'InstallLocation', Location) or
       (CompareText(RemoveBackslashUnlessRoot(Location), Root) <> 0) then Exit;
  end;
  { Pending binds this exact ZIP and location even if registry writing stopped
    between Root, Order and Digest. Only that Setup may rebuild the values. }
  if (Old <> '') and (Pending = '') then begin
    if (CompareText(Old, Root) <> 0) or (ReadState('Order') = '') or
       (Length(ReadState('Digest')) <> 64) then Exit;
    Order := CompareKey('{#OrderKey}', ReadState('Order'));
    Result := CustomMessage('Conflict');
    if (Order < 0) or ((Order = 0) and (ReadState('Digest') <> '{#ZipDigest}')) then Exit;
  end;
  Result := '';
end;

procedure CurPageChanged(Page: Integer);
begin
  if (Page = wpFinished) and not Committed then begin
    WizardForm.FinishedHeadingLabel.Caption := '{#Product}';
    WizardForm.FinishedLabel.Caption := CustomMessage('Recover');
  end;
  if (Page = wpReady) and (ReadState('Root') <> '') then begin
    if ReadState('Digest') = '{#ZipDigest}' then
      WizardForm.NextButton.Caption := CustomMessage('Repair')
    else WizardForm.NextButton.Caption := CustomMessage('Update');
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := CheckTarget(WizardDirValue);
  if (Result = '') and not Closed then Result := CustomMessage('Busy');
end;

procedure VerifyPayload(Expected: String);
begin
  { Inno logs AfterInstall exceptions and continues. Count successes only. }
  if CompareText(GetSHA256OfFile(ExpandConstant(CurrentFileName)), Expected) = 0 then
    Verified := Verified + 1;
end;

procedure Activate;
var
  Root: String;
begin
  if Verified <> Files.Count then RaiseException(CustomMessage('Recover'));
  Root := ExpandConstant('{app}');
  if not Closed then RaiseException(CustomMessage('Busy'));
  if not SafeRoot(Root) then RaiseException(CustomMessage('Invalid'));
  if DirExists(Root + '\game') and not RenameFile(Root + '\game', Root + '\previous') then
    RaiseException(CustomMessage('Busy'));
  Swapped := True;
  if not RenameFile(Root + '\incoming', Root + '\game') then RaiseException(CustomMessage('Recover'));
end;

procedure CurStepChanged(Step: TSetupStep);
var
  Root, Error: String;
begin
  Root := ExpandConstant('{app}');
  if Step = ssInstall then begin
    Error := CheckTarget(Root);
    if Error <> '' then RaiseException(Error);
    if not RegWriteStringValue(HKCU, StateKey, 'Pending', '{#ZipDigest}|' + Root) then
      RaiseException(CustomMessage('Invalid'));
    { A matching pending operation may have stopped between the two moves. }
    if DirExists(Root + '\previous') then begin
      if not DirExists(Root + '\game') then begin
        if not RenameFile(Root + '\previous', Root + '\game') then RaiseException(CustomMessage('Recover'));
      end else Retire(Root + '\previous');
    end;
    Retire(Root + '\incoming');
    Started := True;
  end else if Step = ssPostInstall then begin
    Registered := True;
    try
      Activate;
      Committed := True;
      Retire(Root + '\previous');
      RegDeleteValue(HKCU, StateKey, 'Pending');
    except
      WizardForm.FinishedLabel.Caption := CustomMessage('Recover');
      SuppressibleMsgBox(GetExceptionMessage, mbError, MB_OK, IDOK);
    end;
  end;
end;

function GetCustomSetupExitCode: Integer;
begin
  Result := 0;
  if not Committed or (ReadState('Pending') <> '') then Result := 10;
end;

procedure DeinitializeSetup;
var
  Root: String;
begin
  if not Started or Committed then Exit;
  Root := ExpandConstant('{app}');
  if not SafeRoot(Root) then Exit;
  if Swapped then begin
    if DirExists(Root + '\game') and not RenameFile(Root + '\game', Root + '\incoming') then Exit;
    if DirExists(Root + '\previous') and not RenameFile(Root + '\previous', Root + '\game') then Exit;
  end;
  Retire(Root + '\incoming');
  if not Registered then RegDeleteValue(HKCU, StateKey, 'Pending');
end;

function InitializeSetup: Boolean;
begin
  Result := Exclusive;
  if Result and IsAdmin and not WizardSilent then begin
    MsgBox(CustomMessage('Admin'), mbError, MB_OK);
    Result := False;
  end;
  if Result then LoadInventory;
end;

function InitializeUninstall: Boolean;
var
  Root, Error: String;
begin
  Result := Exclusive;
  if not Result then Exit;
  LoadInventory;
  Root := ExpandConstant('{app}');
  Error := CustomMessage('Recover');
  Result := (CompareText(Root, ReadState('Root')) = 0) and (ReadState('Pending') = '') and SafeRoot(Root);
  if Result and not Closed then begin
    Result := False;
    Error := CustomMessage('Busy');
  end;
  if not Result then SuppressibleMsgBox(Error, mbError, MB_OK, IDOK);
end;

procedure CurUninstallStepChanged(Step: TUninstallStep);
begin
  if Step = usUninstall then begin
    if not Closed then RaiseException(CustomMessage('Busy'));
    RemovePayload(ExpandConstant('{app}\game'));
  end else if Step = usPostUninstall then
    SuppressibleMsgBox(FmtMessage(CustomMessage('Profile'), [ExpandConstant(Profile)]), mbInformation, MB_OK, IDOK);
end;
