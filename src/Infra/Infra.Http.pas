unit Infra.Http;

{
  Única unit do app que fala HTTP. Funciona igual no Windows e no Android
  (System.Net.HttpClient usa o WinHTTP num e o HttpURLConnection no outro).

  O corpo da resposta vem sempre em bytes; o texto só é montado quando a
  resposta é JSON ou texto. PDF e imagem nunca passam por UTF-8 (o TEncoding
  do Delphi levanta exceção em byte inválido).
}

interface

uses
  System.SysUtils;

type
  EApi = class(Exception)
  private
    FStatus: Integer;
  public
    constructor Create(const AMensagem: string; AStatus: Integer = 0);
    property Status: Integer read FStatus;
  end;
  /// Sem conexão, timeout ou erro do servidor (5xx): tentar de novo mais tarde.
  EApiIndisponivel = class(EApi);
  /// A API julgou o pedido e recusou (400/404/409/422): repetir não resolve.
  EApiRecusa = class(EApi);
  /// 401 mesmo depois de renovar o token: só com login.
  EApiNaoAutorizado = class(EApi);

  THttpResposta = record
    Status: Integer;
    Corpo: string;
    Bytes: TBytes;
    TipoConteudo: string;
  end;

  IHttpTransporte = interface
    ['{4E6A8C0B-2D4F-4A1B-9C3E-5F7A9B1D3E80}']
    /// ACorpo vazio = sem corpo; AToken vazio = sem Authorization. Rede fora → EApiIndisponivel.
    function Executar(const AMetodo, AUrl: string; const ACorpo: TBytes; const ATipo, AToken: string): THttpResposta;
  end;

  TNetHttpTransporte = class(TInterfacedObject, IHttpTransporte)
  private
    FTimeoutMs: Integer;
  public
    constructor Create(ATimeoutMs: Integer);
    function Executar(const AMetodo, AUrl: string; const ACorpo: TBytes; const ATipo, AToken: string): THttpResposta;
  end;

function CorpoComoTexto(const ABytes: TBytes; const ATipo: string): string;

implementation

uses
  System.Classes, System.Net.HttpClient, System.Net.URLClient, System.NetConsts;

constructor EApi.Create(const AMensagem: string; AStatus: Integer);
begin
  inherited Create(AMensagem);
  FStatus := AStatus;
end;

function CorpoComoTexto(const ABytes: TBytes; const ATipo: string): string;
begin
  Result := '';
  if (ATipo <> '') and not ATipo.Contains('json') and not ATipo.StartsWith('text') then
    Exit;
  try
    Result := TEncoding.UTF8.GetString(ABytes);
  except
    on EEncodingError do
      Result := '';
  end;
end;

constructor TNetHttpTransporte.Create(ATimeoutMs: Integer);
begin
  inherited Create;
  FTimeoutMs := ATimeoutMs;
end;

function TNetHttpTransporte.Executar(const AMetodo, AUrl: string; const ACorpo: TBytes; const ATipo,
  AToken: string): THttpResposta;
var
  LHttp: THTTPClient;
  LCorpo: TBytesStream;
  LResposta: IHTTPResponse;
  LCabecalhos: TNetHeaders;
  LStream: TStream;
begin
  // um cliente por chamada: a sincronização roda numa thread e a tela pode chamar outra coisa
  LHttp := THTTPClient.Create;
  LCorpo := nil;
  try
    LHttp.ConnectionTimeout := FTimeoutMs;
    LHttp.ResponseTimeout := FTimeoutMs;
    LHttp.Accept := 'application/json, application/pdf, image/*';
    if ATipo <> '' then
      LHttp.ContentType := ATipo;
    if AToken <> '' then
      LCabecalhos := [TNetHeader.Create('Authorization', 'Bearer ' + AToken)];
    if Length(ACorpo) > 0 then
      LCorpo := TBytesStream.Create(ACorpo);
    try
      if AMetodo = 'POST' then
        LResposta := LHttp.Post(AUrl, LCorpo, nil, LCabecalhos)
      else if AMetodo = 'PUT' then
        LResposta := LHttp.Put(AUrl, LCorpo, nil, LCabecalhos)
      else if AMetodo = 'PATCH' then
        LResposta := LHttp.Patch(AUrl, LCorpo, nil, LCabecalhos)
      else if AMetodo = 'DELETE' then
        LResposta := LHttp.Delete(AUrl, nil, LCabecalhos)
      else
        LResposta := LHttp.Get(AUrl, nil, LCabecalhos);
    except
      on E: ENetException do
        raise EApiIndisponivel.Create('Sem conexão com a API (' + E.Message + ').');
    end;
    Result.Status := LResposta.StatusCode;
    Result.TipoConteudo := LResposta.HeaderValue['Content-Type'];
    LStream := LResposta.ContentStream;
    LStream.Position := 0;
    SetLength(Result.Bytes, LStream.Size);
    if LStream.Size > 0 then
      LStream.ReadBuffer(Result.Bytes[0], LStream.Size);
    Result.Corpo := CorpoComoTexto(Result.Bytes, Result.TipoConteudo);
  finally
    LCorpo.Free;
    LHttp.Free;
  end;
end;

end.
