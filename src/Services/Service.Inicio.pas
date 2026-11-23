unit Service.Inicio;

interface

uses
  Model.Pedido, Repository.Pedido, Repository.Cliente, Repository.Visita;

type
  TResumoInicio = record
    QuantidadeHoje: Integer;
    ValorHoje: Currency;
    UltimosDias: TArray<TVendaDia>;  // 7 dias, do mais antigo para hoje, inclusive os sem venda
    Pendentes: Integer;              // pedidos, clientes e visitas ainda não enviados
    Recusados: Integer;
    Faturados: Integer;              // pedidos com NF-e nos últimos 7 dias
  end;

  TInicioService = class
  private
    FPedidos: IPedidoRepository;
    FClientes: IClienteRepository;
    FVisitas: IVisitaRepository;
  public
    constructor Create(APedidos: IPedidoRepository; AClientes: IClienteRepository; AVisitas: IVisitaRepository);
    function Resumo: TResumoInicio;
  end;

implementation

uses
  System.SysUtils, System.DateUtils, System.Generics.Collections, Model.Sync, Model.Cliente, Model.Visita;

constructor TInicioService.Create(APedidos: IPedidoRepository; AClientes: IClienteRepository;
  AVisitas: IVisitaRepository);
begin
  inherited Create;
  FPedidos := APedidos;
  FClientes := AClientes;
  FVisitas := AVisitas;
end;

function TInicioService.Resumo: TResumoInicio;
var
  LDias: TArray<TVendaDia>;
  LDia: TVendaDia;
  I: Integer;
  LPedidos: TObjectList<TPedido>;
  P: TPedido;
  LClientes: TObjectList<TCliente>;
  LVisitas: TObjectList<TVisita>;
begin
  Result := Default(TResumoInicio);
  SetLength(Result.UltimosDias, 7);
  for I := 0 to 6 do
    Result.UltimosDias[I].Dia := Date - 6 + I;
  LDias := FPedidos.VendasPorDia(Date - 6);
  for LDia in LDias do
  begin
    I := Trunc(LDia.Dia - (Date - 6));
    if (I >= 0) and (I <= 6) then
      Result.UltimosDias[I] := LDia;
  end;
  Result.QuantidadeHoje := Result.UltimosDias[6].Quantidade;
  Result.ValorHoje := Result.UltimosDias[6].Valor;

  // o volume de um vendedor cabe na memória; contar aqui evita uma consulta por indicador
  LPedidos := FPedidos.Listar;
  try
    for P in LPedidos do
    begin
      case P.Situacao of
        TSituacaoSync.Pendente: Inc(Result.Pendentes);
        TSituacaoSync.Recusado: Inc(Result.Recusados);
      end;
      if (P.NotaNumero > 0) and (P.Data >= Date - 6) then
        Inc(Result.Faturados);
    end;
  finally
    LPedidos.Free;
  end;
  LClientes := FClientes.ListarPendentes;
  try
    Inc(Result.Pendentes, LClientes.Count);
  finally
    LClientes.Free;
  end;
  LVisitas := FVisitas.ListarPendentes;
  try
    Inc(Result.Pendentes, LVisitas.Count);
  finally
    LVisitas.Free;
  end;
end;

end.
