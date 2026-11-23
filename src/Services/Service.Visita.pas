unit Service.Visita;

interface

uses
  System.SysUtils, System.Generics.Collections, Infra.Plataforma, Model.Visita, Repository.Visita;

type
  TVisitaService = class
  private
    FVisitas: IVisitaRepository;
    FLocalizacao: ILocalizacao;
    FTimeoutGpsMs: Integer;
  public
    constructor Create(AVisitas: IVisitaRepository; ALocalizacao: ILocalizacao; ATimeoutGpsMs: Integer = 15000);
    /// Visita sem venda, com o local automático. APronto recebe a visita gravada (o serviço libera).
    procedure CheckIn(AClienteIdLocal: Integer; AMotivo: TMotivoVisita; const AObservacao: string;
      const APronto: TProc<TVisita>);
    function Listar: TObjectList<TVisita>;
  end;

implementation

uses
  Model.Sync, Model.Uuid, Model.Excecoes;

constructor TVisitaService.Create(AVisitas: IVisitaRepository; ALocalizacao: ILocalizacao; ATimeoutGpsMs: Integer);
begin
  inherited Create;
  FVisitas := AVisitas;
  FLocalizacao := ALocalizacao;
  FTimeoutGpsMs := ATimeoutGpsMs;
end;

procedure TVisitaService.CheckIn(AClienteIdLocal: Integer; AMotivo: TMotivoVisita; const AObservacao: string;
  const APronto: TProc<TVisita>);
var
  LVisita: TVisita;
begin
  if AClienteIdLocal = 0 then
    raise EValidacao.Create('Escolha o cliente.');
  LVisita := TVisita.Create;
  LVisita.Uuid := NovoUuid;
  LVisita.ClienteIdLocal := AClienteIdLocal;
  LVisita.Data := Now;
  LVisita.Motivo := AMotivo;
  LVisita.Observacao := AObservacao.Trim;
  LVisita.Situacao := TSituacaoSync.Pendente;
  ObterPosicaoComLimite(FLocalizacao, FTimeoutGpsMs,
    procedure(APosicao: TPosicao)
    begin
      try
        LVisita.TemLocal := APosicao.Valida;
        LVisita.Latitude := APosicao.Latitude;
        LVisita.Longitude := APosicao.Longitude;
        LVisita.Precisao := APosicao.Precisao;
        FVisitas.Gravar(LVisita);
        APronto(LVisita);
      finally
        LVisita.Free;
      end;
    end);
end;

function TVisitaService.Listar: TObjectList<TVisita>;
begin
  Result := FVisitas.Listar;
end;

end.
