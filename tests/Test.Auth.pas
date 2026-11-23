unit Test.Auth;

interface

uses
  System.SysUtils, DUnitX.TestFramework, Infra.Conexao, Infra.Plataforma, Infra.ApiCliente,
  Repository.Sessao, Service.Auth, Test.Fakes;

type
  [TestFixture]
  TTestAuth = class
  private
    FConexao: IConexao;
    FHttp: THttpFake;
    FApi: IApiCliente;
    FSessoes: ISessaoRepository;
    FCofre: TCofreFake;
    FCofreRef: ICofreSegredos;
    FBiometria: TBiometriaFake;
    FBiometriaRef: IBiometria;
    FAuth: TAuthService;
    procedure ResponderLogin(const ARefresh: string);
    function EntrarComBiometria: TResultadoEntrada;
    procedure EntrarOnlineComBiometria;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;
    [Test]
    procedure EntrarOnline_GravaHashENaoASenha;
    [Test]
    procedure EntrarOnline_GuardaRefreshCifrado;
    [Test]
    procedure EntrarOnline_SemBiometriaNoAparelho_NaoLiga;
    [Test]
    procedure Renovacao_RegravaRefreshRotacionado;
    [Test]
    procedure EntrarOffline_SenhaCerta;
    [Test]
    procedure EntrarOffline_SenhaErrada_Recusa;
    [Test]
    procedure EntrarOffline_SemPrimeiroAcesso_Recusa;
    [Test]
    procedure EntrarOffline_CofreSemBiometria_DeixaRenovarDepois;
    [Test]
    procedure EntrarComBiometria_Online_Renova;
    [Test]
    procedure EntrarComBiometria_SemRede_EntraOffline;
    [Test]
    procedure EntrarComBiometria_ChaveInvalidada_VoltaParaSenha;
    [Test]
    procedure EntrarComBiometria_SessaoRevogada_VoltaParaSenha;
    [Test]
    procedure TrocarDeUsuario_ComPendencias_Recusa;
    [Test]
    procedure Sair_ApagaSessaoMesmoSemRede;
  end;

implementation

uses
  Infra.Http, Infra.Migracao, Model.Sessao, Model.Excecoes;

procedure TTestAuth.Setup;
begin
  FConexao := TConexaoSQLite.Create(':memory:');
  TMigrador.Aplicar(FConexao, ScriptsEmbutidos);
  FHttp := THttpFake.Create;
  FApi := TApiCliente.Create(FHttp, URL_TESTE);
  FSessoes := TSessaoRepository.Create(FConexao);
  FCofre := TCofreFake.Create;
  FCofreRef := FCofre;
  FBiometria := TBiometriaFake.Create;
  FBiometria.Disponivel := True;
  FBiometriaRef := FBiometria;
  FAuth := TAuthService.Create(FApi, FSessoes, FCofreRef, FBiometriaRef, 10);
end;

procedure TTestAuth.TearDown;
begin
  FAuth.Free;
  FApi := nil;
  FSessoes := nil;
  FCofreRef := nil;
  FBiometriaRef := nil;
  FConexao := nil;
end;

procedure TTestAuth.ResponderLogin(const ARefresh: string);
begin
  FHttp.Responder(200, Format('{"token":"%s","expiraEm":"2026-11-22T15:00:00-03:00","refreshToken":"%s"}',
    [JwtFalso(7, 'Ana Vendedora', 'ana'), ARefresh]));
end;

procedure TTestAuth.EntrarOnlineComBiometria;
begin
  ResponderLogin('r1');
  FAuth.EntrarOnline('ana', 'ana123', True);
end;

function TTestAuth.EntrarComBiometria: TResultadoEntrada;
var
  LResultado: TResultadoEntrada;
begin
  LResultado := TResultadoEntrada.Cancelado;
  FAuth.EntrarComBiometria(
    procedure(AResultado: TResultadoEntrada)
    begin
      LResultado := AResultado;
    end);
  Result := LResultado;
end;

procedure TTestAuth.EntrarOnline_GravaHashENaoASenha;
var
  LSessao: TSessaoLocal;
  LTudo: string;
begin
  EntrarOnlineComBiometria;
  Assert.IsTrue(FAuth.Online);
  Assert.AreEqual('Ana Vendedora', FAuth.Usuario.Nome);
  LSessao := FSessoes.Obter;
  try
    Assert.AreEqual(7, LSessao.UsuarioId);
    Assert.AreEqual(32, Integer(Length(LSessao.HashSenha)));
    Assert.AreEqual(16, Integer(Length(LSessao.Sal)));
    LTudo := TEncoding.ANSI.GetString(LSessao.HashSenha) + TEncoding.ANSI.GetString(LSessao.Sal) +
      TEncoding.ANSI.GetString(LSessao.RefreshCifrado) + LSessao.Login + LSessao.Nome;
    Assert.DoesNotContain(LTudo, 'ana123', 'a senha não pode ficar no aparelho');
  finally
    LSessao.Free;
  end;
end;

procedure TTestAuth.EntrarOnline_GuardaRefreshCifrado;
var
  LSessao: TSessaoLocal;
begin
  EntrarOnlineComBiometria;
  LSessao := FSessoes.Obter;
  try
    Assert.IsTrue(LSessao.Biometria);
    Assert.AreEqual('r1', FCofre.Decifrar(LSessao.RefreshCifrado));
    Assert.DoesNotContain(TEncoding.UTF8.GetString(LSessao.RefreshCifrado), 'r1');
  finally
    LSessao.Free;
  end;
end;

procedure TTestAuth.EntrarOnline_SemBiometriaNoAparelho_NaoLiga;
var
  LSessao: TSessaoLocal;
begin
  FBiometria.Disponivel := False; // Windows
  EntrarOnlineComBiometria;
  LSessao := FSessoes.Obter;
  try
    Assert.IsFalse(LSessao.Biometria);
  finally
    LSessao.Free;
  end;
end;

procedure TTestAuth.Renovacao_RegravaRefreshRotacionado;
var
  LSessao: TSessaoLocal;
begin
  EntrarOnlineComBiometria;
  FHttp.Responder(200, '{"token":"t2","refreshToken":"r2"}');
  FApi.Renovar;
  LSessao := FSessoes.Obter;
  try
    Assert.AreEqual('r2', FCofre.Decifrar(LSessao.RefreshCifrado));
  finally
    LSessao.Free;
  end;
end;

procedure TTestAuth.EntrarOffline_SenhaCerta;
begin
  EntrarOnlineComBiometria;
  FAuth.EntrarOffline('ANA', 'ana123');
  Assert.IsFalse(FAuth.Online);
  Assert.AreEqual('Ana Vendedora', FAuth.Usuario.Nome);
end;

procedure TTestAuth.EntrarOffline_SenhaErrada_Recusa;
begin
  EntrarOnlineComBiometria;
  Assert.WillRaiseWithMessage(
    procedure
    begin
      FAuth.EntrarOffline('ana', 'errada');
    end, EValidacao, 'Usuário ou senha inválidos.');
end;

procedure TTestAuth.EntrarOffline_SemPrimeiroAcesso_Recusa;
begin
  Assert.WillRaise(
    procedure
    begin
      FAuth.EntrarOffline('ana', 'ana123');
    end, EValidacao);
end;

procedure TTestAuth.EntrarOffline_CofreSemBiometria_DeixaRenovarDepois;
begin
  // Windows: o refresh abre sem digital; quando a rede voltar a sincronização renova sozinha
  FCofre.ExigeBiometriaValor := False;
  EntrarOnlineComBiometria;
  FApi.DefinirRenovacao('');
  FAuth.EntrarOffline('ana', 'ana123');
  Assert.AreEqual('r1', FApi.TokenRenovacao);
end;

procedure TTestAuth.EntrarComBiometria_Online_Renova;
begin
  EntrarOnlineComBiometria;
  FHttp.Responder(200, '{"token":"t2","refreshToken":"r2"}');
  Assert.AreEqual(Ord(TResultadoEntrada.Online), Ord(EntrarComBiometria));
  Assert.IsTrue(FAuth.Online);
  Assert.Contains(FHttp.Chamadas[FHttp.Chamadas.Count - 1].Corpo, '"refreshToken":"r1"');
end;

procedure TTestAuth.EntrarComBiometria_SemRede_EntraOffline;
begin
  EntrarOnlineComBiometria;
  FHttp.Responder(0, '');
  Assert.AreEqual(Ord(TResultadoEntrada.Offline), Ord(EntrarComBiometria));
  Assert.IsFalse(FAuth.Online);
  Assert.AreEqual('Ana Vendedora', FAuth.Usuario.Nome);
end;

procedure TTestAuth.EntrarComBiometria_ChaveInvalidada_VoltaParaSenha;
var
  LSessao: TSessaoLocal;
begin
  EntrarOnlineComBiometria;
  FCofre.FalhaAoAbrir := TFalhaCofre.ChaveInvalidada;
  Assert.AreEqual(Ord(TResultadoEntrada.VoltarParaSenha), Ord(EntrarComBiometria));
  Assert.IsTrue(FCofre.Esqueceu);
  LSessao := FSessoes.Obter;
  try
    Assert.IsFalse(LSessao.Biometria);
  finally
    LSessao.Free;
  end;
end;

procedure TTestAuth.EntrarComBiometria_SessaoRevogada_VoltaParaSenha;
begin
  EntrarOnlineComBiometria;
  FHttp.Responder(401, '{"erro":"Sessão expirada. Entre com usuário e senha."}');
  Assert.AreEqual(Ord(TResultadoEntrada.VoltarParaSenha), Ord(EntrarComBiometria));
end;

procedure TTestAuth.TrocarDeUsuario_ComPendencias_Recusa;
begin
  EntrarOnlineComBiometria;
  FConexao.Connection.ExecSQL('INSERT INTO CLIENTE (NOME, UUID, SITUACAO_SYNC) VALUES (''Bar do Zé'', ''u1'', ''PENDENTE'')');
  FHttp.Responder(200, Format('{"token":"%s","refreshToken":"rb"}', [JwtFalso(9, 'Bruno', 'bruno')]));
  Assert.WillRaise(
    procedure
    begin
      FAuth.EntrarOnline('bruno', 'bruno123', False);
    end, EValidacao);
  Assert.AreEqual('Ana Vendedora', FAuth.Usuario.Nome);
end;

procedure TTestAuth.Sair_ApagaSessaoMesmoSemRede;
begin
  EntrarOnlineComBiometria;
  FHttp.Responder(0, '');
  FAuth.Sair;
  Assert.IsNull(FSessoes.Obter);
  Assert.IsTrue(FCofre.Esqueceu);
  Assert.IsNull(FAuth.Usuario);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestAuth);

end.
