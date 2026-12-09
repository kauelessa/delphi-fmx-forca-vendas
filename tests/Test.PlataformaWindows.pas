unit Test.PlataformaWindows;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestPlataformaWindows = class
  public
    [Test]
    procedure Dpapi_GuardaEAbreOMesmoSegredo;
    [Test]
    procedure Dpapi_CifradoNaoContemOTexto;
    [Test]
    procedure Dpapi_AbreSemPedirBiometria;
    [Test]
    procedure Windows_SemBiometriaNemLeitor;
    [Test]
    procedure UltimaPosicao_Recente_Vale;
    [Test]
    procedure UltimaPosicao_Velha_NaoVale;
    [Test]
    procedure UltimaPosicao_Invalida_NaoSubstituiAValida;
    [Test]
    procedure UltimaPosicao_NuncaGuardada_NaoVale;
  end;

implementation

uses
  System.SysUtils, System.DateUtils, Infra.Plataforma, Infra.Plataforma.Windows, Infra.Localizacao;

function ContemBytes(const AOnde, AOque: TBytes): Boolean;
var
  I: Integer;
begin
  for I := 0 to Length(AOnde) - Length(AOque) do
    if CompareMem(@AOnde[I], @AOque[0], Length(AOque)) then
      Exit(True);
  Result := False;
end;

procedure TTestPlataformaWindows.Dpapi_GuardaEAbreOMesmoSegredo;
var
  LCofre: ICofreSegredos;
  LAberto: string;
begin
  LCofre := TCofreDpapi.Create;
  LAberto := '';
  LCofre.Abrir(LCofre.Guardar('rf-Árvore-123'),
    procedure(ASegredo: string)
    begin
      LAberto := ASegredo;
    end,
    procedure(AFalha: TFalhaCofre)
    begin
      Assert.Fail('não devia falhar');
    end);
  Assert.AreEqual('rf-Árvore-123', LAberto);
end;

procedure TTestPlataformaWindows.Dpapi_CifradoNaoContemOTexto;
var
  LCofre: ICofreSegredos;
  LCifrado: TBytes;
begin
  LCofre := TCofreDpapi.Create;
  LCifrado := LCofre.Guardar('refresh-token-secreto');
  Assert.IsTrue(Length(LCifrado) > 0);
  Assert.IsFalse(ContemBytes(LCifrado, TEncoding.UTF8.GetBytes('refresh-token-secreto')), 'texto em UTF-8');
  Assert.IsFalse(ContemBytes(LCifrado, TEncoding.Unicode.GetBytes('refresh-token-secreto')), 'texto em UTF-16');
end;

procedure TTestPlataformaWindows.Dpapi_AbreSemPedirBiometria;
var
  LCofre: ICofreSegredos;
begin
  LCofre := TCofreDpapi.Create;
  Assert.IsFalse(LCofre.ExigeBiometria);
end;

procedure TTestPlataformaWindows.Windows_SemBiometriaNemLeitor;
var
  LPlataforma: TPlataforma;
begin
  LPlataforma := PlataformaWindows;
  Assert.IsFalse(LPlataforma.Biometria.Disponivel);
  Assert.IsFalse(LPlataforma.LeitorCodigo.Disponivel);
  Assert.IsFalse(LPlataforma.Arquivos.TemCamera);
  Assert.IsNotNull(LPlataforma.Localizacao);
end;

procedure TTestPlataformaWindows.UltimaPosicao_Recente_Vale;
var
  U: TUltimaPosicao;
  LAgora: TDateTime;
begin
  LAgora := EncodeDateTime(2026, 12, 9, 19, 30, 0, 0);
  U.Guardar(TPosicao.Em(-25.35, -49.15, 100), LAgora);
  Assert.IsTrue(U.Vigente(LAgora + OneSecond * 90, 120), 'com 90 s ainda vale');
  Assert.AreEqual(-25.35, U.Posicao.Latitude, 0.0001);
end;

procedure TTestPlataformaWindows.UltimaPosicao_Velha_NaoVale;
var
  U: TUltimaPosicao;
  LAgora: TDateTime;
begin
  LAgora := EncodeDateTime(2026, 12, 9, 19, 30, 0, 0);
  U.Guardar(TPosicao.Em(-25.35, -49.15, 100), LAgora);
  // o vendedor andou: posição de 5 minutos atrás não serve para gravar o pedido
  Assert.IsFalse(U.Vigente(LAgora + OneMinute * 5, 120));
end;

procedure TTestPlataformaWindows.UltimaPosicao_Invalida_NaoSubstituiAValida;
var
  U: TUltimaPosicao;
  LAgora: TDateTime;
begin
  LAgora := EncodeDateTime(2026, 12, 9, 19, 30, 0, 0);
  U.Guardar(TPosicao.Em(-25.35, -49.15, 100), LAgora);
  U.Guardar(TPosicao.Invalida, LAgora + OneSecond * 30);
  Assert.IsTrue(U.Vigente(LAgora + OneSecond * 60, 120));
  Assert.AreEqual(-25.35, U.Posicao.Latitude, 0.0001);
end;

procedure TTestPlataformaWindows.UltimaPosicao_NuncaGuardada_NaoVale;
var
  U: TUltimaPosicao;
begin
  U := Default(TUltimaPosicao);
  Assert.IsFalse(U.Vigente(Now, 120));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestPlataformaWindows);

end.
