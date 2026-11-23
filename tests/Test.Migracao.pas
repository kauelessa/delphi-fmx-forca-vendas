unit Test.Migracao;

interface

uses
  DUnitX.TestFramework, Infra.Conexao, Infra.Migracao;

type
  [TestFixture]
  TTestMigracao = class
  private
    FConexao: IConexao;
    function Tabelas: string;
    function Contar(const ASql: string): Integer;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;
    [Test]
    procedure Aplicar_BancoVazio_CriaTabelasERegistraVersao;
    [Test]
    procedure Aplicar_DuasVezes_NaoReaplica;
    [Test]
    procedure Aplicar_ScriptComErro_NaoRegistra;
    [Test]
    procedure ScriptsEmbutidos_TemOsArquivosDoRc;
  end;

implementation

uses
  System.SysUtils, FireDAC.Comp.Client;

procedure TTestMigracao.Setup;
begin
  FConexao := TConexaoSQLite.Create(':memory:');
end;

procedure TTestMigracao.TearDown;
begin
  FConexao := nil;
end;

function TTestMigracao.Contar(const ASql: string): Integer;
begin
  Result := FConexao.Connection.ExecSQLScalar(ASql);
end;

function TTestMigracao.Tabelas: string;
var
  LQry: TFDQuery;
begin
  Result := '';
  LQry := FConexao.NovaQuery;
  try
    LQry.Open('SELECT NAME FROM SQLITE_MASTER WHERE TYPE = ''table'' ORDER BY NAME');
    while not LQry.Eof do
    begin
      Result := Result + LQry.Fields[0].AsString + ',';
      LQry.Next;
    end;
  finally
    LQry.Free;
  end;
end;

procedure TTestMigracao.Aplicar_BancoVazio_CriaTabelasERegistraVersao;
var
  LAplicados: TArray<string>;
  LTabela: string;
begin
  LAplicados := TMigrador.Aplicar(FConexao, ScriptsEmbutidos);
  Assert.AreEqual(1, Integer(Length(LAplicados)));
  Assert.AreEqual('001_estrutura.sql', LAplicados[0]);
  Assert.AreEqual(1, Contar('SELECT COUNT(*) FROM SCHEMA_VERSAO WHERE SCRIPT = ''001_estrutura.sql'''));
  for LTabela in ['CLIENTE', 'PRODUTO', 'PEDIDO', 'PEDIDO_ITEM', 'VISITA', 'SESSAO_LOCAL', 'SYNC_MARCA', 'CONFIG'] do
    Assert.Contains(Tabelas, LTabela + ',', 'falta a tabela ' + LTabela);
end;

procedure TTestMigracao.Aplicar_DuasVezes_NaoReaplica;
begin
  TMigrador.Aplicar(FConexao, ScriptsEmbutidos);
  Assert.AreEqual(0, Integer(Length(TMigrador.Aplicar(FConexao, ScriptsEmbutidos))));
end;

procedure TTestMigracao.Aplicar_ScriptComErro_NaoRegistra;
var
  LScripts: TArray<TScriptMigracao>;
begin
  SetLength(LScripts, 1);
  LScripts[0].Nome := '999_quebrado.sql';
  LScripts[0].Sql := 'CREATE TABLE OK_1 (ID INTEGER);' + sLineBreak + 'ISSO NAO E SQL;';
  Assert.WillRaise(
    procedure
    begin
      TMigrador.Aplicar(FConexao, LScripts);
    end);
  Assert.AreEqual(0, Contar('SELECT COUNT(*) FROM SCHEMA_VERSAO'));
  Assert.DoesNotContain(Tabelas, 'OK_1,', 'a transação devia desfazer o que o script já tinha criado');
end;

procedure TTestMigracao.ScriptsEmbutidos_TemOsArquivosDoRc;
var
  LScripts: TArray<TScriptMigracao>;
  I: Integer;
begin
  LScripts := ScriptsEmbutidos;
  Assert.AreEqual(Integer(Length(SCRIPTS)), Integer(Length(LScripts)));
  for I := 0 to High(LScripts) do
  begin
    Assert.AreEqual(SCRIPTS[I], LScripts[I].Nome);
    Assert.IsTrue(LScripts[I].Sql.Trim <> '', 'script vazio: ' + LScripts[I].Nome);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestMigracao);

end.
