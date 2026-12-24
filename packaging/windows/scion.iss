; Scion's Windows installer (Inno Setup 6). Built from a release's windows zip:
;   ISCC /DVersion=0.6.1 /DSrc=<unzipped scion-0.6.1-windows-x64 folder> /O<out> scion.iss
; Per-user (no administrator): C:\Users\<you>\AppData\Local\Programs\Scion, a Start menu entry and, if ticked, the PATH.
#ifndef Version
  #error Pass /DVersion=...
#endif
#ifndef Src
  #error Pass /DSrc=...
#endif

[Setup]
AppId={{6F0B3C1E-5D2A-4B7E-9C41-2E8A7D5B1F30}
AppName=Scion
AppVersion={#Version}
AppPublisher=inigo99
AppPublisherURL=https://github.com/inigo99/scion
AppSupportURL=https://github.com/inigo99/scion/issues
DefaultDirName={autopf}\Scion
DefaultGroupName=Scion
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
LicenseFile={#Src}\LICENSE
OutputBaseFilename=scion-{#Version}-windows-x64-setup
Compression=lzma2/ultra
SolidCompression=yes
ChangesEnvironment=yes
UninstallDisplayName=Scion (macOS apps on Windows)
SetupIconFile=scion.ico
UninstallDisplayIcon={app}\scionw.exe
WizardStyle=modern

[Tasks]
Name: contextmenu; Description: "Add ""Run with Scion"" to the right-click menu of .app folders"
Name: openwith; Description: "Offer Scion to open Mac disk images (.dmg)"
Name: addtopath; Description: "Add Scion to the PATH (to type ""scion"" in a terminal)"

[Files]
Source: "{#Src}\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Icons]
; scionw.exe without arguments asks which app to run (no console window)
Name: "{autoprograms}\Scion"; Filename: "{app}\scionw.exe"; Comment: "Run a macOS app with Scion"

[Registry]
; right click on an App.app folder: Run with Scion (AppliesTo keeps it off other folders)
Root: HKCU; Subkey: "Software\Classes\Directory\shell\ScionRun"; ValueType: string; ValueName: ""; ValueData: "Run with Scion"; Tasks: contextmenu; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\Directory\shell\ScionRun"; ValueType: string; ValueName: "AppliesTo"; ValueData: "System.FileName:""*.app"""; Tasks: contextmenu
Root: HKCU; Subkey: "Software\Classes\Directory\shell\ScionRun"; ValueType: string; ValueName: "Icon"; ValueData: """{app}\scionw.exe"""; Tasks: contextmenu
Root: HKCU; Subkey: "Software\Classes\Directory\shell\ScionRun\command"; ValueType: string; ValueName: ""; ValueData: """{app}\scionw.exe"" ""%1"""; Tasks: contextmenu
; a .dmg in "Open with": its app goes to Scion's window, which offers to open it
Root: HKCU; Subkey: "Software\Classes\Scion.DiskImage"; ValueType: string; ValueName: ""; ValueData: "Mac disk image"; Tasks: openwith; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\Scion.DiskImage\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\scionw.exe"""; Tasks: openwith
Root: HKCU; Subkey: "Software\Classes\Scion.DiskImage\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\scionw.exe"" library --add ""%1"""; Tasks: openwith
Root: HKCU; Subkey: "Software\Classes\.dmg\OpenWithProgids"; ValueType: string; ValueName: "Scion.DiskImage"; ValueData: ""; Tasks: openwith; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Environment"; ValueType: expandsz; ValueName: "Path"; ValueData: "{olddata};{app}"; Tasks: addtopath; Check: NeedsAddPath(ExpandConstant('{app}'))

[Run]
; an update from Scion's window (/reopen=1) opens it again
Filename: "{app}\scionw.exe"; Parameters: "library"; Flags: nowait; Check: Reopen

[Code]
function Reopen: Boolean;
begin
  Result := ExpandConstant('{param:reopen|0}') = '1';
end;

function NeedsAddPath(Dir: string): Boolean;
var P: string;
begin
  if not RegQueryStringValue(HKCU, 'Environment', 'Path', P) then begin Result := True; exit; end;
  Result := Pos(';' + Uppercase(Dir) + ';', ';' + Uppercase(P) + ';') = 0;
end;

procedure CurUninstallStepChanged(Step: TUninstallStep);
var P, D, S: string; I: Integer;
begin
  if (Step = usPostUninstall) and RegQueryStringValue(HKCU, 'Environment', 'Path', P) then
  begin
    D := ExpandConstant('{app}');
    S := ';' + P + ';';
    I := Pos(';' + Uppercase(D) + ';', Uppercase(S));   { our entry, between separators }
    if I > 0 then
    begin
      Delete(S, I, Length(D) + 1);                      { ";<D>", keeping the separator after it }
      if (Length(S) > 0) and (S[1] = ';') then Delete(S, 1, 1);
      if (Length(S) > 0) and (S[Length(S)] = ';') then Delete(S, Length(S), 1);
      RegWriteExpandStringValue(HKCU, 'Environment', 'Path', S);
    end;
  end;
end;
