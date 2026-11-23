unit Model.Pedido;

interface

uses
  System.SysUtils, System.Generics.Collections, Model.Sync;

type
  {$SCOPEDENUMS ON}
  TStatusPedidoLocal = (Aberto, Cancelado);
  {$SCOPEDENUMS OFF}

  TPedidoItem = class
  public
    IdLocal: Integer;
    ProdutoId: Integer;
    Descricao: string;
    Quantidade: Integer;
    PrecoUnitario: Currency;
    function Total: Currency;
  end;

  TPedido = class
  private
    FItens: TObjectList<TPedidoItem>;
  public
    IdLocal: Integer;
    IdServidor: Integer;
    Uuid: string;
    ClienteIdLocal: Integer;
    ClienteNome: string;       // só leitura (JOIN)
    Data: TDateTime;
    Status: TStatusPedidoLocal;
    ValorTotal: Currency;      // calculado no aparelho
    ValorConfirmado: Currency; // o que a API gravou (reprecificado); 0 = ainda não
    TemLocal: Boolean;
    Latitude: Double;
    Longitude: Double;
    Precisao: Double;
    Observacao: string;
    Assinatura: TBytes;        // PNG; vazio = sem assinatura
    NotaNumero: Integer;
    NotaSerie: Integer;
    NotaChave: string;
    Situacao: TSituacaoSync;
    MotivoRecusa: string;
    AtualizadoEm: string;
    constructor Create;
    destructor Destroy; override;
    /// O que o vendedor vê na lista: Pendente de envio, Enviado, Recusado, Faturado (NF-e 123), Cancelado.
    function SituacaoTela: string;
    property Itens: TObjectList<TPedidoItem> read FItens;
  end;

  TVendaDia = record
    Dia: TDate;
    Quantidade: Integer;
    Valor: Currency;
  end;

const
  STATUS_PEDIDO: array[TStatusPedidoLocal] of string = ('ABERTO', 'CANCELADO');

function StatusPedidoDeTexto(const ATexto: string): TStatusPedidoLocal;

implementation

function StatusPedidoDeTexto(const ATexto: string): TStatusPedidoLocal;
begin
  if SameText(ATexto, 'CANCELADO') then
    Result := TStatusPedidoLocal.Cancelado
  else
    Result := TStatusPedidoLocal.Aberto;
end;

function TPedidoItem.Total: Currency;
begin
  Result := Quantidade * PrecoUnitario;
end;

constructor TPedido.Create;
begin
  inherited;
  FItens := TObjectList<TPedidoItem>.Create(True);
  Situacao := TSituacaoSync.Pendente;
end;

destructor TPedido.Destroy;
begin
  FItens.Free;
  inherited;
end;

function TPedido.SituacaoTela: string;
begin
  if Status = TStatusPedidoLocal.Cancelado then
    Exit('Cancelado');
  if NotaNumero > 0 then
    Exit(Format('Faturado (NF-e %d)', [NotaNumero]));
  case Situacao of
    TSituacaoSync.Pendente: Result := 'Pendente de envio';
    TSituacaoSync.Recusado: Result := 'Recusado';
  else
    Result := 'Enviado';
  end;
end;

end.
