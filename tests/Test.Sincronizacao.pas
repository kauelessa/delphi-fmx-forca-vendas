unit Test.Sincronizacao;

interface

uses
  System.SysUtils, System.Classes, System.SyncObjs, DUnitX.TestFramework, Infra.Conexao, Infra.Http,
  Infra.ApiCliente, Model.Cliente, Model.Pedido, Repository.Cliente, Repository.Produto, Repository.Pedido,
  Repository.Visita, Repository.Sessao, Service.Sincronizacao, Test.Fakes;

type
  [TestFixture]
  TTestSincronizacao = class
  private
    FConexao: IConexao;
    FHttp: THttpFake;
    FApi: IApiCliente;
    FClientes: IClienteRepository;
    FProdutos: IProdutoRepository;
    FPedidos: IPedidoRepository;
    FVisitas: IVisitaRepository;
    FSessoes: ISessaoRepository;
    FSync: TSincronizacaoService;
    function NovoCliente(const ANome: string; AIdServidor: Integer): Integer;
    function NovoPedido(AClienteIdLocal: Integer; const AUuid: string = ''): Integer;
    function Pedido(AIdLocal: Integer): TPedido;
    procedure ListasVazias;
    procedure Entrar;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;
    [Test]
    procedure Enviar_ClienteNovoAntesDoPedido;
    [Test]
    procedure Enviar_PedidoDeClienteSemIdServidor_Espera;
    [Test]
    procedure Enviar_RecusaNaoParaAFila;
    [Test]
    procedure Enviar_RedeCaiNoMeio_MantemPendentes;
    [Test]
    procedure Enviar_ReenvioComMesmoUuid_200_NaoDuplica;
    [Test]
    procedure Enviar_LocalizacaoDeClienteExistente;
    [Test]
    procedure Receber_UsaMarcaDoServidor;
    [Test]
    procedure Receber_Paginado_GravaMarcaSoNoFim;
    [Test]
    procedure Receber_PedidoFaturado_AtualizaNota;
    [Test]
    procedure Receber_NaoSobrescrevePedidoPendente;
    [Test]
    procedure Sincronizar_TokenExpiraNoMeio_RenovaESegue;
    [Test]
    procedure Sincronizar_RenovacaoRecusada_ParaSemPerderPendentes;
    [Test]
    procedure Sincronizar_DuasVezesAoMesmoTempo_SoUmaRoda;
  end;

implementation

uses
  System.Generics.Collections, System.NetEncoding, Infra.Migracao, Model.Sync, Model.Uuid;

const
  SERVIDOR_EM = '2026-11-22T20:00:00.000-03:00';

function Pagina(const ADados: string; ATotal: Integer; const AServidorEm: string = SERVIDOR_EM;
  APagina: Integer = 1): string;
begin
  Result := Format('{"dados":[%s],"pagina":%d,"limite":100,"total":%d,"servidorEm":"%s"}',
    [ADados, APagina, ATotal, AServidorEm]);
end;

procedure TTestSincronizacao.Setup;
begin
  FConexao := TConexaoSQLite.Create(':memory:');
  TMigrador.Aplicar(FConexao, ScriptsEmbutidos);
  FHttp := THttpFake.Create;
  FApi := TApiCliente.Create(FHttp, URL_TESTE);
  FClientes := TClienteRepository.Create(FConexao);
  FProdutos := TProdutoRepository.Create(FConexao);
  FPedidos := TPedidoRepository.Create(FConexao);
  FVisitas := TVisitaRepository.Create(FConexao);
  FSessoes := TSessaoRepository.Create(FConexao);
  FSync := TSincronizacaoService.Create(FApi, FClientes, FProdutos, FPedidos, FVisitas, FSessoes);
end;

procedure TTestSincronizacao.TearDown;
begin
  FSync.Free;
  FApi := nil;
  FClientes := nil;
  FProdutos := nil;
  FPedidos := nil;
  FVisitas := nil;
  FSessoes := nil;
  FConexao := nil;
end;

procedure TTestSincronizacao.ListasVazias;
begin
  FHttp.Rotear('GET /', function(C: THttpChamada): THttpResposta begin Result := Resposta(200, Pagina('', 0)); end);
end;

procedure TTestSincronizacao.Entrar;
begin
  FHttp.Responder(200, Format('{"token":"t1","refreshToken":"r1"}', []));
  FApi.Entrar('ana', 'ana123', '');
end;

function TTestSincronizacao.NovoCliente(const ANome: string; AIdServidor: Integer): Integer;
var
  C: TCliente;
begin
  C := TCliente.Create;
  try
    C.Nome := ANome;
    C.Documento := '52998224725';
    C.IdServidor := AIdServidor;
    if AIdServidor = 0 then
    begin
      C.Uuid := NovoUuid;
      C.Situacao := TSituacaoSync.Pendente;
    end;
    FClientes.Gravar(C);
    Result := C.IdLocal;
  finally
    C.Free;
  end;
end;

function TTestSincronizacao.NovoPedido(AClienteIdLocal: Integer; const AUuid: string): Integer;
var
  P: TPedido;
  I: TPedidoItem;
begin
  P := TPedido.Create;
  try
    P.Uuid := AUuid;
    if P.Uuid = '' then
      P.Uuid := NovoUuid;
    P.ClienteIdLocal := AClienteIdLocal;
    P.Data := Now;
    P.ValorTotal := 699.8;
    I := TPedidoItem.Create;
    P.Itens.Add(I);
    I.ProdutoId := 1;
    I.Descricao := 'Teclado mecânico';
    I.Quantidade := 2;
    I.PrecoUnitario := 349.9;
    FPedidos.Gravar(P);
    Result := P.IdLocal;
  finally
    P.Free;
  end;
end;

function TTestSincronizacao.Pedido(AIdLocal: Integer): TPedido;
begin
  Result := FPedidos.Obter(AIdLocal);
end;

procedure TTestSincronizacao.Enviar_ClienteNovoAntesDoPedido;
var
  LPed: Integer;
  P: TPedido;
  R: TResultadoSync;
begin
  ListasVazias;
  LPed := NovoPedido(NovoCliente('Mercado Novo', 0));
  FHttp.Rotear('POST /clientes', function(C: THttpChamada): THttpResposta
    begin Result := Resposta(201, '{"id":50,"nome":"Mercado Novo"}'); end);
  FHttp.Rotear('POST /pedidos', function(C: THttpChamada): THttpResposta
    begin Result := Resposta(201, '{"id":70,"valorTotal":689.8}'); end);

  R := FSync.Sincronizar(nil);
  Assert.AreEqual('', R.Erro);
  Assert.StartsWith('POST /clientes, POST /pedidos', FHttp.Rotas);
  Assert.Contains(FHttp.Chamadas[1].Corpo, '"clienteId":50');
  Assert.Contains(FHttp.Chamadas[1].Corpo, '"produtoId":1');
  Assert.Contains(FHttp.Chamadas[1].Corpo, '"quantidade":2');
  P := Pedido(LPed);
  try
    Assert.AreEqual('Enviado', P.SituacaoTela);
    Assert.AreEqual(70, P.IdServidor);
    Assert.AreEqual(Currency(689.8), P.ValorConfirmado);
  finally
    P.Free;
  end;
end;

procedure TTestSincronizacao.Enviar_PedidoDeClienteSemIdServidor_Espera;
var
  LPed: Integer;
  P: TPedido;
begin
  ListasVazias;
  LPed := NovoPedido(NovoCliente('Mercado Novo', 0));
  FHttp.Rotear('POST /clientes', function(C: THttpChamada): THttpResposta
    begin Result := Resposta(422, '{"erro":"CPF/CNPJ já cadastrado."}'); end);
  FSync.Sincronizar(nil);
  Assert.DoesNotContain(FHttp.Rotas, 'POST /pedidos');
  P := Pedido(LPed);
  try
    Assert.AreEqual('Pendente de envio', P.SituacaoTela);
  finally
    P.Free;
  end;
end;

procedure TTestSincronizacao.Enviar_RecusaNaoParaAFila;
var
  LCli, P1, P2, LChamada: Integer;
  P: TPedido;
  R: TResultadoSync;
begin
  ListasVazias;
  LCli := NovoCliente('Bar do Zé', 5);
  P1 := NovoPedido(LCli);
  P2 := NovoPedido(LCli);
  LChamada := 0;
  FHttp.Rotear('POST /pedidos', function(C: THttpChamada): THttpResposta
    begin
      Inc(LChamada);
      if LChamada = 1 then
        Result := Resposta(422, '{"erro":"Estoque insuficiente para Teclado mecânico."}')
      else
        Result := Resposta(201, '{"id":71,"valorTotal":699.8}');
    end);
  R := FSync.Sincronizar(nil);
  Assert.AreEqual(1, R.Recusados);
  Assert.AreEqual(1, R.Enviados);
  P := Pedido(P1);
  try
    Assert.AreEqual('Recusado', P.SituacaoTela);
    Assert.AreEqual('Estoque insuficiente para Teclado mecânico.', P.MotivoRecusa);
  finally
    P.Free;
  end;
  P := Pedido(P2);
  try
    Assert.AreEqual('Enviado', P.SituacaoTela);
  finally
    P.Free;
  end;
end;

procedure TTestSincronizacao.Enviar_RedeCaiNoMeio_MantemPendentes;
var
  LCli, P1, P2, LChamada: Integer;
  P: TPedido;
  R: TResultadoSync;
begin
  ListasVazias;
  LCli := NovoCliente('Bar do Zé', 5);
  P1 := NovoPedido(LCli);
  P2 := NovoPedido(LCli);
  LChamada := 0;
  FHttp.Rotear('POST /pedidos', function(C: THttpChamada): THttpResposta
    begin
      Inc(LChamada);
      if LChamada = 1 then
        Result := Resposta(201, '{"id":71,"valorTotal":699.8}')
      else
        Result := Resposta(0, '');
    end);
  R := FSync.Sincronizar(nil);
  Assert.IsTrue(R.Erro <> '');
  Assert.DoesNotContain(FHttp.Rotas, 'GET ', 'sem rede não adianta tentar receber');
  P := Pedido(P1);
  try
    Assert.AreEqual('Enviado', P.SituacaoTela);
  finally
    P.Free;
  end;
  P := Pedido(P2);
  try
    Assert.AreEqual('Pendente de envio', P.SituacaoTela);
  finally
    P.Free;
  end;
end;

procedure TTestSincronizacao.Enviar_ReenvioComMesmoUuid_200_NaoDuplica;
var
  LPed: Integer;
  P: TPedido;
begin
  // a conexão caiu depois que a API gravou: o reenvio devolve 200 com o pedido que já existe
  ListasVazias;
  LPed := NovoPedido(NovoCliente('Bar do Zé', 5));
  FHttp.Rotear('POST /pedidos', function(C: THttpChamada): THttpResposta
    begin Result := Resposta(200, '{"id":71,"valorTotal":699.8}'); end);
  FSync.Sincronizar(nil);
  P := Pedido(LPed);
  try
    Assert.AreEqual('Enviado', P.SituacaoTela);
    Assert.AreEqual(71, P.IdServidor);
  finally
    P.Free;
  end;
end;

procedure TTestSincronizacao.Enviar_LocalizacaoDeClienteExistente;
var
  LCli: Integer;
  C: TCliente;
begin
  ListasVazias;
  LCli := NovoCliente('Bar do Zé', 5);
  C := FClientes.ObterPorIdLocal(LCli);
  try
    C.TemLocal := True;
    C.Latitude := -23.56;
    C.Longitude := -46.64;
    C.LocalPendente := True;
    FClientes.Gravar(C);
  finally
    C.Free;
  end;
  FHttp.Rotear('PUT /clientes/5/localizacao', function(Ch: THttpChamada): THttpResposta
    begin Result := Resposta(200, '{"id":5}'); end);
  FSync.Sincronizar(nil);
  Assert.Contains(FHttp.Rotas, 'PUT /clientes/5/localizacao');
  C := FClientes.ObterPorIdLocal(LCli);
  try
    Assert.IsFalse(C.LocalPendente);
  finally
    C.Free;
  end;
end;

procedure TTestSincronizacao.Receber_UsaMarcaDoServidor;
var
  LUltima: string;
begin
  ListasVazias;
  FSync.Sincronizar(nil);
  FSync.Sincronizar(nil);
  LUltima := FHttp.Chamadas[FHttp.Chamadas.Count - 1].Url;
  Assert.Contains(LUltima, 'desde=' + TNetEncoding.URL.Encode(SERVIDOR_EM));
  Assert.Contains(FHttp.Chamadas[0].Url, '/clientes?');
  Assert.DoesNotContain(FHttp.Chamadas[0].Url, 'desde=', 'a primeira carga é completa');
end;

procedure TTestSincronizacao.Receber_Paginado_GravaMarcaSoNoFim;
var
  LDados: string;
  I: Integer;
begin
  ListasVazias;
  LDados := '';
  for I := 1 to 100 do
  begin
    if I > 1 then
      LDados := LDados + ',';
    LDados := LDados + Format('{"id":%d,"descricao":"Produto %d","preco":1.5,"estoque":1,"ativo":true}', [I, I]);
  end;
  FHttp.Rotear('GET /produtos', function(C: THttpChamada): THttpResposta
    begin
      if C.Url.Contains('pagina=1') then
        Result := Resposta(200, Pagina(LDados, 150))
      else
        Result := Resposta(0, ''); // a rede caiu na segunda página
    end);
  FSync.Sincronizar(nil);
  Assert.AreEqual('', FSessoes.MarcaSync('produtos'), 'sem a segunda página a marca não pode avançar');
  Assert.AreEqual(SERVIDOR_EM, FSessoes.MarcaSync('clientes'));
end;

procedure TTestSincronizacao.Receber_PedidoFaturado_AtualizaNota;
var
  LPed: Integer;
  P: TPedido;
  LUuid: string;
begin
  LUuid := NovoUuid;
  LPed := NovoPedido(NovoCliente('Bar do Zé', 5), LUuid);
  FPedidos.MarcarEnviado(LPed, 71, 699.8);
  ListasVazias;
  FHttp.Rotear('GET /pedidos', function(C: THttpChamada): THttpResposta
    begin
      Result := Resposta(200, Pagina(Format('{"id":71,"uuid":"%s","cliente":{"id":5,"nome":"Bar do Zé"},' +
        '"data":"2026-11-22T14:05:00-03:00","status":"ABERTO","valorTotal":699.8,"origem":"APP",' +
        '"nota":{"numero":1287,"serie":1,"chave":"35261111222333000181550010000012871000012870"}}', [LUuid]), 1));
    end);
  FSync.Sincronizar(nil);
  P := Pedido(LPed);
  try
    Assert.AreEqual('Faturado (NF-e 1287)', P.SituacaoTela);
  finally
    P.Free;
  end;
  Assert.Contains(FHttp.Chamadas[2].Url, 'vendedor=eu');
end;

procedure TTestSincronizacao.Receber_NaoSobrescrevePedidoPendente;
var
  LPed, LChamadas: Integer;
  P: TPedido;
  LUuid: string;
begin
  LUuid := NovoUuid;
  LPed := NovoPedido(NovoCliente('Bar do Zé', 5), LUuid);
  ListasVazias;
  LChamadas := 0;
  // o envio cai (rede), então o pedido continua pendente; o recebimento nem acontece
  FHttp.Rotear('POST /pedidos', function(C: THttpChamada): THttpResposta
    begin Inc(LChamadas); Result := Resposta(0, ''); end);
  FSync.Sincronizar(nil);
  P := Pedido(LPed);
  try
    Assert.AreEqual('Pendente de envio', P.SituacaoTela);
    Assert.AreEqual(Currency(699.8), P.ValorTotal);
  finally
    P.Free;
  end;
end;

procedure TTestSincronizacao.Sincronizar_TokenExpiraNoMeio_RenovaESegue;
var
  LPed, LChamada: Integer;
  P: TPedido;
  R: TResultadoSync;
begin
  Entrar;
  ListasVazias;
  LPed := NovoPedido(NovoCliente('Bar do Zé', 5));
  LChamada := 0;
  FHttp.Rotear('POST /pedidos', function(C: THttpChamada): THttpResposta
    begin
      Inc(LChamada);
      if LChamada = 1 then
        Result := Resposta(401, '{"erro":"Token expirado."}')
      else
        Result := Resposta(201, '{"id":71,"valorTotal":699.8}');
    end);
  FHttp.Rotear('POST /auth/renovar', function(C: THttpChamada): THttpResposta
    begin Result := Resposta(200, '{"token":"t2","refreshToken":"r2"}'); end);
  R := FSync.Sincronizar(nil);
  Assert.AreEqual('', R.Erro);
  Assert.IsFalse(R.PrecisaLogin);
  P := Pedido(LPed);
  try
    Assert.AreEqual('Enviado', P.SituacaoTela);
  finally
    P.Free;
  end;
end;

procedure TTestSincronizacao.Sincronizar_RenovacaoRecusada_ParaSemPerderPendentes;
var
  LPed: Integer;
  P: TPedido;
  R: TResultadoSync;
begin
  Entrar;
  ListasVazias;
  LPed := NovoPedido(NovoCliente('Bar do Zé', 5));
  FHttp.Rotear('POST /pedidos', function(C: THttpChamada): THttpResposta
    begin Result := Resposta(401, '{"erro":"Token expirado."}'); end);
  FHttp.Rotear('POST /auth/renovar', function(C: THttpChamada): THttpResposta
    begin Result := Resposta(401, '{"erro":"Sessão expirada. Entre com usuário e senha."}'); end);
  R := FSync.Sincronizar(nil);
  Assert.IsTrue(R.PrecisaLogin);
  Assert.AreEqual('Sessão expirada. Entre com usuário e senha.', R.Erro);
  P := Pedido(LPed);
  try
    Assert.AreEqual('Pendente de envio', P.SituacaoTela);
  finally
    P.Free;
  end;
end;

procedure TTestSincronizacao.Sincronizar_DuasVezesAoMesmoTempo_SoUmaRoda;
var
  LSegura, LEntrou: TEvent;
  LThread: TThread;
  R: TResultadoSync;
begin
  LSegura := TEvent.Create(nil, True, False, '');
  LEntrou := TEvent.Create(nil, True, False, '');
  try
    FHttp.Rotear('GET /', function(C: THttpChamada): THttpResposta
      begin
        LEntrou.SetEvent;
        LSegura.WaitFor(5000);
        Result := Resposta(200, Pagina('', 0));
      end);
    LThread := TThread.CreateAnonymousThread(
      procedure
      begin
        FSync.Sincronizar(nil);
      end);
    LThread.FreeOnTerminate := False;
    LThread.Start;
    try
      Assert.AreEqual(Ord(wrSignaled), Ord(LEntrou.WaitFor(5000)));
      Assert.IsTrue(FSync.EmAndamento);
      R := FSync.Sincronizar(nil);
      Assert.AreEqual('Sincronização já em andamento.', R.Erro);
    finally
      LSegura.SetEvent;
      LThread.WaitFor;
      LThread.Free;
    end;
    Assert.IsFalse(FSync.EmAndamento);
  finally
    LEntrou.Free;
    LSegura.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestSincronizacao);

end.
