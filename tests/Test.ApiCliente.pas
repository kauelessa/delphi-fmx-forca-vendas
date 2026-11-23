unit Test.ApiCliente;

interface

uses
  System.SysUtils, DUnitX.TestFramework, Infra.Http, Infra.ApiCliente, Test.Fakes;

type
  [TestFixture]
  TTestApiCliente = class
  private
    FHttp: THttpFake;
    FApi: IApiCliente;
    FRenovados: TArray<string>;
    function Tokens(const AToken, ARefresh: string): string;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;
    [Test]
    procedure Entrar_LeTokensEVendedor;
    [Test]
    procedure Get_401_RenovaUmaVezERepete;
    [Test]
    procedure Get_401DepoisDeRenovar_NaoAutorizado;
    [Test]
    procedure Renovacao401_NaoAutorizadoSemLaco;
    [Test]
    procedure SemTokenDeAcesso_RenovaAntes;
    [Test]
    procedure Post_422_RecusaComMensagemDaApi;
    [Test]
    procedure Post_409_Recusa;
    [Test]
    procedure Erro500_Indisponivel;
    [Test]
    procedure Rede_Indisponivel;
    [Test]
    procedure GetBytes_DevolvePdfSemConverterTexto;
  end;

implementation

uses
  System.JSON;

procedure TTestApiCliente.Setup;
begin
  FHttp := THttpFake.Create;
  FApi := TApiCliente.Create(FHttp, URL_TESTE);
  FRenovados := nil;
  FApi.AoRenovar :=
    procedure(ATokens: TTokens)
    begin
      FRenovados := FRenovados + [ATokens.Refresh];
    end;
end;

procedure TTestApiCliente.TearDown;
begin
  FApi := nil;
end;

function TTestApiCliente.Tokens(const AToken, ARefresh: string): string;
begin
  Result := Format('{"token":"%s","tipo":"Bearer","expiraEm":"2026-11-22T15:00:00-03:00",' +
    '"refreshToken":"%s","refreshExpiraEm":"2026-12-22T14:00:00-03:00"}', [AToken, ARefresh]);
end;

procedure TTestApiCliente.Entrar_LeTokensEVendedor;
var
  LTokens: TTokens;
begin
  FHttp.Responder(200, Tokens(JwtFalso(7, 'Ana Vendedora', 'ana'), 'r1'));
  LTokens := FApi.Entrar('ana', 'ana123', 'Pixel 8');
  Assert.AreEqual('r1', LTokens.Refresh);
  Assert.AreEqual(7, LTokens.UsuarioId);
  Assert.AreEqual('Ana Vendedora', LTokens.Nome);
  Assert.AreEqual('ana', LTokens.Login);
  Assert.AreEqual('POST', FHttp.Chamadas[0].Metodo);
  Assert.AreEqual(URL_TESTE + '/auth/login', FHttp.Chamadas[0].Url);
  Assert.Contains(FHttp.Chamadas[0].Corpo, '"dispositivo":"Pixel 8"');
  Assert.AreEqual('r1', FApi.TokenRenovacao);
end;

procedure TTestApiCliente.Get_401_RenovaUmaVezERepete;
var
  LJson: TJSONValue;
begin
  FHttp.Responder(200, Tokens('velho', 'r1'));
  FApi.Entrar('ana', 'ana123', '');
  FHttp.Responder(401, '{"erro":"Token expirado."}');
  FHttp.Responder(200, Tokens('novo', 'r2'));
  FHttp.Responder(200, '{"dados":[]}');
  LJson := FApi.GetJson('/pedidos');
  try
    Assert.AreEqual(4, Integer(FHttp.Chamadas.Count));
    Assert.AreEqual('velho', FHttp.Chamadas[1].Token);
    Assert.AreEqual(URL_TESTE + '/auth/renovar', FHttp.Chamadas[2].Url);
    Assert.Contains(FHttp.Chamadas[2].Corpo, '"refreshToken":"r1"');
    Assert.AreEqual('novo', FHttp.Chamadas[3].Token);
    Assert.AreEqual(1, Integer(Length(FRenovados)));
    Assert.AreEqual('r2', FRenovados[0]);
  finally
    LJson.Free;
  end;
end;

procedure TTestApiCliente.Get_401DepoisDeRenovar_NaoAutorizado;
begin
  FHttp.Responder(200, Tokens('velho', 'r1'));
  FApi.Entrar('ana', 'ana123', '');
  FHttp.Responder(401, '{"erro":"Token expirado."}');
  FHttp.Responder(200, Tokens('novo', 'r2'));
  FHttp.Responder(401, '{"erro":"Token inválido."}');
  Assert.WillRaise(
    procedure
    begin
      FApi.GetJson('/pedidos').Free;
    end, EApiNaoAutorizado);
  Assert.AreEqual(4, Integer(FHttp.Chamadas.Count));
end;

procedure TTestApiCliente.Renovacao401_NaoAutorizadoSemLaco;
begin
  // sessão revogada (reuso detectado na API): renovar falha e não tenta de novo
  FHttp.Responder(200, Tokens('velho', 'r1'));
  FApi.Entrar('ana', 'ana123', '');
  FHttp.Responder(401, '{"erro":"Token expirado."}');
  FHttp.Responder(401, '{"erro":"Sessão expirada. Entre com usuário e senha."}');
  Assert.WillRaiseWithMessage(
    procedure
    begin
      FApi.GetJson('/pedidos').Free;
    end, EApiNaoAutorizado, 'Sessão expirada. Entre com usuário e senha.');
  Assert.AreEqual(3, Integer(FHttp.Chamadas.Count));
end;

procedure TTestApiCliente.SemTokenDeAcesso_RenovaAntes;
begin
  // entrou offline (só o refresh decifrado) e a rede voltou: renova antes da primeira chamada
  FApi.DefinirRenovacao('r9');
  FHttp.Responder(200, Tokens('novo', 'r10'));
  FHttp.Responder(200, '{"dados":[]}');
  FApi.GetJson('/clientes').Free;
  Assert.AreEqual(URL_TESTE + '/auth/renovar', FHttp.Chamadas[0].Url);
  Assert.AreEqual('novo', FHttp.Chamadas[1].Token);
  Assert.AreEqual('r10', FApi.TokenRenovacao);
end;

procedure TTestApiCliente.Post_422_RecusaComMensagemDaApi;
var
  LCorpo: TJSONObject;
begin
  FHttp.Responder(200, Tokens('t', 'r'));
  FApi.Entrar('ana', 'ana123', '');
  FHttp.Responder(422, '{"erro":"Estoque insuficiente para Teclado mecânico."}');
  LCorpo := TJSONObject.Create;
  try
    Assert.WillRaiseWithMessage(
      procedure
      begin
        FApi.PostJson('/pedidos', LCorpo).Free;
      end, EApiRecusa, 'Estoque insuficiente para Teclado mecânico.');
  finally
    LCorpo.Free;
  end;
end;

procedure TTestApiCliente.Post_409_Recusa;
var
  LCorpo: TJSONObject;
begin
  FHttp.Responder(200, Tokens('t', 'r'));
  FApi.Entrar('ana', 'ana123', '');
  FHttp.Responder(409, '{"erro":"Pedido cancelado não pode ser faturado."}');
  LCorpo := TJSONObject.Create;
  try
    Assert.WillRaise(
      procedure
      begin
        FApi.PostJson('/pedidos', LCorpo).Free;
      end, EApiRecusa);
  finally
    LCorpo.Free;
  end;
end;

procedure TTestApiCliente.Erro500_Indisponivel;
begin
  FHttp.Responder(200, Tokens('t', 'r'));
  FApi.Entrar('ana', 'ana123', '');
  FHttp.Responder(500, '{"erro":"Erro interno."}');
  Assert.WillRaise(
    procedure
    begin
      FApi.GetJson('/clientes').Free;
    end, EApiIndisponivel);
end;

procedure TTestApiCliente.Rede_Indisponivel;
begin
  FHttp.Responder(0, '');
  Assert.WillRaise(
    procedure
    begin
      FApi.Entrar('ana', 'ana123', '');
    end, EApiIndisponivel);
end;

procedure TTestApiCliente.GetBytes_DevolvePdfSemConverterTexto;
var
  LPdf, LLido: TBytes;
begin
  LPdf := TEncoding.ASCII.GetBytes('%PDF-1.4') + [$E2, $FF];
  FHttp.Responder(200, Tokens('t', 'r'));
  FApi.Entrar('ana', 'ana123', '');
  FHttp.ResponderBytes(200, LPdf, 'application/pdf');
  LLido := FApi.GetBytes('/relatorios/pedido/5?motor=fortes');
  Assert.AreEqual(Integer(Length(LPdf)), Integer(Length(LLido)));
  Assert.IsTrue(CompareMem(@LPdf[0], @LLido[0], Length(LPdf)));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestApiCliente);

end.
