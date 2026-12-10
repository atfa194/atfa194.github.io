; ============================================================
;  ATFAMatch - Instalador para Windows 10/11 (Inno Setup 6)
;  Instalación por usuario: no necesita permisos de administrador.
; ============================================================
#define MyAppName "ATFA 194"
#define MyAppVersion "3.2.31"
#define MyAppPublisher "ATFA"

[Setup]
AppId={{8F1C2B7A-4D2E-4C55-9A0B-0E6D5A1F3C21}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppComments=ATFA - Videoanálisis y pizarra táctica: etiquetado, dibujo, playlists y estadísticas.
DefaultDirName={localappdata}\Programs\ATFAMatch
PrivilegesRequired=lowest
UsePreviousAppDir=no
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
DisableWelcomePage=no
OutputDir=Output
OutputBaseFilename=ATFA194-Setup
SetupIconFile=instalar.ico
UninstallDisplayIcon={app}\atfa194.ico
UninstallDisplayName={#MyAppName}
WizardStyle=modern
WizardImageFile=wizard.bmp
WizardSmallImageFile=wizard_small.bmp
Compression=lzma2/max
SolidCompression=yes
CloseApplications=no
MinVersion=10.0

[Languages]
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"

[Messages]
es.WelcomeLabel2=Se instalará [name/ver] en tu computadora.%n%nATFA 194 es la herramienta de ATFA para videoanálisis (etiquetado de jugadas, análisis en vivo y de streaming, dibujo sobre el vídeo, pizarra táctica, playlists, exportación de vídeo y estadísticas).%n%nNo necesita internet ni permisos de administrador. Hacé clic en Siguiente para instalar.

[InstallDelete]
; accesos directos con el nombre anterior (ATFAMatch)
Type: files; Name: "{app}\atfamatch.ico"
Type: files; Name: "{autoprograms}\ATFAMatch.lnk"
Type: files; Name: "{autoprograms}\ATFAMatch - Servidor del banco.lnk"
Type: files; Name: "{autoprograms}\ATFAMatch - Léeme.lnk"
Type: files; Name: "{autodesktop}\ATFAMatch.lnk"
; accesos directos de la versión anterior (OpenMatch)
Type: files; Name: "{autoprograms}\OpenMatch.lnk"
Type: files; Name: "{autoprograms}\OpenMatch - Léeme.lnk"
Type: files; Name: "{autodesktop}\OpenMatch.lnk"
Type: filesandordirs; Name: "{localappdata}\Programs\OpenMatch"

[Files]
Source: "index.html"; DestDir: "{app}\app"; Flags: ignoreversion
Source: "atfa194.ico"; DestDir: "{app}"; Flags: ignoreversion
Source: "LEEME.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "banco\server.ps1"; DestDir: "{app}\banco"; Flags: ignoreversion
Source: "banco\start.vbs"; DestDir: "{app}\banco"; Flags: ignoreversion
Source: "banco\banco.html"; DestDir: "{app}\banco"; Flags: ignoreversion

[Registry]
; Enlace atfamatch-banco: para encender el servidor del banco (WiFi local) desde la app
Root: HKCU; Subkey: "Software\Classes\atfamatch-banco"; ValueType: string; ValueName: ""; ValueData: "URL:ATFAMatch Banco"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\atfamatch-banco"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKCU; Subkey: "Software\Classes\atfamatch-banco\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\atfa194.ico"
Root: HKCU; Subkey: "Software\Classes\atfamatch-banco\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{sys}\wscript.exe"" ""{app}\banco\start.vbs"" ""%1"""

[UninstallDelete]
Type: files; Name: "{app}\launcher.vbs"

[Icons]
Name: "{autoprograms}\ATFA 194 - Servidor del banco"; Filename: "{sys}\wscript.exe"; Parameters: """{app}\banco\start.vbs"""; IconFilename: "{app}\atfa194.ico"; Comment: "Enciende el servidor WiFi para la tablet del banco"
Name: "{autoprograms}\ATFA 194"; Filename: "{sys}\wscript.exe"; Parameters: """{app}\launcher.vbs"""; IconFilename: "{app}\atfa194.ico"; Comment: "ATFA - Videoanálisis y pizarra táctica"
Name: "{autodesktop}\ATFA 194"; Filename: "{sys}\wscript.exe"; Parameters: """{app}\launcher.vbs"""; IconFilename: "{app}\atfa194.ico"; Comment: "ATFA - Videoanálisis y pizarra táctica"
Name: "{autoprograms}\ATFA 194 - Léeme"; Filename: "{app}\LEEME.txt"

[Run]
; refresca la memoria de íconos de Windows para que se vea el ícono nuevo
Filename: "{sys}\ie4uinit.exe"; Parameters: "-show"; Flags: runhidden nowait skipifdoesntexist
Filename: "{sys}\wscript.exe"; Parameters: """{app}\launcher.vbs"""; Description: "Abrir ATFA 194 ahora"; Flags: nowait postinstall skipifsilent

[Code]
var
  BrowserExe: string;

function TryPath(const P: string): string;
begin
  Result := '';
  if (P <> '') and FileExists(P) then Result := P;
end;

function AppPath(const Exe: string): string;
var V: string;
begin
  Result := '';
  if RegQueryStringValue(HKCU, 'SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\' + Exe, '', V) then Result := TryPath(V);
  if (Result = '') and RegQueryStringValue(HKLM, 'SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\' + Exe, '', V) then Result := TryPath(V);
  if (Result = '') and RegQueryStringValue(HKLM, 'SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\App Paths\' + Exe, '', V) then Result := TryPath(V);
end;

function FindBrowser(): string;
begin
  { 1) Microsoft Edge (incluido en Windows 10/11) }
  Result := TryPath(ExpandConstant('{commonpf32}\Microsoft\Edge\Application\msedge.exe'));
  if Result = '' then Result := TryPath(ExpandConstant('{commonpf64}\Microsoft\Edge\Application\msedge.exe'));
  if Result = '' then Result := TryPath(ExpandConstant('{localappdata}\Microsoft\Edge\Application\msedge.exe'));
  if Result = '' then Result := AppPath('msedge.exe');
  { 2) Google Chrome como alternativa }
  if Result = '' then Result := TryPath(ExpandConstant('{commonpf64}\Google\Chrome\Application\chrome.exe'));
  if Result = '' then Result := TryPath(ExpandConstant('{commonpf32}\Google\Chrome\Application\chrome.exe'));
  if Result = '' then Result := TryPath(ExpandConstant('{localappdata}\Google\Chrome\Application\chrome.exe'));
  if Result = '' then Result := AppPath('chrome.exe');
end;

function InitializeSetup(): Boolean;
var ErrCode: Integer;
begin
  BrowserExe := FindBrowser();
  Result := True;
  if BrowserExe = '' then
  begin
    if MsgBox('ATFA 194 usa Microsoft Edge (viene con Windows) o Google Chrome para funcionar, y no se encontró ninguno.' + #13#10#13#10 +
              '¿Querés abrir la página de descarga de Microsoft Edge?', mbError, MB_YESNO) = IDYES then
      ShellExec('open', 'https://www.microsoft.com/edge', '', '', SW_SHOWNORMAL, ewNoWait, ErrCode);
    Result := False;
  end;
end;

function BrowserPath(Param: string): string;
begin
  Result := BrowserExe;
end;

function FileUrl(const Path: string): string;
var S: string;
begin
  S := Path;
  StringChangeEx(S, '%', '%25', True);
  StringChangeEx(S, '\', '/', True);
  StringChangeEx(S, ' ', '%20', True);
  StringChangeEx(S, '#', '%23', True);
  Result := 'file:///' + S;
end;

function BrowserParams(Param: string): string;
begin
  Result := '--app="' + FileUrl(ExpandConstant('{app}\app\index.html')) + '"' +
            ' --user-data-dir="' + ExpandConstant('{localappdata}\ATFAMatch\Perfil') + '"' +
            ' --no-first-run --no-default-browser-check --start-maximized' +
            ' --disable-features=Translate,LocalNetworkAccessChecks,BlockInsecurePrivateNetworkRequests,PrivateNetworkAccessSendPreflights' +
            ' --auto-accept-camera-and-microphone-capture --auto-accept-this-tab-capture --allow-file-access-from-files' +
            ' --autoplay-policy=no-user-gesture-required';
end;

function VbsQ(const S: string): string;
var R: string;
begin
  R := S;
  StringChangeEx(R, '"', '""', True);
  Result := R;
end;

{ Lanzador: enciende el servidor del banco (solo dentro de la PC) y abre ATFAMatch }
procedure WriteLauncher();
var L: string;
begin
  L := 'Set sh = CreateObject("WScript.Shell")' + #13#10 +
       'sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""' + ExpandConstant('{app}\banco\server.ps1') + '"" -Loopback", 0, False' + #13#10 +
       'sh.Run """' + BrowserExe + '"" ' + VbsQ(BrowserParams('')) + '", 1, False' + #13#10;
  SaveStringToFile(ExpandConstant('{app}\launcher.vbs'), L, False);
end;

procedure CurStepChanged(CurStep: TSetupStep);
var OldP, NewP: string;
begin
  if CurStep = ssPostInstall then WriteLauncher();
  if CurStep = ssInstall then
  begin
    OldP := ExpandConstant('{localappdata}\OpenMatch');
    NewP := ExpandConstant('{localappdata}\ATFAMatch');
    if DirExists(OldP) and not DirExists(NewP) then RenameFile(OldP, NewP);
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usPostUninstall then
  begin
    if MsgBox('¿Borrar también tus proyectos, paneles, equipos y playlists guardados en ATFA 194?' + #13#10#13#10 +
              'Elegí "No" si vas a reinstalar o actualizar (tus datos se conservan).' + #13#10 +
              'Tus vídeos NO se borran en ningún caso.', mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
      DelTree(ExpandConstant('{localappdata}\ATFAMatch'), True, True, True);
  end;
end;
