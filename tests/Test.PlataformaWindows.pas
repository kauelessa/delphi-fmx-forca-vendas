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
  end;

implementation

uses
  System.SysUtils, Infra.Plataforma, Infra.Plataforma.Windows;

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

initialization
  TDUnitX.RegisterTestFixture(TTestPlataformaWindows);

end.
