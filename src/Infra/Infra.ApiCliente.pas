unit Infra.ApiCliente;

{
  Cliente da delphi-horse-api: autenticação e chamadas JSON/binárias.

  Tokens: o de acesso (JWT, 60 min) fica só em memória. O de renovação é
  rotacionado pela API a cada uso; cada renovação avisa AoRenovar para o
  serviço de autenticação regravar o novo, cifrado. Um 401 numa chamada
  autenticada renova UMA vez e repete; segundo 401, ou renovação recusada
  (sessão revogada), vira EApiNaoAutorizado.

  Sem token de acesso mas com o de renovação (entrou offline e a rede voltou),
  renova antes da primeira chamada.
}

interface

uses
  System.SysUtils, System.JSON, Infra.Http;

type
  TTokens = record
    Token: string;
    Refresh: string;
    ExpiraEm: TDateTime;
    // lidos do payload do JWT (sub, nome, login): o app só exibe, quem confere a assinatura é a API
    UsuarioId: Integer;
    Nome: string;
    Login: string;
  end;

  IApiCliente = interface
    ['{6A8C0E2B-4D6F-4B3A-1C5E-7A9B1D3F5C91}']
    function Entrar(const ALogin, ASenha, ADispositivo: string): TTokens;
    function Renovar: TTokens;
    procedure Sair;
    /// Usado ao entrar offline: só o refresh, sem token de acesso.
    procedure DefinirRenovacao(const ARefresh: string);
    function GetJson(const ARota: string): TJSONValue;
    function PostJson(const ARota: string; ACorpo: TJSONValue): TJSONValue;
    function PutJson(const ARota: string; ACorpo: TJSONValue): TJSONValue;
    procedure PutBytes(const ARota: string; const ABytes: TBytes; const ATipo: string);
    function GetBytes(const ARota: string): TBytes;
    function GetTokenAcesso: string;
    function GetTokenRenovacao: string;
    function GetAoRenovar: TProc<TTokens>;
    procedure SetAoRenovar(const AValor: TProc<TTokens>);
    function GetUrlBase: string;
    property TokenAcesso: string read GetTokenAcesso;
    property TokenRenovacao: string read GetTokenRenovacao;
    property AoRenovar: TProc<TTokens> read GetAoRenovar write SetAoRenovar;
    property UrlBase: string read GetUrlBase;
  end;

  TApiCliente = class(TInterfacedObject, IApiCliente)
  private
    FTransporte: IHttpTransporte;
    FUrlBase: string;
    FToken: string;
    FRefresh: string;
    FAoRenovar: TProc<TTokens>;
    FTrava: TObject;
    function LerTokens(const ACorpo: string): TTokens;
    function Chamar(const AMetodo, ARota: string; const ACorpo: TBytes; const ATipo: string;
      AAutenticado: Boolean): THttpResposta;
    function ChamarJson(const AMetodo, ARota: string; ACorpo: TJSONValue): TJSONValue;
    procedure Verificar(const AResposta: THttpResposta);
  public
    constructor Create(ATransporte: IHttpTransporte; const AUrlBase: string);
    destructor Destroy; override;
    function Entrar(const ALogin, ASenha, ADispositivo: string): TTokens;
    function Renovar: TTokens;
    procedure Sair;
    procedure DefinirRenovacao(const ARefresh: string);
    function GetJson(const ARota: string): TJSONValue;
    function PostJson(const ARota: string; ACorpo: TJSONValue): TJSONValue;
    function PutJson(const ARota: string; ACorpo: TJSONValue): TJSONValue;
    procedure PutBytes(const ARota: string; const ABytes: TBytes; const ATipo: string);
    function GetBytes(const ARota: string): TBytes;
    function GetTokenAcesso: string;
    function GetTokenRenovacao: string;
    function GetAoRenovar: TProc<TTokens>;
    procedure SetAoRenovar(const AValor: TProc<TTokens>);
    function GetUrlBase: string;
  end;

/// id, nome e login do payload de um JWT; token que não é JWT devolve vazio.
procedure LerVendedorDoJwt(const AJwt: string; out AUsuarioId: Integer; out ANome, ALogin: string);

implementation

uses
  System.DateUtils, System.NetEncoding, Infra.Json;

const
  TIPO_JSON = 'application/json; charset=utf-8';
  MSG_SESSAO = 'Sessão expirada. Entre com usuário e senha.';

procedure LerVendedorDoJwt(const AJwt: string; out AUsuarioId: Integer; out ANome, ALogin: string);
var
  LPartes: TArray<string>;
  LPayload: string;
  LJson: TJSONValue;
begin
  AUsuarioId := 0;
  ANome := '';
  ALogin := '';
  LPartes := AJwt.Split(['.']);
  if Length(LPartes) <> 3 then
    Exit;
  try
    LPayload := TEncoding.UTF8.GetString(TNetEncoding.Base64Url.DecodeStringToBytes(LPartes[1]));
  except
    Exit;
  end;
  LJson := TJSONObject.ParseJSONValue(LPayload);
  try
    if LJson is TJSONObject then
    begin
      AUsuarioId := StrToIntDef(LerTexto(TJSONObject(LJson), 'sub'), 0);
      ANome := LerTexto(TJSONObject(LJson), 'nome');
      ALogin := LerTexto(TJSONObject(LJson), 'login');
    end;
  finally
    LJson.Free;
  end;
end;

function Utf8(const ATexto: string): TBytes;
begin
  Result := TEncoding.UTF8.GetBytes(ATexto);
end;

{ TApiCliente }

constructor TApiCliente.Create(ATransporte: IHttpTransporte; const AUrlBase: string);
begin
  inherited Create;
  FTransporte := ATransporte;
  FUrlBase := AUrlBase.Trim;
  while FUrlBase.EndsWith('/') do
    FUrlBase := FUrlBase.Substring(0, FUrlBase.Length - 1);
  FTrava := TObject.Create;
end;

destructor TApiCliente.Destroy;
begin
  FTrava.Free;
  inherited;
end;

procedure TApiCliente.Verificar(const AResposta: THttpResposta);
var
  LJson: TJSONValue;
  LErro: string;
begin
  if (AResposta.Status >= 200) and (AResposta.Status < 300) then
    Exit;
  LErro := '';
  LJson := TJSONObject.ParseJSONValue(AResposta.Corpo);
  try
    if LJson is TJSONObject then
      LErro := LerTexto(TJSONObject(LJson), 'erro');
  finally
    LJson.Free;
  end;
  if LErro = '' then
    LErro := Format('A API respondeu %d.', [AResposta.Status]);

  if AResposta.Status = 401 then
    raise EApiNaoAutorizado.Create(LErro, 401);
  // 501 = recurso que a API não tem (ex.: FastReport fora da instalação): repetir não resolve
  if (AResposta.Status >= 500) and (AResposta.Status <> 501) then
    raise EApiIndisponivel.Create(LErro, AResposta.Status);
  raise EApiRecusa.Create(LErro, AResposta.Status);
end;

function TApiCliente.LerTokens(const ACorpo: string): TTokens;
var
  LJson: TJSONValue;
  LExpira: string;
begin
  LJson := TJSONObject.ParseJSONValue(ACorpo);
  try
    if not (LJson is TJSONObject) then
      raise EApiIndisponivel.Create('Resposta inválida da API.');
    Result.Token := LerTexto(TJSONObject(LJson), 'token');
    Result.Refresh := LerTexto(TJSONObject(LJson), 'refreshToken');
    LExpira := LerTexto(TJSONObject(LJson), 'expiraEm');
    if LExpira <> '' then
      Result.ExpiraEm := ISO8601ToDate(LExpira, False)
    else
      Result.ExpiraEm := 0;
  finally
    LJson.Free;
  end;
  LerVendedorDoJwt(Result.Token, Result.UsuarioId, Result.Nome, Result.Login);
end;

function TApiCliente.Entrar(const ALogin, ASenha, ADispositivo: string): TTokens;
var
  LCorpo: TJSONObject;
  LResposta: THttpResposta;
begin
  LCorpo := TJSONObject.Create;
  try
    LCorpo.AddPair('login', ALogin).AddPair('senha', ASenha).AddPair('dispositivo', ADispositivo);
    LResposta := FTransporte.Executar('POST', FUrlBase + '/auth/login', Utf8(LCorpo.ToJSON), TIPO_JSON, '');
  finally
    LCorpo.Free;
  end;
  if LResposta.Status = 401 then
    raise EApiNaoAutorizado.Create('Usuário ou senha inválidos.', 401);
  Verificar(LResposta);
  Result := LerTokens(LResposta.Corpo);
  TMonitor.Enter(FTrava);
  try
    FToken := Result.Token;
    FRefresh := Result.Refresh;
  finally
    TMonitor.Exit(FTrava);
  end;
end;

function TApiCliente.Renovar: TTokens;
var
  LCorpo: TJSONObject;
  LResposta: THttpResposta;
  LRefresh: string;
begin
  TMonitor.Enter(FTrava);
  try
    LRefresh := FRefresh;
    if LRefresh = '' then
      raise EApiNaoAutorizado.Create(MSG_SESSAO, 401);
    LCorpo := TJSONObject.Create;
    try
      LCorpo.AddPair('refreshToken', LRefresh);
      LResposta := FTransporte.Executar('POST', FUrlBase + '/auth/renovar', Utf8(LCorpo.ToJSON), TIPO_JSON, '');
    finally
      LCorpo.Free;
    end;
    if LResposta.Status = 401 then
    begin
      FToken := '';
      FRefresh := '';
      raise EApiNaoAutorizado.Create(MSG_SESSAO, 401);
    end;
    Verificar(LResposta);
    Result := LerTokens(LResposta.Corpo);
    FToken := Result.Token;
    FRefresh := Result.Refresh;
  finally
    TMonitor.Exit(FTrava);
  end;
  if Assigned(FAoRenovar) then
    FAoRenovar(Result);
end;

procedure TApiCliente.Sair;
var
  LCorpo: TJSONObject;
begin
  if FRefresh <> '' then
  begin
    LCorpo := TJSONObject.Create;
    try
      LCorpo.AddPair('refreshToken', FRefresh);
      FTransporte.Executar('POST', FUrlBase + '/auth/sair', Utf8(LCorpo.ToJSON), TIPO_JSON, '');
    finally
      LCorpo.Free;
    end;
  end;
  FToken := '';
  FRefresh := '';
end;

procedure TApiCliente.DefinirRenovacao(const ARefresh: string);
begin
  TMonitor.Enter(FTrava);
  try
    FToken := '';
    FRefresh := ARefresh;
  finally
    TMonitor.Exit(FTrava);
  end;
end;

function TApiCliente.Chamar(const AMetodo, ARota: string; const ACorpo: TBytes; const ATipo: string;
  AAutenticado: Boolean): THttpResposta;
var
  LToken: string;
begin
  if AAutenticado and (FToken = '') and (FRefresh <> '') then
    Renovar;
  LToken := FToken;
  Result := FTransporte.Executar(AMetodo, FUrlBase + ARota, ACorpo, ATipo, LToken);
  if (Result.Status = 401) and AAutenticado then
  begin
    // pode ser que outra thread já tenha renovado enquanto esta esperava
    if FToken = LToken then
      Renovar;
    Result := FTransporte.Executar(AMetodo, FUrlBase + ARota, ACorpo, ATipo, FToken);
  end;
  Verificar(Result);
end;

function TApiCliente.ChamarJson(const AMetodo, ARota: string; ACorpo: TJSONValue): TJSONValue;
var
  LCorpo: TBytes;
  LResposta: THttpResposta;
begin
  if ACorpo <> nil then
    LCorpo := Utf8(ACorpo.ToJSON)
  else
    LCorpo := nil;
  LResposta := Chamar(AMetodo, ARota, LCorpo, TIPO_JSON, True);
  if LResposta.Corpo = '' then
    Exit(nil);
  Result := TJSONObject.ParseJSONValue(LResposta.Corpo);
  if Result = nil then
    raise EApiIndisponivel.Create('Resposta inválida da API.', LResposta.Status);
end;

function TApiCliente.GetJson(const ARota: string): TJSONValue;
begin
  Result := ChamarJson('GET', ARota, nil);
end;

function TApiCliente.PostJson(const ARota: string; ACorpo: TJSONValue): TJSONValue;
begin
  Result := ChamarJson('POST', ARota, ACorpo);
end;

function TApiCliente.PutJson(const ARota: string; ACorpo: TJSONValue): TJSONValue;
begin
  Result := ChamarJson('PUT', ARota, ACorpo);
end;

procedure TApiCliente.PutBytes(const ARota: string; const ABytes: TBytes; const ATipo: string);
begin
  Chamar('PUT', ARota, ABytes, ATipo, True);
end;

function TApiCliente.GetBytes(const ARota: string): TBytes;
begin
  Result := Chamar('GET', ARota, nil, '', True).Bytes;
end;

function TApiCliente.GetTokenAcesso: string;
begin
  Result := FToken;
end;

function TApiCliente.GetTokenRenovacao: string;
begin
  Result := FRefresh;
end;

function TApiCliente.GetAoRenovar: TProc<TTokens>;
begin
  Result := FAoRenovar;
end;

procedure TApiCliente.SetAoRenovar(const AValor: TProc<TTokens>);
begin
  FAoRenovar := AValor;
end;

function TApiCliente.GetUrlBase: string;
begin
  Result := FUrlBase;
end;

end.
