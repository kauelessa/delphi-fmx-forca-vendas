unit Infra.Localizacao;

// GPS pelo TLocationSensor, que existe nas duas plataformas (no Windows usa o serviço de
// localização do sistema). No Android pede a permissão na hora de usar.

interface

uses
  System.SysUtils, System.Sensors, System.Sensors.Components, Infra.Plataforma;

type
  /// Última posição válida e quando foi lida. O sensor só avisa quando chega posição nova;
  /// com o celular parado, a leitura seguinte nunca vem: a anterior (recente) serve.
  TUltimaPosicao = record
    Posicao: TPosicao;
    LidaEm: TDateTime;
    /// Posição inválida não apaga a válida.
    procedure Guardar(const APosicao: TPosicao; AAgora: TDateTime);
    function Vigente(AAgora: TDateTime; AIdadeMaxSegundos: Integer): Boolean;
  end;

  TLocalizacaoSensor = class(TInterfacedObject, ILocalizacao)
  private
    FSensor: TLocationSensor;
    FCallback: TProc<TPosicao>;
    FPedido: Integer; // cada Obter tem um número; resposta de pedido antigo é ignorada
    FUltima: TUltimaPosicao;
    procedure Ligar;
    procedure Responder(APedido: Integer; const APosicao: TPosicao);
    procedure LocalMudou(Sender: TObject; const AAnterior, ANova: TLocationCoord2D);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Obter(ATimeoutMs: Integer; const ACallback: TProc<TPosicao>);
  end;

implementation

uses
  System.Classes, System.Math, System.SyncObjs, System.DateUtils
  {$IFDEF ANDROID}, System.Types, System.Permissions{$ENDIF};

const
  // posição lida há mais que isto não serve para gravar um pedido (o vendedor pode ter andado)
  IDADE_MAXIMA_SEGUNDOS = 120;

{ TUltimaPosicao }

procedure TUltimaPosicao.Guardar(const APosicao: TPosicao; AAgora: TDateTime);
begin
  if not APosicao.Valida then
    Exit;
  Posicao := APosicao;
  LidaEm := AAgora;
end;

function TUltimaPosicao.Vigente(AAgora: TDateTime; AIdadeMaxSegundos: Integer): Boolean;
begin
  Result := Posicao.Valida and (SecondsBetween(AAgora, LidaEm) <= AIdadeMaxSegundos);
end;

{ TLocalizacaoSensor }

constructor TLocalizacaoSensor.Create;
begin
  inherited Create;
  FSensor := TLocationSensor.Create(nil);
  // 10 m pede GPS de satélite, que dentro de casa não responde; 100 m deixa o Android
  // usar rede + GPS e já basta para "perto do cliente"
  FSensor.Accuracy := 100;
  FSensor.OnLocationChanged := LocalMudou;
end;

destructor TLocalizacaoSensor.Destroy;
begin
  FSensor.Active := False;
  FSensor.Free;
  inherited;
end;

procedure TLocalizacaoSensor.Responder(APedido: Integer; const APosicao: TPosicao);
var
  LCallback: TProc<TPosicao>;
begin
  if (APedido <> FPedido) or not Assigned(FCallback) then
    Exit;
  LCallback := FCallback;
  FCallback := nil;
  FSensor.Active := False; // GPS ligado gasta bateria
  FUltima.Guardar(APosicao, Now);
  if APosicao.Valida then
    LCallback(APosicao)
  else if FUltima.Vigente(Now, IDADE_MAXIMA_SEGUNDOS) then
    LCallback(FUltima.Posicao) // o sensor não avisou de novo (parado) ou demorou: a anterior serve
  else
    LCallback(APosicao);
end;

procedure TLocalizacaoSensor.LocalMudou(Sender: TObject; const AAnterior, ANova: TLocationCoord2D);
var
  LPrecisao: Double;
begin
  LPrecisao := 0;
  if FSensor.Sensor <> nil then
    LPrecisao := FSensor.Sensor.ErrorRadius;
  if IsNan(LPrecisao) then
    LPrecisao := 0;
  Responder(FPedido, TPosicao.Em(ANova.Latitude, ANova.Longitude, LPrecisao));
end;

procedure TLocalizacaoSensor.Ligar;
begin
  try
    FSensor.Active := True;
  except
    Responder(FPedido, TPosicao.Invalida); // sem serviço de localização
  end;
end;

procedure TLocalizacaoSensor.Obter(ATimeoutMs: Integer; const ACallback: TProc<TPosicao>);
var
  LPedido: Integer;
begin
  LPedido := TInterlocked.Increment(FPedido);
  FCallback := ACallback;
  TThread.CreateAnonymousThread(
    procedure
    begin
      Sleep(ATimeoutMs);
      TThread.Queue(nil,
        procedure
        begin
          Responder(LPedido, TPosicao.Invalida);
        end);
    end).Start;

{$IFDEF ANDROID}
  PermissionsService.RequestPermissions(['android.permission.ACCESS_FINE_LOCATION',
    'android.permission.ACCESS_COARSE_LOCATION'],
    procedure(const APermissoes: TClassicStringDynArray; const AResultados: TClassicPermissionStatusDynArray)
    begin
      if (Length(AResultados) > 0) and (AResultados[0] = TPermissionStatus.Granted) then
        Ligar
      else
        Responder(LPedido, TPosicao.Invalida);
    end);
{$ELSE}
  Ligar;
{$ENDIF}
end;

end.
