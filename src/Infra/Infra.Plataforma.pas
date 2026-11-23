unit Infra.Plataforma;

{
  Tudo o que depende do aparelho fica atrás destas interfaces: GPS, leitor de
  código, biometria, cofre de segredos e abrir arquivo/rota. Cada plataforma tem
  a sua implementação (Infra.Plataforma.Windows / .Android) e os testes usam
  fakes. O .dpr registra a da plataforma em uso com RegistrarPlataforma.
}

interface

uses
  System.SysUtils;

type
  TPosicao = record
    Valida: Boolean;
    Latitude: Double;
    Longitude: Double;
    Precisao: Double;   // metros
    class function Invalida: TPosicao; static;
    class function Em(ALatitude, ALongitude, APrecisao: Double): TPosicao; static;
  end;

  {$SCOPEDENUMS ON}
  TFalhaCofre = (Nenhuma, Cancelado, ChaveInvalidada, Erro);
  {$SCOPEDENUMS OFF}

  ILocalizacao = interface
    ['{1C3E5A7B-9D2F-4B4A-6C8E-0A2C4E6A8B01}']
    /// Chama ACallback uma vez, na thread principal, com a posição ou com TPosicao.Invalida
    /// (sem permissão, GPS desligado ou nada em ATimeoutMs).
    procedure Obter(ATimeoutMs: Integer; const ACallback: TProc<TPosicao>);
  end;

  ILeitorCodigo = interface
    ['{2D4F6A8B-0C3E-4A5B-7D9F-1B3D5F7A9C02}']
    function Disponivel: Boolean;
    /// Abre a câmera e chama ACallback com o texto lido (EAN, Code128 ou QR); '' = cancelado.
    procedure Ler(const ACallback: TProc<string>);
  end;

  IBiometria = interface
    ['{3E5A7B9C-1D4F-4B6A-8C0E-2C4E6A8B0D03}']
    function Disponivel: Boolean;
  end;

  ICofreSegredos = interface
    ['{4F6A8B0D-2E5A-4C7B-9D1F-3D5F7A9C1E04}']
    function Disponivel: Boolean;
    /// True quando Abrir pede a biometria (Android); no Windows (DPAPI) abre direto.
    function ExigeBiometria: Boolean;
    /// Cifra sem pedir nada ao usuário (no Android, com a chave pública do par RSA).
    function Guardar(const ASegredo: string): TBytes;
    procedure Abrir(const ACifrado: TBytes; const ASucesso: TProc<string>; const AFalha: TProc<TFalhaCofre>);
    /// Apaga a chave do aparelho (sair, ou chave invalidada por digital nova).
    procedure Esquecer;
  end;

  IAbrirArquivo = interface
    ['{5A7B9C1E-3F6A-4D8B-0E2A-4E6A8B0D2F05}']
    procedure AbrirPdf(const AArquivo: string);
    procedure Compartilhar(const AArquivo: string);
    procedure AbrirRota(ALatitude, ALongitude: Double);
    /// Câmera para foto da fachada disponível neste aparelho.
    function TemCamera: Boolean;
  end;

  TPlataforma = record
    Localizacao: ILocalizacao;
    LeitorCodigo: ILeitorCodigo;
    Biometria: IBiometria;
    Cofre: ICofreSegredos;
    Arquivos: IAbrirArquivo;
  end;

procedure RegistrarPlataforma(const APlataforma: TPlataforma);
function Plataforma: TPlataforma;

/// Pede a posição e garante UMA resposta na thread principal: a do GPS ou, se ele não
/// responder em ATimeoutMs, TPosicao.Invalida (a venda nunca espera o GPS para sempre).
procedure ObterPosicaoComLimite(ALocalizacao: ILocalizacao; ATimeoutMs: Integer; const ACallback: TProc<TPosicao>);

implementation

uses
  System.Classes, System.SyncObjs;

var
  GPlataforma: TPlataforma;

class function TPosicao.Invalida: TPosicao;
begin
  Result := Default(TPosicao);
end;

class function TPosicao.Em(ALatitude, ALongitude, APrecisao: Double): TPosicao;
begin
  Result.Valida := True;
  Result.Latitude := ALatitude;
  Result.Longitude := ALongitude;
  Result.Precisao := APrecisao;
end;

procedure RegistrarPlataforma(const APlataforma: TPlataforma);
begin
  GPlataforma := APlataforma;
end;

function Plataforma: TPlataforma;
begin
  Result := GPlataforma;
end;

type
  // Resposta única do GPS. É um objeto (e não uma variável capturada) para não criar ciclo de
  // referência entre as closures: a da thread do tempo limite e a entregue ao GPS só guardam ele.
  IRespostaGps = interface
    procedure Responder(const APosicao: TPosicao);
    function Evento: TEvent;
  end;

  TRespostaGps = class(TInterfacedObject, IRespostaGps)
  private
    FCallback: TProc<TPosicao>;
    FRespondido: Integer;
    FEvento: TEvent;
  public
    constructor Create(const ACallback: TProc<TPosicao>);
    destructor Destroy; override;
    procedure Responder(const APosicao: TPosicao);
    function Evento: TEvent;
  end;

constructor TRespostaGps.Create(const ACallback: TProc<TPosicao>);
begin
  inherited Create;
  FCallback := ACallback;
  FEvento := TEvent.Create(nil, True, False, '');
end;

destructor TRespostaGps.Destroy;
begin
  FEvento.Free;
  inherited;
end;

procedure TRespostaGps.Responder(const APosicao: TPosicao);
var
  LCallback: TProc<TPosicao>;
begin
  if TInterlocked.CompareExchange(FRespondido, 1, 0) <> 0 then
    Exit;
  FEvento.SetEvent; // acorda a thread do tempo limite, que sai sem fazer nada
  LCallback := FCallback;
  FCallback := nil;
  LCallback(APosicao);
end;

function TRespostaGps.Evento: TEvent;
begin
  Result := FEvento;
end;

procedure ObterPosicaoComLimite(ALocalizacao: ILocalizacao; ATimeoutMs: Integer; const ACallback: TProc<TPosicao>);
var
  LResposta: IRespostaGps;
begin
  LResposta := TRespostaGps.Create(ACallback);
  TThread.CreateAnonymousThread(
    procedure
    begin
      if LResposta.Evento.WaitFor(ATimeoutMs) = wrTimeout then
        TThread.Queue(nil,
          procedure
          begin
            LResposta.Responder(TPosicao.Invalida);
          end);
    end).Start;

  if ALocalizacao = nil then
    LResposta.Responder(TPosicao.Invalida)
  else
    ALocalizacao.Obter(ATimeoutMs,
      procedure(APosicao: TPosicao)
      begin
        LResposta.Responder(APosicao);
      end);
end;

end.
