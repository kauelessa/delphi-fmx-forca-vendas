unit Infra.Localizacao;

// GPS pelo TLocationSensor, que existe nas duas plataformas (no Windows usa o serviço de
// localização do sistema). No Android pede a permissão na hora de usar.

interface

uses
  System.SysUtils, System.Sensors, System.Sensors.Components, Infra.Plataforma;

type
  TLocalizacaoSensor = class(TInterfacedObject, ILocalizacao)
  private
    FSensor: TLocationSensor;
    FCallback: TProc<TPosicao>;
    FPedido: Integer; // cada Obter tem um número; resposta de pedido antigo é ignorada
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
  System.Classes, System.Math, System.SyncObjs
  {$IFDEF ANDROID}, System.Types, System.Permissions{$ENDIF};

constructor TLocalizacaoSensor.Create;
begin
  inherited Create;
  FSensor := TLocationSensor.Create(nil);
  FSensor.Accuracy := 10;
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
