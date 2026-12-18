; Scion's Windows installer (Inno Setup 6). Built from a release's windows zip:
;   ISCC /DVersion=0.4.1 /DSrc=<unzipped scion-0.4.1-windows-x64 folder> /O<out> scion.iss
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
UninstallDisplayIcon={app}\scionw.exe
WizardStyle=modern

[Tasks]
Name: addtopath; Description: "Add Scion to the PATH (to type ""scion"" in a terminal)"

[Files]
Source: "{#Src}\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Icons]
; scionw.exe without arguments asks which app to run (no console window)
Name: "{autoprograms}\Scion"; Filename: "{app}\scionw.exe"; Comment: "Run a macOS app with Scion"

[Registry]
Root: HKCU; Subkey: "Environment"; ValueType: expandsz; ValueName: "Path"; ValueData: "{olddata};{app}"; Tasks: addtopath; Check: NeedsAddPath(ExpandConstant('{app}'))

[Code]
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
