unit Test.Senha;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestSenha = class
  public
    // vetores PBKDF2-HMAC-SHA256 ('password', 'salt')
    [Test]
    procedure Pbkdf2_UmaIteracao;
    [Test]
    procedure Pbkdf2_DuasIteracoes;
    [Test]
    procedure Pbkdf2_4096Iteracoes;
    [Test]
    procedure ConfereSenha_Certa;
    [Test]
    procedure ConfereSenha_Errada;
    [Test]
    procedure GerarSal_16BytesDiferentes;
  end;

implementation

uses
  System.SysUtils, Model.Sessao, Infra.Senha;

function Hex(const ABytes: TBytes): string;
var
  B: Byte;
begin
  Result := '';
  for B in ABytes do
    Result := Result + IntToHex(B, 2).ToLower;
end;

procedure TTestSenha.Pbkdf2_UmaIteracao;
begin
  Assert.AreEqual('120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
    Hex(Pbkdf2Sha256('password', TEncoding.ASCII.GetBytes('salt'), 1, 32)));
end;

procedure TTestSenha.Pbkdf2_DuasIteracoes;
begin
  Assert.AreEqual('ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43',
    Hex(Pbkdf2Sha256('password', TEncoding.ASCII.GetBytes('salt'), 2, 32)));
end;

procedure TTestSenha.Pbkdf2_4096Iteracoes;
begin
  Assert.AreEqual('c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a',
    Hex(Pbkdf2Sha256('password', TEncoding.ASCII.GetBytes('salt'), 4096, 32)));
end;

procedure TTestSenha.ConfereSenha_Certa;
var
  LSessao: TSessaoLocal;
begin
  LSessao := TSessaoLocal.Create;
  try
    LSessao.Sal := GerarSal;
    LSessao.Iteracoes := 10;
    LSessao.HashSenha := HashSenha('ana123', LSessao.Sal, LSessao.Iteracoes);
    Assert.IsTrue(ConfereSenha('ana123', LSessao));
  finally
    LSessao.Free;
  end;
end;

procedure TTestSenha.ConfereSenha_Errada;
var
  LSessao: TSessaoLocal;
begin
  LSessao := TSessaoLocal.Create;
  try
    LSessao.Sal := GerarSal;
    LSessao.Iteracoes := 10;
    LSessao.HashSenha := HashSenha('ana123', LSessao.Sal, LSessao.Iteracoes);
    Assert.IsFalse(ConfereSenha('ana124', LSessao));
    Assert.IsFalse(ConfereSenha('', LSessao));
  finally
    LSessao.Free;
  end;
end;

procedure TTestSenha.GerarSal_16BytesDiferentes;
var
  A, B: TBytes;
begin
  A := GerarSal;
  B := GerarSal;
  Assert.AreEqual(16, Integer(Length(A)));
  Assert.AreNotEqual(Hex(A), Hex(B));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestSenha);

end.
