; Instalador do Sossego. Montagem:
;   iscc /DVersao=0.1.0 /DPrograma=C:\pacote /DRuntime=C:\runtime.exe /OC:\saida Sossego.iss

[Setup]
AppId={{7E0C6F0B-54B0-4B5C-9C5C-7E3C1C5A5E11}
AppName=Sossego
AppVersion={#Versao}
AppPublisher=gabe-rbo
AppPublisherURL=https://github.com/gabe-rbo/sossego
; Só para quem instala: não pede senha de administrador.
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\Sossego
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
DisableWelcomePage=no
MinVersion=10.0.19041
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
SetupIconFile=Sossego.ico
UninstallDisplayIcon={app}\Sossego.exe
OutputBaseFilename=Sossego-windows-instalador
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
; Atualizar com o jogo aberto: o instalador se oferece para fechá-lo.
CloseApplications=yes

[Languages]
Name: "pt"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Tasks]
Name: "mesa"; Description: "Pôr um atalho na área de trabalho"

[InstallDelete]
; As DLLs de uma versão antiga não podem se misturar às da nova.
Type: filesandordirs; Name: "{app}\*"

[Files]
Source: "{#Programa}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
Source: "{#Runtime}"; DestDir: "{tmp}"; DestName: "runtime.exe"; Flags: deleteafterinstall

[Icons]
Name: "{userprograms}\Sossego"; Filename: "{app}\Sossego.exe"
Name: "{userdesktop}\Sossego"; Filename: "{app}\Sossego.exe"; Tasks: mesa

[Run]
Filename: "{app}\Sossego.exe"; Description: "Abrir o Sossego"; Flags: postinstall nowait skipifsilent
; O próprio app pediu a atualização: ela é silenciosa, e ele volta sozinho no fim.
Filename: "{app}\Sossego.exe"; Flags: nowait; Check: PediuParaReabrir

[Code]
function OpenProcess(Acesso: DWORD; Herda: BOOL; Processo: DWORD): THandle; external 'OpenProcess@kernel32.dll stdcall';
function WaitForSingleObject(Objeto: THandle; Milissegundos: DWORD): DWORD; external 'WaitForSingleObject@kernel32.dll stdcall';
function CloseHandle(Objeto: THandle): BOOL; external 'CloseHandle@kernel32.dll stdcall';

function PediuParaReabrir: Boolean;
begin
  Result := WizardSilent and (ExpandConstant('{param:REABRIR|0}') = '1');
end;

{ Espera o app que pediu a atualização gravar as partidas e fechar. }
function InitializeSetup: Boolean;
var
  Processo: Integer;
  Aberto: THandle;
begin
  Result := True;
  Processo := StrToIntDef(ExpandConstant('{param:ESPERAR|0}'), 0);
  if Processo = 0 then Exit;
  Aberto := OpenProcess($00100000, False, Processo);
  if Aberto = 0 then Exit;
  WaitForSingleObject(Aberto, 30000);
  CloseHandle(Aberto);
end;

{ A biblioteca de janelas da Microsoft vem junto e se instala em silêncio. }
procedure CurStepChanged(CurStep: TSetupStep);
var
  Codigo: Integer;
begin
  if CurStep <> ssPostInstall then Exit;
  WizardForm.StatusLabel.Caption := 'Preparando as janelas do Windows...';
  if not Exec(ExpandConstant('{tmp}\runtime.exe'), '--quiet', '', SW_HIDE, ewWaitUntilTerminated, Codigo) or (Codigo <> 0) then
    SuppressibleMsgBox('O Windows não aceitou uma parte da instalação (erro ' + IntToStr(Codigo) + '). ' +
      'O Sossego pode não abrir. Reinicie o computador e instale de novo.', mbError, MB_OK, IDOK);
end;
