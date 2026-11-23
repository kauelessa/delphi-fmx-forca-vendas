unit Test.Tema;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestTema = class
  public
    [Test]
    procedure TemaEfetivo_SistemaEscuro_Escuro;
    [Test]
    procedure TemaEfetivo_SistemaClaro_Claro;
    [Test]
    procedure TemaEfetivo_EscolhaDoUsuarioVence;
    [Test]
    procedure Tema_TextoIdaEVolta;
  end;

implementation

uses
  Infra.Tema;

procedure TTestTema.TemaEfetivo_SistemaEscuro_Escuro;
begin
  Assert.AreEqual(Ord(TTema.Escuro), Ord(TemaEfetivo(TTema.Sistema, True)));
end;

procedure TTestTema.TemaEfetivo_SistemaClaro_Claro;
begin
  Assert.AreEqual(Ord(TTema.Claro), Ord(TemaEfetivo(TTema.Sistema, False)));
end;

procedure TTestTema.TemaEfetivo_EscolhaDoUsuarioVence;
begin
  Assert.AreEqual(Ord(TTema.Claro), Ord(TemaEfetivo(TTema.Claro, True)));
  Assert.AreEqual(Ord(TTema.Escuro), Ord(TemaEfetivo(TTema.Escuro, False)));
end;

procedure TTestTema.Tema_TextoIdaEVolta;
var
  T: TTema;
begin
  for T := Low(TTema) to High(TTema) do
    Assert.AreEqual(Ord(T), Ord(TemaDeTexto(TemaParaTexto(T))));
  Assert.AreEqual(Ord(TTema.Sistema), Ord(TemaDeTexto('qualquer coisa')));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestTema);

end.
