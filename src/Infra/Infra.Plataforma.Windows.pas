unit Infra.Plataforma.Windows;

{
  Plataforma no Windows:
  - cofre com DPAPI (CryptProtectData, escopo do usuário do Windows): o refresh
    token cifrado só abre nesta conta, nesta máquina;
  - sem biometria e sem leitor pela câmera (a tela esconde os botões e o
    vendedor digita o código);
  - PDF e rota abrem no programa padrão / navegador.
}

interface

{$IFDEF MSWINDOWS}
uses
  System.SysUtils, Infra.Plataforma;

type
  TCofreDpapi = class(TInterfacedObject, ICofreSegredos)
  public
    function Disponivel: Boolean;
    function ExigeBiometria: Boolean;
    function Guardar(const ASegredo: string): TBytes;
    procedure Abrir(const ACifrado: TBytes; const ASucesso: TProc<string>; const AFalha: TProc<TFalhaCofre>);
    procedure Esquecer;
  end;

function PlataformaWindows: TPlataforma;
{$ENDIF}

implementation

{$IFDEF MSWINDOWS}
uses
  Winapi.Windows, Winapi.ShellAPI, Infra.Localizacao;

type
  DATA_BLOB = record
    cbData: DWORD;
    pbData: PByte;
  end;
  PDATA_BLOB = ^DATA_BLOB;

const
  CRYPTPROTECT_UI_FORBIDDEN = $1;
  // entropia extra: outro programa do mesmo usuário não abre o segredo sem saber este valor
  ENTROPIA: AnsiString = 'ForcaVendas.refresh';

function CryptProtectData(pDataIn: PDATA_BLOB; szDataDescr: PWideChar; pOptionalEntropy: PDATA_BLOB;
  pvReserved: Pointer; pPromptStruct: Pointer; dwFlags: DWORD; pDataOut: PDATA_BLOB): BOOL; stdcall;
  external 'crypt32.dll';
function CryptUnprotectData(pDataIn: PDATA_BLOB; ppszDataDescr: PPWideChar; pOptionalEntropy: PDATA_BLOB;
  pvReserved: Pointer; pPromptStruct: Pointer; dwFlags: DWORD; pDataOut: PDATA_BLOB): BOOL; stdcall;
  external 'crypt32.dll';

function Blob(const ABytes: TBytes): DATA_BLOB;
begin
  Result.cbData := Length(ABytes);
  if Length(ABytes) > 0 then
    Result.pbData := @ABytes[0]
  else
    Result.pbData := nil;
end;

function BlobEntropia: DATA_BLOB;
begin
  Result.cbData := Length(ENTROPIA);
  Result.pbData := PByte(PAnsiChar(ENTROPIA));
end;

function DoBlob(const ABlob: DATA_BLOB): TBytes;
begin
  SetLength(Result, ABlob.cbData);
  if ABlob.cbData > 0 then
    Move(ABlob.pbData^, Result[0], ABlob.cbData);
  LocalFree(HLOCAL(ABlob.pbData));
end;

{ TCofreDpapi }

function TCofreDpapi.Disponivel: Boolean;
begin
  Result := True;
end;

function TCofreDpapi.ExigeBiometria: Boolean;
begin
  Result := False;
end;

function TCofreDpapi.Guardar(const ASegredo: string): TBytes;
var
  LClaro: TBytes;
  LEntrada, LSaida, LEntropia: DATA_BLOB;
begin
  LClaro := TEncoding.UTF8.GetBytes(ASegredo);
  LEntrada := Blob(LClaro);
  LEntropia := BlobEntropia;
  if not CryptProtectData(@LEntrada, nil, @LEntropia, nil, nil, CRYPTPROTECT_UI_FORBIDDEN, @LSaida) then
    RaiseLastOSError;
  Result := DoBlob(LSaida);
end;

procedure TCofreDpapi.Abrir(const ACifrado: TBytes; const ASucesso: TProc<string>; const AFalha: TProc<TFalhaCofre>);
var
  LEntrada, LSaida, LEntropia: DATA_BLOB;
begin
  LEntrada := Blob(ACifrado);
  LEntropia := BlobEntropia;
  if (Length(ACifrado) = 0) or
    not CryptUnprotectData(@LEntrada, nil, @LEntropia, nil, nil, CRYPTPROTECT_UI_FORBIDDEN, @LSaida) then
  begin
    AFalha(TFalhaCofre.Erro);
    Exit;
  end;
  ASucesso(TEncoding.UTF8.GetString(DoBlob(LSaida)));
end;

procedure TCofreDpapi.Esquecer;
begin
  // o DPAPI não guarda chave por aplicativo: apagar o cifrado do banco (a sessão) já basta
end;

type
  TSemBiometria = class(TInterfacedObject, IBiometria)
    function Disponivel: Boolean;
  end;

  TSemLeitor = class(TInterfacedObject, ILeitorCodigo)
    function Disponivel: Boolean;
    procedure Ler(const ACallback: TProc<string>);
  end;

  TArquivosWindows = class(TInterfacedObject, IAbrirArquivo)
    procedure AbrirPdf(const AArquivo: string);
    procedure Compartilhar(const AArquivo: string);
    procedure AbrirRota(ALatitude, ALongitude: Double);
    function TemCamera: Boolean;
  end;

function TSemBiometria.Disponivel: Boolean;
begin
  Result := False;
end;

function TSemLeitor.Disponivel: Boolean;
begin
  Result := False;
end;

procedure TSemLeitor.Ler(const ACallback: TProc<string>);
begin
  ACallback('');
end;

procedure TArquivosWindows.AbrirPdf(const AArquivo: string);
begin
  ShellExecute(0, 'open', PChar(AArquivo), nil, nil, SW_SHOWNORMAL);
end;

procedure TArquivosWindows.Compartilhar(const AArquivo: string);
begin
  // no Windows "compartilhar" é mostrar o arquivo na pasta, para anexar onde quiser
  ShellExecute(0, 'open', 'explorer.exe', PChar('/select,"' + AArquivo + '"'), nil, SW_SHOWNORMAL);
end;

procedure TArquivosWindows.AbrirRota(ALatitude, ALongitude: Double);
var
  LUrl: string;
begin
  LUrl := Format('https://www.openstreetmap.org/directions?route=%%3B%.6f%%2C%.6f',
    [ALatitude, ALongitude], TFormatSettings.Invariant);
  ShellExecute(0, 'open', PChar(LUrl), nil, nil, SW_SHOWNORMAL);
end;

function TArquivosWindows.TemCamera: Boolean;
begin
  Result := False;
end;

function PlataformaWindows: TPlataforma;
begin
  Result.Localizacao := TLocalizacaoSensor.Create;
  Result.LeitorCodigo := TSemLeitor.Create;
  Result.Biometria := TSemBiometria.Create;
  Result.Cofre := TCofreDpapi.Create;
  Result.Arquivos := TArquivosWindows.Create;
end;
{$ENDIF}

end.
