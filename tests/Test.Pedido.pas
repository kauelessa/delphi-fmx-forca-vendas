unit Test.Pedido;

interface

uses
  System.SysUtils, System.Classes, DUnitX.TestFramework, Infra.Conexao, Infra.Plataforma, Model.Produto,
  Model.Pedido, Repository.Pedido, Repository.Cliente, Repository.Visita, Service.Pedido, Service.Cliente,
  Service.Visita, Test.Fakes;

type
  [TestFixture]
  TTestPedido = class
  private
    FConexao: IConexao;
    FPedidos: IPedidoRepository;
    FClientes: IClienteRepository;
    FGps: TLocalizacaoFake;
    FGpsRef: ILocalizacao;
    FService: TPedidoService;
    FClienteService: TClienteService;
    function Produto(AId: Integer; const ADescricao: string; APreco: Currency): TProduto;
    function Montagem: TPedidoEmMontagem;
    function Gravar(AMontagem: TPedidoEmMontagem): TPedido;
    function NovoClienteNoBanco(const ANome: string; AIdServidor: Integer; ATemLocal: Boolean;
      ALat, ALon: Double): Integer;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;
    [Test]
    procedure Montagem_ItemRepetidoSoma;
    [Test]
    procedure Montagem_QuantidadeZero_Recusa;
    [Test]
    procedure Montagem_TotalComCentavos;
    [Test]
    procedure Gravar_ComPosicao_GuardaLocalEPendente;
    [Test]
    procedure Gravar_SemPosicaoNoTempoLimite_GravaSemLocal;
    [Test]
    procedure Gravar_SemItens_Recusa;
    [Test]
    procedure Reabrir_Enviado_Recusa;
    [Test]
    procedure Reabrir_Recusado_MantemUuid;
    [Test]
    procedure CodigoLido_QrDeProduto;
    [Test]
    procedure CodigoLido_Ean;
    [Test]
    procedure CodigoLido_Lixo;
    [Test]
    procedure CodigoLido_EanComDigitoVerificadorErrado_Invalido;
    [Test]
    procedure CodigoLido_Ean8Valido;
    [Test]
    procedure CodigoLido_EansDoCatalogo_Validos;
    [Test]
    procedure ClienteNovo_DocumentoInvalido_Recusa;
    [Test]
    procedure ClienteNovo_GravaPendenteComUuidELocal;
    [Test]
    procedure UsarMinhaLocalizacao_ClienteDoServidor_MarcaPendente;
    [Test]
    procedure ListarPorDistancia_MaisPertoPrimeiro_SemLocalNoFim;
    [Test]
    procedure CheckIn_GravaVisitaPendenteComMotivo;
  end;

  [TestFixture]
  TTestGeo = class
  public
    [Test]
    procedure Distancia_SaoPauloRio;
    [Test]
    procedure Distancia_MesmoPonto_Zero;
  end;

implementation

uses
  System.Generics.Collections, Infra.Migracao, Model.Sync, Model.Cliente, Model.Visita, Model.Geo,
  Model.CodigoLido, Model.Excecoes;

procedure EsperarAte(const ACondicao: TFunc<Boolean>; AMs: Integer = 3000);
var
  LFim: Cardinal;
begin
  // os callbacks de GPS chegam por TThread.Queue: no console é preciso processar a fila
  LFim := TThread.GetTickCount + Cardinal(AMs);
  while not ACondicao() and (TThread.GetTickCount < LFim) do
    CheckSynchronize(10);
end;

{ TTestPedido }

procedure TTestPedido.Setup;
begin
  FConexao := TConexaoSQLite.Create(':memory:');
  TMigrador.Aplicar(FConexao, ScriptsEmbutidos);
  FPedidos := TPedidoRepository.Create(FConexao);
  FClientes := TClienteRepository.Create(FConexao);
  FGps := TLocalizacaoFake.Create;
  FGpsRef := FGps;
  FService := TPedidoService.Create(FPedidos, FGpsRef, 200);
  FClienteService := TClienteService.Create(FClientes);
end;

procedure TTestPedido.TearDown;
begin
  FClienteService.Free;
  FService.Free;
  FGpsRef := nil;
  FPedidos := nil;
  FClientes := nil;
  FConexao := nil;
end;

function TTestPedido.Produto(AId: Integer; const ADescricao: string; APreco: Currency): TProduto;
begin
  Result := TProduto.Create;
  Result.Id := AId;
  Result.Descricao := ADescricao;
  Result.Preco := APreco;
end;

function TTestPedido.NovoClienteNoBanco(const ANome: string; AIdServidor: Integer; ATemLocal: Boolean;
  ALat, ALon: Double): Integer;
var
  C: TCliente;
begin
  C := TCliente.Create;
  try
    C.Nome := ANome;
    C.IdServidor := AIdServidor;
    C.TemLocal := ATemLocal;
    C.Latitude := ALat;
    C.Longitude := ALon;
    FClientes.Gravar(C);
    Result := C.IdLocal;
  finally
    C.Free;
  end;
end;

function TTestPedido.Montagem: TPedidoEmMontagem;
var
  P: TProduto;
begin
  Result := TPedidoEmMontagem.Create;
  Result.ClienteIdLocal := NovoClienteNoBanco('Bar do Zé', 5, False, 0, 0);
  Result.ClienteNome := 'Bar do Zé';
  P := Produto(1, 'Teclado mecânico', 349.9);
  try
    Result.Adicionar(P, 2);
  finally
    P.Free;
  end;
end;

function TTestPedido.Gravar(AMontagem: TPedidoEmMontagem): TPedido;
var
  LIdLocal: Integer;
begin
  LIdLocal := 0;
  FService.Gravar(AMontagem, 'Entregar pela manhã', nil,
    procedure(APedido: TPedido)
    begin
      LIdLocal := APedido.IdLocal;
    end);
  EsperarAte(function: Boolean begin Result := LIdLocal > 0; end);
  Assert.IsTrue(LIdLocal > 0, 'o pedido não foi gravado');
  Result := FPedidos.Obter(LIdLocal);
end;

procedure TTestPedido.Montagem_ItemRepetidoSoma;
var
  M: TPedidoEmMontagem;
  P: TProduto;
begin
  M := Montagem;
  P := Produto(1, 'Teclado mecânico', 349.9);
  try
    M.Adicionar(P, 3);
    Assert.AreEqual(1, Integer(M.Itens.Count));
    Assert.AreEqual(5, M.Itens[0].Quantidade);
  finally
    P.Free;
    M.Free;
  end;
end;

procedure TTestPedido.Montagem_QuantidadeZero_Recusa;
var
  M: TPedidoEmMontagem;
  P: TProduto;
begin
  M := Montagem;
  P := Produto(2, 'Mouse', 10);
  try
    Assert.WillRaise(procedure begin M.Adicionar(P, 0); end, EValidacao);
    Assert.WillRaise(procedure begin M.Alterar(0, -1); end, EValidacao);
  finally
    P.Free;
    M.Free;
  end;
end;

procedure TTestPedido.Montagem_TotalComCentavos;
var
  M: TPedidoEmMontagem;
  P: TProduto;
begin
  M := TPedidoEmMontagem.Create;
  try
    P := Produto(3, 'Caneta', 19.9);
    try
      M.Adicionar(P, 3);
    finally
      P.Free;
    end;
    P := Produto(4, 'Clipe', 0.05);
    try
      M.Adicionar(P, 1);
    finally
      P.Free;
    end;
    Assert.AreEqual(Currency(59.75), M.Total);
  finally
    M.Free;
  end;
end;

procedure TTestPedido.Gravar_ComPosicao_GuardaLocalEPendente;
var
  M: TPedidoEmMontagem;
  P: TPedido;
begin
  FGps.Posicao := TPosicao.Em(-23.5505, -46.6333, 9);
  M := Montagem;
  try
    P := Gravar(M);
    try
      Assert.IsTrue(P.TemLocal);
      Assert.AreEqual(-23.5505, P.Latitude, 0.000001);
      Assert.AreEqual(9.0, P.Precisao, 0.001);
      Assert.AreEqual(Ord(TSituacaoSync.Pendente), Ord(P.Situacao));
      Assert.AreEqual(36, P.Uuid.Length);
      Assert.AreEqual(Currency(699.8), P.ValorTotal);
      Assert.AreEqual('Entregar pela manhã', P.Observacao);
    finally
      P.Free;
    end;
  finally
    M.Free;
  end;
end;

procedure TTestPedido.Gravar_SemPosicaoNoTempoLimite_GravaSemLocal;
var
  M: TPedidoEmMontagem;
  P: TPedido;
begin
  // GPS que nunca responde não pode travar a venda
  FGps.NuncaResponde := True;
  M := Montagem;
  try
    P := Gravar(M);
    try
      Assert.IsFalse(P.TemLocal);
      Assert.AreEqual(Ord(TSituacaoSync.Pendente), Ord(P.Situacao));
    finally
      P.Free;
    end;
  finally
    M.Free;
  end;
end;

procedure TTestPedido.Gravar_SemItens_Recusa;
var
  M: TPedidoEmMontagem;
begin
  M := TPedidoEmMontagem.Create;
  try
    M.ClienteIdLocal := NovoClienteNoBanco('Bar do Zé', 5, False, 0, 0);
    Assert.WillRaise(
      procedure
      begin
        FService.Gravar(M, '', nil, procedure(APedido: TPedido) begin end);
      end, EValidacao);
  finally
    M.Free;
  end;
end;

procedure TTestPedido.Reabrir_Enviado_Recusa;
var
  M: TPedidoEmMontagem;
  P: TPedido;
begin
  M := Montagem;
  try
    P := Gravar(M);
    try
      FPedidos.MarcarEnviado(P.IdLocal, 99, P.ValorTotal);
      Assert.WillRaise(procedure begin FService.Reabrir(P.IdLocal).Free; end, EValidacao);
    finally
      P.Free;
    end;
  finally
    M.Free;
  end;
end;

procedure TTestPedido.Reabrir_Recusado_MantemUuid;
var
  M, LReaberto: TPedidoEmMontagem;
  P, P2: TPedido;
  LProduto: TProduto;
begin
  M := Montagem;
  try
    P := Gravar(M);
    try
      FPedidos.MarcarRecusado(P.IdLocal, 'Estoque insuficiente');
      LReaberto := FService.Reabrir(P.IdLocal);
      try
        Assert.AreEqual(2, LReaberto.Itens[0].Quantidade);
        LReaberto.Alterar(0, 1);
        LProduto := Produto(2, 'Mouse sem fio', 129.9);
        try
          LReaberto.Adicionar(LProduto, 1);
        finally
          LProduto.Free;
        end;
        P2 := Gravar(LReaberto);
        try
          Assert.AreEqual(P.IdLocal, P2.IdLocal);
          Assert.AreEqual(P.Uuid, P2.Uuid);
          Assert.AreEqual(Ord(TSituacaoSync.Pendente), Ord(P2.Situacao));
          Assert.AreEqual('', P2.MotivoRecusa);
          Assert.AreEqual(2, Integer(P2.Itens.Count));
          Assert.AreEqual(Currency(479.8), P2.ValorTotal);
        finally
          P2.Free;
        end;
      finally
        LReaberto.Free;
      end;
    finally
      P.Free;
    end;
  finally
    M.Free;
  end;
end;

procedure TTestPedido.CodigoLido_QrDeProduto;
var
  L: TCodigoLido;
begin
  L := TCodigoLido.Interpretar(' produto:12 ');
  Assert.IsTrue(L.Valido);
  Assert.AreEqual(12, L.ProdutoId);
  Assert.AreEqual('', L.CodigoBarras);
end;

procedure TTestPedido.CodigoLido_Ean;
var
  L: TCodigoLido;
begin
  L := TCodigoLido.Interpretar('7891000000014');
  Assert.IsTrue(L.Valido);
  Assert.AreEqual(0, L.ProdutoId);
  Assert.AreEqual('7891000000014', L.CodigoBarras);
end;

procedure TTestPedido.CodigoLido_Lixo;
begin
  Assert.IsFalse(TCodigoLido.Interpretar('https://exemplo.com').Valido);
  Assert.IsFalse(TCodigoLido.Interpretar('produto:abc').Valido);
  Assert.IsFalse(TCodigoLido.Interpretar('').Valido);
end;

procedure TTestPedido.CodigoLido_EanComDigitoVerificadorErrado_Invalido;
begin
  // leitura ruim da câmera (um dígito trocado) não pode virar produto nem busca
  Assert.IsFalse(TCodigoLido.Interpretar('7891000000015').Valido);
  Assert.IsFalse(TCodigoLido.Interpretar('7891000000114').Valido);
end;

procedure TTestPedido.CodigoLido_Ean8Valido;
begin
  Assert.IsTrue(TCodigoLido.Interpretar('96385074').Valido);
  Assert.IsFalse(TCodigoLido.Interpretar('96385075').Valido);
end;

procedure TTestPedido.CodigoLido_EansDoCatalogo_Validos;
begin
  Assert.IsTrue(TCodigoLido.Interpretar('7891000000014').Valido);
  Assert.IsTrue(TCodigoLido.Interpretar('7891000000021').Valido);
  Assert.IsTrue(TCodigoLido.Interpretar('7891000000038').Valido);
end;

procedure TTestPedido.ClienteNovo_DocumentoInvalido_Recusa;
begin
  Assert.WillRaiseWithMessage(
    procedure
    begin
      FClienteService.Novo('Mercado Novo', '52998224724', '', '', TPosicao.Invalida).Free;
    end, EValidacao, 'CPF/CNPJ inválido.');
end;

procedure TTestPedido.ClienteNovo_GravaPendenteComUuidELocal;
var
  C, LLido: TCliente;
begin
  C := FClienteService.Novo('Mercado Novo', '529.982.247-25', 'compras@exemplo.com', '11999990000',
    TPosicao.Em(-23.55, -46.63, 12));
  try
    LLido := FClientes.ObterPorIdLocal(C.IdLocal);
    try
      Assert.AreEqual('52998224725', LLido.Documento);
      Assert.AreEqual(36, LLido.Uuid.Length);
      Assert.AreEqual(Ord(TSituacaoSync.Pendente), Ord(LLido.Situacao));
      Assert.IsTrue(LLido.TemLocal);
      Assert.IsFalse(LLido.LocalPendente, 'cliente novo leva o local no próprio envio');
    finally
      LLido.Free;
    end;
  finally
    C.Free;
  end;
end;

procedure TTestPedido.UsarMinhaLocalizacao_ClienteDoServidor_MarcaPendente;
var
  LId: Integer;
  LLido: TCliente;
begin
  LId := NovoClienteNoBanco('Bar do Zé', 5, False, 0, 0);
  FClienteService.UsarMinhaLocalizacao(LId, TPosicao.Em(-23.56, -46.64, 8));
  LLido := FClientes.ObterPorIdLocal(LId);
  try
    Assert.IsTrue(LLido.TemLocal);
    Assert.AreEqual(-23.56, LLido.Latitude, 0.000001);
    Assert.IsTrue(LLido.LocalPendente);
  finally
    LLido.Free;
  end;
end;

procedure TTestPedido.ListarPorDistancia_MaisPertoPrimeiro_SemLocalNoFim;
var
  L: TObjectList<TCliente>;
begin
  NovoClienteNoBanco('Longe', 1, True, -22.9068, -43.1729);  // Rio
  NovoClienteNoBanco('Sem local', 2, False, 0, 0);
  NovoClienteNoBanco('Perto', 3, True, -23.56, -46.64);      // São Paulo
  L := FClienteService.ListarPorDistancia('', TPosicao.Em(-23.5505, -46.6333, 10));
  try
    Assert.AreEqual('Perto', L[0].Nome);
    Assert.AreEqual('Longe', L[1].Nome);
    Assert.AreEqual('Sem local', L[2].Nome);
    Assert.IsTrue(L[0].Distancia < 2);
    Assert.AreEqual(-1.0, L[2].Distancia, 0.001);
  finally
    L.Free;
  end;
end;

procedure TTestPedido.CheckIn_GravaVisitaPendenteComMotivo;
var
  LVisitas: IVisitaRepository;
  LService: TVisitaService;
  LFeito: Boolean;
  L: TObjectList<TVisita>;
begin
  FGps.Posicao := TPosicao.Em(-23.5505, -46.6333, 9);
  LVisitas := TVisitaRepository.Create(FConexao);
  LService := TVisitaService.Create(LVisitas, FGpsRef, 200);
  try
    LFeito := False;
    LService.CheckIn(NovoClienteNoBanco('Bar do Zé', 5, False, 0, 0), TMotivoVisita.Preco, 'Achou caro',
      procedure(AVisita: TVisita)
      begin
        LFeito := True;
      end);
    EsperarAte(function: Boolean begin Result := LFeito; end);
    L := LVisitas.ListarPendentes;
    try
      Assert.AreEqual(1, Integer(L.Count));
      Assert.AreEqual('PRECO', L[0].Motivo.ToApi);
      Assert.IsTrue(L[0].TemLocal);
      Assert.AreEqual(36, L[0].Uuid.Length);
    finally
      L.Free;
    end;
  finally
    LService.Free;
  end;
end;

{ TTestGeo }

procedure TTestGeo.Distancia_SaoPauloRio;
begin
  // 360,7 km conferido fora do Delphi (haversine em Python com os mesmos pontos)
  Assert.AreEqual(360.7, DistanciaKm(-23.5505, -46.6333, -22.9068, -43.1729), 1.0);
end;

procedure TTestGeo.Distancia_MesmoPonto_Zero;
begin
  Assert.AreEqual(0.0, DistanciaKm(-23.5505, -46.6333, -23.5505, -46.6333), 0.0001);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestPedido);
  TDUnitX.RegisterTestFixture(TTestGeo);

end.
