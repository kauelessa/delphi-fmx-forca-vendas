unit Test.Repositorios;

interface

uses
  System.SysUtils, System.Generics.Collections, DUnitX.TestFramework, Infra.Conexao, Model.Sync, Model.Cliente, Model.Produto,
  Model.Pedido, Repository.Cliente, Repository.Produto, Repository.Pedido, Repository.Config;

type
  [TestFixture]
  TTestRepositorios = class
  private
    FConexao: IConexao;
    FClientes: IClienteRepository;
    FProdutos: IProdutoRepository;
    FPedidos: IPedidoRepository;
    function NovoCliente(const ANome: string): Integer;
    function NovoPedido(AClienteIdLocal: Integer; AData: TDateTime; AValor: Currency): TPedido;
    procedure Preparar(AConexao: IConexao);
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;
    [Test]
    procedure Pedido_GravaELeComItensEAssinatura;
    [Test]
    procedure Pendentes_SobrevivemAReabrirOBanco;
    [Test]
    procedure PedidoDoServidor_NaoMexeEmPedidoPendente;
    [Test]
    procedure PedidoDoServidor_Faturado_GuardaNota;
    [Test]
    procedure PedidoDoServidor_Desconhecido_InsereComoEnviado;
    [Test]
    procedure ClienteDoServidor_ServidorVence;
    [Test]
    procedure ClienteDoServidor_NaoApagaLocalPendente;
    [Test]
    procedure Produto_PorCodigoBarras;
    [Test]
    procedure Config_LerPadraoEGravar;
    [Test]
    procedure VendasPorDia_SomaSoPedidosNaoCancelados;
  end;

implementation

uses
  System.IOUtils, System.DateUtils, Infra.Migracao;

const
  PNG_8: array[0..7] of Byte = ($89, $50, $4E, $47, $0D, $0A, $1A, $0A);

procedure TTestRepositorios.Preparar(AConexao: IConexao);
begin
  FConexao := AConexao;
  TMigrador.Aplicar(FConexao, ScriptsEmbutidos);
  FClientes := TClienteRepository.Create(FConexao);
  FProdutos := TProdutoRepository.Create(FConexao);
  FPedidos := TPedidoRepository.Create(FConexao);
end;

procedure TTestRepositorios.Setup;
begin
  Preparar(TConexaoSQLite.Create(':memory:'));
end;

procedure TTestRepositorios.TearDown;
begin
  FPedidos := nil;
  FProdutos := nil;
  FClientes := nil;
  FConexao := nil;
end;

function TTestRepositorios.NovoCliente(const ANome: string): Integer;
var
  LCliente: TCliente;
begin
  LCliente := TCliente.Create;
  try
    LCliente.Nome := ANome;
    LCliente.Uuid := TGUID.NewGuid.ToString.ToLower.Replace('{', '').Replace('}', '');
    LCliente.Situacao := TSituacaoSync.Pendente;
    FClientes.Gravar(LCliente);
    Result := LCliente.IdLocal;
  finally
    LCliente.Free;
  end;
end;

function TTestRepositorios.NovoPedido(AClienteIdLocal: Integer; AData: TDateTime; AValor: Currency): TPedido;
var
  LItem: TPedidoItem;
begin
  Result := TPedido.Create;
  Result.Uuid := TGUID.NewGuid.ToString.ToLower.Replace('{', '').Replace('}', '');
  Result.ClienteIdLocal := AClienteIdLocal;
  Result.Data := AData;
  Result.ValorTotal := AValor;
  LItem := TPedidoItem.Create;
  Result.Itens.Add(LItem);
  LItem.ProdutoId := 1;
  LItem.Descricao := 'Teclado mecânico';
  LItem.Quantidade := 1;
  LItem.PrecoUnitario := AValor;
end;

procedure TTestRepositorios.Pedido_GravaELeComItensEAssinatura;
var
  LPedido, LLido: TPedido;
  LItem: TPedidoItem;
begin
  LPedido := NovoPedido(NovoCliente('Mercado Exemplo'), EncodeDateTime(2026, 11, 22, 14, 5, 0, 0), 699.8);
  try
    LItem := TPedidoItem.Create;
    LPedido.Itens.Add(LItem);
    LItem.ProdutoId := 2;
    LItem.Descricao := 'Mouse sem fio';
    LItem.Quantidade := 3;
    LItem.PrecoUnitario := 129.9;
    SetLength(LPedido.Assinatura, Length(PNG_8));
    Move(PNG_8[0], LPedido.Assinatura[0], Length(PNG_8));
    LPedido.Observacao := 'Entregar pela manhã';
    LPedido.TemLocal := True;
    LPedido.Latitude := -23.5505;
    LPedido.Longitude := -46.6333;
    LPedido.Precisao := 9;
    FPedidos.Gravar(LPedido);
    Assert.IsTrue(LPedido.IdLocal > 0);

    LLido := FPedidos.Obter(LPedido.IdLocal);
    try
      Assert.AreEqual(LPedido.Uuid, LLido.Uuid);
      Assert.AreEqual('Mercado Exemplo', LLido.ClienteNome);
      Assert.AreEqual(2, Integer(LLido.Itens.Count));
      Assert.AreEqual(3, LLido.Itens[1].Quantidade);
      Assert.AreEqual(Currency(129.9), LLido.Itens[1].PrecoUnitario);
      Assert.AreEqual(Currency(699.8), LLido.ValorTotal);
      Assert.AreEqual(Integer(Length(PNG_8)), Integer(Length(LLido.Assinatura)));
      Assert.AreEqual('Entregar pela manhã', LLido.Observacao);
      Assert.IsTrue(LLido.TemLocal);
      Assert.AreEqual(-23.5505, LLido.Latitude, 0.000001);
      Assert.AreEqual(Ord(TSituacaoSync.Pendente), Ord(LLido.Situacao));
      Assert.AreEqual('Pendente de envio', LLido.SituacaoTela);
      Assert.AreEqual(EncodeDateTime(2026, 11, 22, 14, 5, 0, 0), LLido.Data, OneSecond);
    finally
      LLido.Free;
    end;
  finally
    LPedido.Free;
  end;
end;

procedure TTestRepositorios.Pendentes_SobrevivemAReabrirOBanco;
var
  LArquivo: string;
  LPedido: TPedido;
  LLista: TObjectList<TPedido>;
begin
  // app fechado antes de sincronizar: o pedido continua lá ao abrir de novo
  LArquivo := TPath.Combine(TPath.GetTempPath, 'fv-' + TGUID.NewGuid.ToString + '.db');
  try
    TearDown;
    Preparar(TConexaoSQLite.Create(LArquivo));
    LPedido := NovoPedido(NovoCliente('Bar do Zé'), Now, 10);
    try
      FPedidos.Gravar(LPedido);
    finally
      LPedido.Free;
    end;
    TearDown;

    Preparar(TConexaoSQLite.Create(LArquivo));
    LLista := FPedidos.ListarPendentes;
    try
      Assert.AreEqual(1, Integer(LLista.Count));
    finally
      LLista.Free;
    end;
  finally
    TearDown;
    TFile.Delete(LArquivo);
  end;
end;

procedure TTestRepositorios.PedidoDoServidor_NaoMexeEmPedidoPendente;
var
  LLocal, LServidor, LLido: TPedido;
begin
  LLocal := NovoPedido(NovoCliente('Bar do Zé'), Now, 100);
  LServidor := TPedido.Create;
  try
    FPedidos.Gravar(LLocal);
    LServidor.Uuid := LLocal.Uuid;
    LServidor.IdServidor := 77;
    LServidor.ClienteIdLocal := LLocal.ClienteIdLocal;
    LServidor.Data := Now;
    LServidor.ValorTotal := 90;
    LServidor.Status := TStatusPedidoLocal.Cancelado;
    FPedidos.GravarDoServidor(LServidor);

    LLido := FPedidos.Obter(LLocal.IdLocal);
    try
      Assert.AreEqual(Ord(TSituacaoSync.Pendente), Ord(LLido.Situacao));
      Assert.AreEqual(Currency(100), LLido.ValorTotal);
      Assert.AreEqual(Ord(TStatusPedidoLocal.Aberto), Ord(LLido.Status));
      Assert.AreEqual(0, LLido.IdServidor);
    finally
      LLido.Free;
    end;
  finally
    LServidor.Free;
    LLocal.Free;
  end;
end;

procedure TTestRepositorios.PedidoDoServidor_Faturado_GuardaNota;
var
  LLocal, LServidor, LLido: TPedido;
begin
  LLocal := NovoPedido(NovoCliente('Bar do Zé'), Now, 100);
  LServidor := TPedido.Create;
  try
    FPedidos.Gravar(LLocal);
    FPedidos.MarcarEnviado(LLocal.IdLocal, 77, 98.5);
    LServidor.Uuid := LLocal.Uuid;
    LServidor.IdServidor := 77;
    LServidor.ValorTotal := 98.5;
    LServidor.NotaNumero := 1287;
    LServidor.NotaSerie := 1;
    LServidor.NotaChave := '35261111222333000181550010000012871000012870';
    FPedidos.GravarDoServidor(LServidor);

    LLido := FPedidos.Obter(LLocal.IdLocal);
    try
      Assert.AreEqual('Faturado (NF-e 1287)', LLido.SituacaoTela);
      Assert.AreEqual(Currency(98.5), LLido.ValorConfirmado);
      Assert.AreEqual(Currency(100), LLido.ValorTotal, 'o valor do aparelho fica para comparar');
    finally
      LLido.Free;
    end;
  finally
    LServidor.Free;
    LLocal.Free;
  end;
end;

procedure TTestRepositorios.PedidoDoServidor_Desconhecido_InsereComoEnviado;
var
  LServidor: TPedido;
  LLista: TObjectList<TPedido>;
begin
  // app reinstalado: os pedidos do vendedor voltam da API só com o cabeçalho
  LServidor := TPedido.Create;
  try
    LServidor.IdServidor := 31;
    LServidor.Uuid := '';
    LServidor.ClienteIdLocal := NovoCliente('Bar do Zé');
    LServidor.Data := Now;
    LServidor.ValorTotal := 50;
    FPedidos.GravarDoServidor(LServidor);
  finally
    LServidor.Free;
  end;
  LLista := FPedidos.Listar;
  try
    Assert.AreEqual(1, Integer(LLista.Count));
    Assert.AreEqual('Enviado', LLista[0].SituacaoTela);
  finally
    LLista.Free;
  end;
  LLista := FPedidos.ListarPendentes;
  try
    Assert.AreEqual(0, Integer(LLista.Count));
  finally
    LLista.Free;
  end;
end;

procedure TTestRepositorios.ClienteDoServidor_ServidorVence;
var
  LCliente, LLido: TCliente;
begin
  LCliente := TCliente.Create;
  try
    LCliente.IdServidor := 5;
    LCliente.Nome := 'A';
    FClientes.GravarDoServidor(LCliente);
    LCliente.Nome := 'B';
    LCliente.IdLocal := 0;
    FClientes.GravarDoServidor(LCliente);
  finally
    LCliente.Free;
  end;
  LLido := FClientes.ObterPorIdServidor(5);
  try
    Assert.AreEqual('B', LLido.Nome);
  finally
    LLido.Free;
  end;
end;

procedure TTestRepositorios.ClienteDoServidor_NaoApagaLocalPendente;
var
  LCliente, LLido: TCliente;
  LIdLocal: Integer;
begin
  // localização marcada no aparelho e ainda não enviada não pode ser trocada pela antiga do servidor
  LCliente := TCliente.Create;
  try
    LCliente.IdServidor := 5;
    LCliente.Nome := 'Bar do Zé';
    FClientes.GravarDoServidor(LCliente);
  finally
    LCliente.Free;
  end;
  LLido := FClientes.ObterPorIdServidor(5);
  try
    LIdLocal := LLido.IdLocal;
  finally
    LLido.Free;
  end;
  LLido := FClientes.ObterPorIdLocal(LIdLocal);
  try
    LLido.TemLocal := True;
    LLido.Latitude := -23.5;
    LLido.Longitude := -46.6;
    LLido.LocalPendente := True;
    FClientes.Gravar(LLido);
  finally
    LLido.Free;
  end;
  LCliente := TCliente.Create;
  try
    LCliente.IdServidor := 5;
    LCliente.Nome := 'Bar do Zé';
    FClientes.GravarDoServidor(LCliente);
  finally
    LCliente.Free;
  end;
  LLido := FClientes.ObterPorIdLocal(LIdLocal);
  try
    Assert.IsTrue(LLido.TemLocal);
    Assert.AreEqual(-23.5, LLido.Latitude, 0.000001);
    Assert.IsTrue(LLido.LocalPendente);
  finally
    LLido.Free;
  end;
end;

procedure TTestRepositorios.Produto_PorCodigoBarras;
var
  LProduto, LLido: TProduto;
begin
  LProduto := TProduto.Create;
  try
    LProduto.Id := 1;
    LProduto.Descricao := 'Teclado mecânico';
    LProduto.Preco := 349.9;
    LProduto.Estoque := 14;
    LProduto.CodigoBarras := '7891000000014';
    LProduto.Ativo := True;
    FProdutos.GravarDoServidor(LProduto);
  finally
    LProduto.Free;
  end;
  LLido := FProdutos.ObterPorCodigoBarras('7891000000014');
  try
    Assert.IsNotNull(LLido);
    Assert.AreEqual(1, LLido.Id);
    Assert.AreEqual(Currency(349.9), LLido.Preco);
  finally
    LLido.Free;
  end;
  Assert.IsNull(FProdutos.ObterPorCodigoBarras('7891000000099'));
end;

procedure TTestRepositorios.Config_LerPadraoEGravar;
var
  LConfig: IConfigRepository;
begin
  LConfig := TConfigRepository.Create(FConexao);
  Assert.AreEqual('http://localhost:9000', LConfig.Ler('UrlApi', 'http://localhost:9000'));
  LConfig.Gravar('UrlApi', 'http://192.168.0.10:9000');
  LConfig.Gravar('UrlApi', 'http://192.168.0.20:9000');
  Assert.AreEqual('http://192.168.0.20:9000', LConfig.Ler('UrlApi', ''));
end;

procedure TTestRepositorios.VendasPorDia_SomaSoPedidosNaoCancelados;
var
  LCliente: Integer;
  LPedido: TPedido;
  LDias: TArray<TVendaDia>;
  LHoje: TDate;
begin
  LHoje := Date;
  LCliente := NovoCliente('Bar do Zé');
  for LPedido in [NovoPedido(LCliente, LHoje + EncodeTime(10, 0, 0, 0), 100),
                  NovoPedido(LCliente, LHoje + EncodeTime(11, 0, 0, 0), 50),
                  NovoPedido(LCliente, LHoje - 1 + EncodeTime(9, 0, 0, 0), 30)] do
    try
      FPedidos.Gravar(LPedido);
    finally
      LPedido.Free;
    end;
  LPedido := NovoPedido(LCliente, LHoje + EncodeTime(12, 0, 0, 0), 999);
  try
    LPedido.Status := TStatusPedidoLocal.Cancelado;
    FPedidos.Gravar(LPedido);
  finally
    LPedido.Free;
  end;

  LDias := FPedidos.VendasPorDia(LHoje - 6);
  Assert.AreEqual(2, Integer(Length(LDias)));
  Assert.AreEqual(LHoje - 1, LDias[0].Dia);
  Assert.AreEqual(Currency(30), LDias[0].Valor);
  Assert.AreEqual(LHoje, LDias[1].Dia);
  Assert.AreEqual(2, LDias[1].Quantidade);
  Assert.AreEqual(Currency(150), LDias[1].Valor);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestRepositorios);

end.
