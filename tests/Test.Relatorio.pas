unit Test.Relatorio;

interface

uses
  System.SysUtils, DUnitX.TestFramework, Infra.Conexao, Infra.Http, Infra.ApiCliente, Repository.Pedido,
  Repository.Cliente, Repository.Visita, Service.Relatorio, Service.Inicio, Infra.Mapa, Infra.Plataforma,
  Test.Fakes;

type
  [TestFixture]
  TTestRelatorio = class
  private
    FHttp: THttpFake;
    FApi: IApiCliente;
    FPasta: string;
    FService: TRelatorioService;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;
    [Test]
    procedure Gerar_PedidosFortes_UrlEArquivo;
    [Test]
    procedure Gerar_Espelho_UsaIdDoServidor;
    [Test]
    procedure Gerar_EspelhoSemIdServidor_PedeSincronizar;
    [Test]
    procedure Gerar_FastReport501_MensagemDaApi;
    [Test]
    procedure Gerar_RespostaNaoPdf_Recusa;
  end;

  [TestFixture]
  TTestInicio = class
  public
    [Test]
    procedure Resumo_ContaHojeEPendentes;
  end;

  [TestFixture]
  TTestMapa = class
  public
    [Test]
    procedure Html_TemLeafletEMarcadores;
    [Test]
    procedure Html_EscapaNomeDoCliente;
    [Test]
    procedure IdDaUrl_Cliente;
    [Test]
    procedure IdDaUrl_Lixo;
    [Test]
    procedure Html_SemLeaflet_AvisaQuePrecisaDeInternet;
    [Test]
    procedure PixelGlobal_CentroDoMundo;
    [Test]
    procedure PixelGlobal_SaoPaulo_TileDoOsm;
    [Test]
    procedure UrlTile_FormatoDoOsm;
  end;

implementation

uses
  System.Types, System.IOUtils, System.DateUtils, Infra.Migracao, Model.Sync, Model.Cliente, Model.Pedido, Model.Excecoes;

{ TTestRelatorio }

procedure TTestRelatorio.Setup;
begin
  FHttp := THttpFake.Create;
  FApi := TApiCliente.Create(FHttp, URL_TESTE);
  FPasta := TPath.Combine(TPath.GetTempPath, 'fv-rel-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FPasta);
  FService := TRelatorioService.Create(FApi, FPasta);
end;

procedure TTestRelatorio.TearDown;
begin
  FService.Free;
  FApi := nil;
  TDirectory.Delete(FPasta, True);
end;

procedure TTestRelatorio.Gerar_PedidosFortes_UrlEArquivo;
var
  LArquivo: string;
  LBytes: TBytes;
begin
  FHttp.ResponderBytes(200, TEncoding.ASCII.GetBytes('%PDF-1.4 teste'), 'application/pdf');
  LArquivo := FService.Gerar(TTipoRelatorio.Pedidos, EncodeDate(2026, 11, 1), EncodeDate(2026, 11, 30), 0,
    TMotorRelatorio.Fortes);
  Assert.AreEqual(URL_TESTE + '/relatorios/pedidos?inicio=2026-11-01&fim=2026-11-30&motor=fortes',
    FHttp.Chamadas[0].Url);
  Assert.IsTrue(TFile.Exists(LArquivo));
  Assert.StartsWith(FPasta, LArquivo);
  LBytes := TFile.ReadAllBytes(LArquivo);
  Assert.AreEqual('%PDF', TEncoding.ASCII.GetString(LBytes, 0, 4));
end;

procedure TTestRelatorio.Gerar_Espelho_UsaIdDoServidor;
begin
  FHttp.ResponderBytes(200, TEncoding.ASCII.GetBytes('%PDF-1.4'), 'application/pdf');
  FService.Gerar(TTipoRelatorio.EspelhoPedido, 0, 0, 71, TMotorRelatorio.FastReport);
  Assert.AreEqual(URL_TESTE + '/relatorios/pedido/71?motor=fastreport', FHttp.Chamadas[0].Url);
end;

procedure TTestRelatorio.Gerar_EspelhoSemIdServidor_PedeSincronizar;
begin
  Assert.WillRaise(
    procedure
    begin
      FService.Gerar(TTipoRelatorio.EspelhoPedido, 0, 0, 0, TMotorRelatorio.Fortes);
    end, EValidacao);
  Assert.AreEqual(0, Integer(FHttp.Chamadas.Count));
end;

procedure TTestRelatorio.Gerar_FastReport501_MensagemDaApi;
begin
  FHttp.Responder(501, '{"erro":"FastReport não está disponível nesta instalação da API."}');
  Assert.WillRaiseWithMessage(
    procedure
    begin
      FService.Gerar(TTipoRelatorio.Visitas, EncodeDate(2026, 11, 1), EncodeDate(2026, 11, 30), 0,
        TMotorRelatorio.FastReport);
    end, EApiRecusa, 'FastReport não está disponível nesta instalação da API.');
end;

procedure TTestRelatorio.Gerar_RespostaNaoPdf_Recusa;
begin
  FHttp.ResponderBytes(200, TEncoding.ASCII.GetBytes('<html>proxy</html>'), 'text/html');
  Assert.WillRaiseWithMessage(
    procedure
    begin
      FService.Gerar(TTipoRelatorio.VendasProduto, EncodeDate(2026, 11, 1), EncodeDate(2026, 11, 30), 0,
        TMotorRelatorio.Fortes);
    end, EValidacao, 'A API não devolveu um PDF.');
end;

{ TTestInicio }

procedure TTestInicio.Resumo_ContaHojeEPendentes;
var
  LConexao: IConexao;
  LPedidos: IPedidoRepository;
  LClientes: IClienteRepository;
  LService: TInicioService;
  LCliente: TCliente;
  R: TResumoInicio;

  procedure Pedido(AData: TDateTime; AValor: Currency; ASituacao: TSituacaoSync; ANota: Integer);
  var
    P: TPedido;
  begin
    P := TPedido.Create;
    try
      P.Uuid := TGUID.NewGuid.ToString;
      P.ClienteIdLocal := LCliente.IdLocal;
      P.Data := AData;
      P.ValorTotal := AValor;
      P.Situacao := ASituacao;
      P.NotaNumero := ANota;
      LPedidos.Gravar(P);
    finally
      P.Free;
    end;
  end;

begin
  LConexao := TConexaoSQLite.Create(':memory:');
  TMigrador.Aplicar(LConexao, ScriptsEmbutidos);
  LPedidos := TPedidoRepository.Create(LConexao);
  LClientes := TClienteRepository.Create(LConexao);
  LCliente := TCliente.Create;
  LService := TInicioService.Create(LPedidos, LClientes, TVisitaRepository.Create(LConexao));
  try
    LCliente.Nome := 'Bar do Zé';
    LClientes.Gravar(LCliente);
    Pedido(Date + EncodeTime(9, 0, 0, 0), 100, TSituacaoSync.Pendente, 0);
    Pedido(Date + EncodeTime(10, 0, 0, 0), 50, TSituacaoSync.Recusado, 0);
    Pedido(Date - 2 + EncodeTime(10, 0, 0, 0), 30, TSituacaoSync.Enviado, 1287);
    R := LService.Resumo;
    Assert.AreEqual(2, R.QuantidadeHoje);
    Assert.AreEqual(Currency(150), R.ValorHoje);
    Assert.AreEqual(7, Integer(Length(R.UltimosDias)), 'os 7 dias, mesmo os sem venda');
    Assert.AreEqual(Date - 6, R.UltimosDias[0].Dia);
    Assert.AreEqual(Currency(30), R.UltimosDias[4].Valor);
    Assert.AreEqual(Currency(0), R.UltimosDias[5].Valor);
    Assert.AreEqual(1, R.Pendentes);
    Assert.AreEqual(1, R.Recusados);
    Assert.AreEqual(1, R.Faturados);
  finally
    LService.Free;
    LCliente.Free;
  end;
end;

{ TTestMapa }

procedure TTestMapa.Html_TemLeafletEMarcadores;
var
  LHtml: string;
begin
  LHtml := TMapa.Html([TMarcador.Criar('cliente', 12, 'Bar do Zé', '1,2 km', -23.56, -46.64)],
    TPosicao.Em(-23.5505, -46.6333, 9));
  Assert.Contains(LHtml, 'leaflet@1.9.4');
  Assert.Contains(LHtml, '"id":12');
  Assert.Contains(LHtml, '-23.56');
  Assert.Contains(LHtml, 'forcavendas://');
end;

procedure TTestMapa.Html_EscapaNomeDoCliente;
var
  LHtml: string;
begin
  LHtml := TMapa.Html([TMarcador.Criar('cliente', 1, 'Bar "do Zé" </script><b>', '', -23.56, -46.64)],
    TPosicao.Invalida);
  Assert.DoesNotContain(LHtml, '</script><b>', 'o nome não pode fechar o script');
  Assert.Contains(LHtml, 'Bar \"do Z', 'aspas do nome escapadas no JSON');
end;

procedure TTestMapa.IdDaUrl_Cliente;
var
  LTipo: string;
  LId: Integer;
begin
  Assert.IsTrue(TMapa.IdDaUrl('forcavendas://cliente/12', LTipo, LId));
  Assert.AreEqual('cliente', LTipo);
  Assert.AreEqual(12, LId);
end;

procedure TTestMapa.IdDaUrl_Lixo;
var
  LTipo: string;
  LId: Integer;
begin
  Assert.IsFalse(TMapa.IdDaUrl('https://unpkg.com/leaflet', LTipo, LId));
  Assert.IsFalse(TMapa.IdDaUrl('forcavendas://cliente/abc', LTipo, LId));
end;

procedure TTestMapa.Html_SemLeaflet_AvisaQuePrecisaDeInternet;
var
  LHtml: string;
begin
  LHtml := TMapa.Html([], TPosicao.Invalida);
  // sem internet o leaflet.js não carrega: a página troca o mapa pelo aviso
  Assert.Contains(LHtml, 'O mapa precisa de internet.');
  Assert.Contains(LHtml, 'window.L');
  // o TWebBrowser do Windows sem WebView2 usa o motor do IE: modo mais novo
  Assert.Contains(LHtml, 'IE=edge');
end;

procedure TTestMapa.PixelGlobal_CentroDoMundo;
var
  P: TPointF;
begin
  P := TMapa.PixelGlobal(0, 0, 1);
  Assert.AreEqual(256.0, Double(P.X), 0.001);
  Assert.AreEqual(256.0, Double(P.Y), 0.001);
  P := TMapa.PixelGlobal(85.0511287798, -180, 0);
  Assert.AreEqual(0.0, Double(P.X), 0.01);
  Assert.AreEqual(0.0, Double(P.Y), 0.01);
end;

procedure TTestMapa.PixelGlobal_SaoPaulo_TileDoOsm;
var
  P: TPointF;
begin
  // tile 16/24278/37181 pela fórmula do wiki do OSM (asinh(tan(lat)))
  P := TMapa.PixelGlobal(-23.5505, -46.6333, 16);
  Assert.AreEqual(24278, Integer(Trunc(P.X / 256)));
  Assert.AreEqual(37181, Integer(Trunc(P.Y / 256)));
end;

procedure TTestMapa.UrlTile_FormatoDoOsm;
begin
  Assert.AreEqual('https://tile.openstreetmap.org/16/24278/37181.png', TMapa.UrlTile(16, 24278, 37181));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestRelatorio);
  TDUnitX.RegisterTestFixture(TTestInicio);
  TDUnitX.RegisterTestFixture(TTestMapa);

end.
