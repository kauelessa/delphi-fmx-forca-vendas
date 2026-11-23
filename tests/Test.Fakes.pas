unit Test.Fakes;

interface

uses
  System.SysUtils, System.Generics.Collections, Infra.Http, Infra.Plataforma;

type
  THttpChamada = record
    Metodo: string;
    Url: string;
    Corpo: string;
    Token: string;
  end;

  // Responde pela fila (na ordem) ou, se houver, pela rota registrada (método + início da rota).
  // Status 0 = rede fora (levanta EApiIndisponivel, como o transporte real).
  THttpFake = class(TInterfacedObject, IHttpTransporte)
  private
    FRespostas: TQueue<THttpResposta>;
    FRotas: TDictionary<string, TFunc<THttpChamada, THttpResposta>>;
    FChamadas: TList<THttpChamada>;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Responder(AStatus: Integer; const ACorpo: string);
    procedure ResponderBytes(AStatus: Integer; const ABytes: TBytes; const ATipo: string);
    /// ARota sem a URL base, ex.: 'POST /pedidos'. Vence a fila.
    procedure Rotear(const AMetodoERota: string; const AResposta: TFunc<THttpChamada, THttpResposta>);
    function Executar(const AMetodo, AUrl: string; const ACorpo: TBytes; const ATipo, AToken: string): THttpResposta;
    property Chamadas: TList<THttpChamada> read FChamadas;
    function Rotas: string; // 'POST /clientes, POST /pedidos, ...' na ordem em que foram chamadas
  end;

  // "cifra" invertendo o texto: dá para conferir que o claro não ficou no banco
  TCofreFake = class(TInterfacedObject, ICofreSegredos)
  public
    ExigeBiometriaValor: Boolean;
    FalhaAoAbrir: TFalhaCofre;
    Esqueceu: Boolean;
    constructor Create;
    function Disponivel: Boolean;
    function ExigeBiometria: Boolean;
    function Guardar(const ASegredo: string): TBytes;
    procedure Abrir(const ACifrado: TBytes; const ASucesso: TProc<string>; const AFalha: TProc<TFalhaCofre>);
    procedure Esquecer;
    function Decifrar(const ACifrado: TBytes): string;
  end;

  // responde na hora com Posicao; NuncaResponde simula GPS mudo
  TLocalizacaoFake = class(TInterfacedObject, ILocalizacao)
  public
    Posicao: TPosicao;
    NuncaResponde: Boolean;
    procedure Obter(ATimeoutMs: Integer; const ACallback: TProc<TPosicao>);
  end;

  TBiometriaFake = class(TInterfacedObject, IBiometria)
  public
    Disponivel: Boolean;
    function EstaDisponivel: Boolean;
    function IBiometria.Disponivel = EstaDisponivel;
  end;

const
  URL_TESTE = 'http://api.teste';

function Resposta(AStatus: Integer; const ACorpo: string): THttpResposta;
/// JWT de mentira com sub/nome/login no payload (a assinatura não é conferida pelo app).
function JwtFalso(AUsuarioId: Integer; const ANome, ALogin: string): string;

implementation

uses
  System.NetEncoding, System.StrUtils;

function Resposta(AStatus: Integer; const ACorpo: string): THttpResposta;
begin
  Result.Status := AStatus;
  Result.Corpo := ACorpo;
  Result.Bytes := TEncoding.UTF8.GetBytes(ACorpo);
  Result.TipoConteudo := 'application/json; charset=utf-8';
end;

function Base64Url(const ATexto: string): string;
begin
  Result := TNetEncoding.Base64Url.Encode(ATexto);
end;

function JwtFalso(AUsuarioId: Integer; const ANome, ALogin: string): string;
begin
  Result := Base64Url('{"alg":"HS256","typ":"JWT"}') + '.' +
    Base64Url(Format('{"sub":"%d","nome":"%s","login":"%s"}', [AUsuarioId, ANome, ALogin])) + '.assinatura';
end;

{ TCofreFake }

constructor TCofreFake.Create;
begin
  inherited;
  ExigeBiometriaValor := True;
end;

function TCofreFake.Disponivel: Boolean;
begin
  Result := True;
end;

function TCofreFake.ExigeBiometria: Boolean;
begin
  Result := ExigeBiometriaValor;
end;

function TCofreFake.Guardar(const ASegredo: string): TBytes;
begin
  Result := TEncoding.UTF8.GetBytes('#' + ReverseString(ASegredo));
end;

function TCofreFake.Decifrar(const ACifrado: TBytes): string;
begin
  Result := ReverseString(TEncoding.UTF8.GetString(ACifrado).Substring(1));
end;

procedure TCofreFake.Abrir(const ACifrado: TBytes; const ASucesso: TProc<string>; const AFalha: TProc<TFalhaCofre>);
begin
  if FalhaAoAbrir <> TFalhaCofre.Nenhuma then
    AFalha(FalhaAoAbrir)
  else
    ASucesso(Decifrar(ACifrado));
end;

procedure TCofreFake.Esquecer;
begin
  Esqueceu := True;
end;

{ TLocalizacaoFake }

procedure TLocalizacaoFake.Obter(ATimeoutMs: Integer; const ACallback: TProc<TPosicao>);
begin
  if not NuncaResponde then
    ACallback(Posicao);
end;

{ TBiometriaFake }

function TBiometriaFake.EstaDisponivel: Boolean;
begin
  Result := Disponivel;
end;

constructor THttpFake.Create;
begin
  inherited;
  FRespostas := TQueue<THttpResposta>.Create;
  FRotas := TDictionary<string, TFunc<THttpChamada, THttpResposta>>.Create;
  FChamadas := TList<THttpChamada>.Create;
end;

destructor THttpFake.Destroy;
begin
  FChamadas.Free;
  FRotas.Free;
  FRespostas.Free;
  inherited;
end;

procedure THttpFake.Responder(AStatus: Integer; const ACorpo: string);
begin
  FRespostas.Enqueue(Resposta(AStatus, ACorpo));
end;

procedure THttpFake.ResponderBytes(AStatus: Integer; const ABytes: TBytes; const ATipo: string);
var
  LResp: THttpResposta;
begin
  LResp.Status := AStatus;
  LResp.Corpo := '';
  LResp.Bytes := ABytes;
  LResp.TipoConteudo := ATipo;
  FRespostas.Enqueue(LResp);
end;

procedure THttpFake.Rotear(const AMetodoERota: string; const AResposta: TFunc<THttpChamada, THttpResposta>);
begin
  FRotas.AddOrSetValue(AMetodoERota, AResposta);
end;

function THttpFake.Rotas: string;
var
  C: THttpChamada;
  LRota: string;
begin
  Result := '';
  for C in FChamadas do
  begin
    LRota := C.Url.Substring(Length(URL_TESTE));
    if LRota.Contains('?') then
      LRota := LRota.Substring(0, LRota.IndexOf('?'));
    if Result <> '' then
      Result := Result + ', ';
    Result := Result + C.Metodo + ' ' + LRota;
  end;
end;

function THttpFake.Executar(const AMetodo, AUrl: string; const ACorpo: TBytes; const ATipo,
  AToken: string): THttpResposta;
var
  LChamada: THttpChamada;
  LRota, LChave, LMelhor: string;
begin
  LChamada.Metodo := AMetodo;
  LChamada.Url := AUrl;
  if ATipo.Contains('json') then
    LChamada.Corpo := TEncoding.UTF8.GetString(ACorpo)
  else
    LChamada.Corpo := Format('<%d bytes>', [Length(ACorpo)]);
  LChamada.Token := AToken;
  TMonitor.Enter(Self);
  try
    FChamadas.Add(LChamada);
  finally
    TMonitor.Exit(Self);
  end;

  // a rota mais específica que bate com o começo da URL
  LRota := AMetodo + ' ' + AUrl.Substring(Length(URL_TESTE));
  LMelhor := '';
  for LChave in FRotas.Keys do
    if LRota.StartsWith(LChave) and (Length(LChave) > Length(LMelhor)) then
      LMelhor := LChave;

  if LMelhor <> '' then
    Result := FRotas[LMelhor](LChamada)
  else
  begin
    if FRespostas.Count = 0 then
      raise Exception.Create('fake sem resposta para ' + LRota);
    Result := FRespostas.Dequeue;
  end;
  if Result.Status = 0 then
    raise EApiIndisponivel.Create('Sem conexão com a API.');
end;

end.
