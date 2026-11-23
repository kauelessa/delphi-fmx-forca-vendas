unit Service.Pedido;

interface

uses
  System.SysUtils, System.Generics.Collections, Infra.Plataforma, Model.Produto, Model.Pedido,
  Repository.Pedido;

type
  /// Pedido em digitação (passos Cliente → Itens → Conferir). Nada vai para o banco até Gravar.
  TPedidoEmMontagem = class
  private
    FItens: TObjectList<TPedidoItem>;
  public
    IdLocal: Integer;    // <> 0 quando é um pedido pendente/recusado reaberto
    Uuid: string;        // mantido na reabertura: o reenvio não pode virar outro pedido na API
    ClienteIdLocal: Integer;
    ClienteNome: string;
    Observacao: string;
    Assinatura: TBytes;
    constructor Create;
    destructor Destroy; override;
    /// Produto repetido soma na quantidade.
    procedure Adicionar(AProduto: TProduto; AQuantidade: Integer);
    procedure Alterar(AIndice, AQuantidade: Integer);
    procedure Remover(AIndice: Integer);
    function Total: Currency;
    property Itens: TObjectList<TPedidoItem> read FItens;
  end;

  TPedidoService = class
  private
    FPedidos: IPedidoRepository;
    FLocalizacao: ILocalizacao;
    FTimeoutGpsMs: Integer;
  public
    constructor Create(APedidos: IPedidoRepository; ALocalizacao: ILocalizacao; ATimeoutGpsMs: Integer = 15000);
    /// Pega a posição (até o tempo limite) e grava PENDENTE. APronto recebe o pedido gravado
    /// na thread principal; o serviço libera o objeto depois.
    procedure Gravar(AMontagem: TPedidoEmMontagem; const AObservacao: string; const AAssinatura: TBytes;
      const APronto: TProc<TPedido>);
    /// Só pedido pendente ou recusado volta para edição.
    function Reabrir(AIdLocal: Integer): TPedidoEmMontagem;
    function Listar: TObjectList<TPedido>;
    function Obter(AIdLocal: Integer): TPedido;
  end;

implementation

uses
  Model.Sync, Model.Uuid, Model.Excecoes;

{ TPedidoEmMontagem }

constructor TPedidoEmMontagem.Create;
begin
  inherited;
  FItens := TObjectList<TPedidoItem>.Create(True);
end;

destructor TPedidoEmMontagem.Destroy;
begin
  FItens.Free;
  inherited;
end;

procedure TPedidoEmMontagem.Adicionar(AProduto: TProduto; AQuantidade: Integer);
var
  LItem: TPedidoItem;
begin
  if AQuantidade <= 0 then
    raise EValidacao.Create('A quantidade precisa ser maior que zero.');
  for LItem in FItens do
    if LItem.ProdutoId = AProduto.Id then
    begin
      Inc(LItem.Quantidade, AQuantidade);
      Exit;
    end;
  LItem := TPedidoItem.Create;
  FItens.Add(LItem);
  LItem.ProdutoId := AProduto.Id;
  LItem.Descricao := AProduto.Descricao;
  LItem.Quantidade := AQuantidade;
  LItem.PrecoUnitario := AProduto.Preco;
end;

procedure TPedidoEmMontagem.Alterar(AIndice, AQuantidade: Integer);
begin
  if AQuantidade <= 0 then
    raise EValidacao.Create('A quantidade precisa ser maior que zero. Para tirar o item, use Remover.');
  FItens[AIndice].Quantidade := AQuantidade;
end;

procedure TPedidoEmMontagem.Remover(AIndice: Integer);
begin
  FItens.Delete(AIndice);
end;

function TPedidoEmMontagem.Total: Currency;
var
  LItem: TPedidoItem;
begin
  Result := 0;
  for LItem in FItens do
    Result := Result + LItem.Total;
end;

{ TPedidoService }

constructor TPedidoService.Create(APedidos: IPedidoRepository; ALocalizacao: ILocalizacao; ATimeoutGpsMs: Integer);
begin
  inherited Create;
  FPedidos := APedidos;
  FLocalizacao := ALocalizacao;
  FTimeoutGpsMs := ATimeoutGpsMs;
end;

procedure TPedidoService.Gravar(AMontagem: TPedidoEmMontagem; const AObservacao: string; const AAssinatura: TBytes;
  const APronto: TProc<TPedido>);
var
  LPedido: TPedido;
  LItem, LCopia: TPedidoItem;
begin
  if AMontagem.ClienteIdLocal = 0 then
    raise EValidacao.Create('Escolha o cliente.');
  if AMontagem.Itens.Count = 0 then
    raise EValidacao.Create('Inclua ao menos um item.');

  // copia já: a tela pode liberar a montagem enquanto o GPS responde
  LPedido := TPedido.Create;
  LPedido.IdLocal := AMontagem.IdLocal;
  LPedido.Uuid := AMontagem.Uuid;
  if LPedido.Uuid = '' then
    LPedido.Uuid := NovoUuid;
  LPedido.ClienteIdLocal := AMontagem.ClienteIdLocal;
  LPedido.ClienteNome := AMontagem.ClienteNome;
  LPedido.Data := Now;
  LPedido.Observacao := AObservacao.Trim;
  LPedido.Assinatura := Copy(AAssinatura);
  LPedido.ValorTotal := AMontagem.Total;
  LPedido.Situacao := TSituacaoSync.Pendente;
  for LItem in AMontagem.Itens do
  begin
    LCopia := TPedidoItem.Create;
    LPedido.Itens.Add(LCopia);
    LCopia.ProdutoId := LItem.ProdutoId;
    LCopia.Descricao := LItem.Descricao;
    LCopia.Quantidade := LItem.Quantidade;
    LCopia.PrecoUnitario := LItem.PrecoUnitario;
  end;

  ObterPosicaoComLimite(FLocalizacao, FTimeoutGpsMs,
    procedure(APosicao: TPosicao)
    begin
      try
        LPedido.TemLocal := APosicao.Valida;
        LPedido.Latitude := APosicao.Latitude;
        LPedido.Longitude := APosicao.Longitude;
        LPedido.Precisao := APosicao.Precisao;
        FPedidos.Gravar(LPedido);
        APronto(LPedido);
      finally
        LPedido.Free;
      end;
    end);
end;

function TPedidoService.Reabrir(AIdLocal: Integer): TPedidoEmMontagem;
var
  LPedido: TPedido;
  LItem, LCopia: TPedidoItem;
begin
  LPedido := FPedidos.Obter(AIdLocal);
  if LPedido = nil then
    raise EValidacao.Create('Pedido não encontrado.');
  try
    if not (LPedido.Situacao in [TSituacaoSync.Pendente, TSituacaoSync.Recusado]) then
      raise EValidacao.Create('Só pedido pendente de envio ou recusado pode ser alterado.');
    Result := TPedidoEmMontagem.Create;
    Result.IdLocal := LPedido.IdLocal;
    Result.Uuid := LPedido.Uuid;
    Result.ClienteIdLocal := LPedido.ClienteIdLocal;
    Result.ClienteNome := LPedido.ClienteNome;
    Result.Observacao := LPedido.Observacao;
    Result.Assinatura := LPedido.Assinatura;
    for LItem in LPedido.Itens do
    begin
      LCopia := TPedidoItem.Create;
      Result.Itens.Add(LCopia);
      LCopia.ProdutoId := LItem.ProdutoId;
      LCopia.Descricao := LItem.Descricao;
      LCopia.Quantidade := LItem.Quantidade;
      LCopia.PrecoUnitario := LItem.PrecoUnitario;
    end;
  finally
    LPedido.Free;
  end;
end;

function TPedidoService.Listar: TObjectList<TPedido>;
begin
  Result := FPedidos.Listar;
end;

function TPedidoService.Obter(AIdLocal: Integer): TPedido;
begin
  Result := FPedidos.Obter(AIdLocal);
end;

end.
