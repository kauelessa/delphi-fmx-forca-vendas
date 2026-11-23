unit Test.Documento;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestDocumento = class
  public
    [Test]
    procedure Valido_CpfComMascara;
    [Test]
    procedure Valido_CnpjValido;
    [Test]
    procedure Valido_DigitoErrado;
    [Test]
    procedure Valido_TodosIguais;
    [Test]
    procedure Valido_TamanhoErrado;
    [Test]
    procedure SoNumeros_TiraMascara;
    [Test]
    procedure Formatar_CpfECnpj;
  end;

implementation

uses
  Model.Documento;

procedure TTestDocumento.Valido_CpfComMascara;
begin
  Assert.IsTrue(TDocumento.Valido('529.982.247-25'));
end;

procedure TTestDocumento.Valido_CnpjValido;
begin
  Assert.IsTrue(TDocumento.Valido('11222333000181'));
end;

procedure TTestDocumento.Valido_DigitoErrado;
begin
  Assert.IsFalse(TDocumento.Valido('52998224724'));
end;

procedure TTestDocumento.Valido_TodosIguais;
begin
  Assert.IsFalse(TDocumento.Valido('11111111111'));
end;

procedure TTestDocumento.Valido_TamanhoErrado;
begin
  Assert.IsFalse(TDocumento.Valido('123'));
end;

procedure TTestDocumento.SoNumeros_TiraMascara;
begin
  Assert.AreEqual('11222333000181', TDocumento.SoNumeros('11.222.333/0001-81'));
end;

procedure TTestDocumento.Formatar_CpfECnpj;
begin
  Assert.AreEqual('529.982.247-25', TDocumento.Formatar('52998224725'));
  Assert.AreEqual('11.222.333/0001-81', TDocumento.Formatar('11222333000181'));
  Assert.AreEqual('123', TDocumento.Formatar('123'), 'tamanho estranho fica como veio');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestDocumento);

end.
