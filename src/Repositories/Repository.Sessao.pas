unit Repository.Sessao;

interface

uses
  Infra.Conexao, Model.Sessao;

type
  ISessaoRepository = interface
    ['{0B2D4F6A-8C1E-4A3B-5D7F-1B3D5F7A9C79}']
    /// nil quando ninguém entrou neste aparelho ainda.
    function Obter: TSessaoLocal;
    procedure Gravar(ASessao: TSessaoLocal);
    procedure Apagar;
    /// Apaga tudo o que é do vendedor (cadastros, pedidos, visitas, marcas); CONFIG fica.
    procedure ApagarDadosDoUsuario;
    /// Algo criado ou alterado no aparelho que a API ainda não recebeu.
    function TemPendencias: Boolean;
    /// Marca de tempo do servidor do último recebimento; '' = nunca recebeu.
    function MarcaSync(const AEntidade: string): string;
    procedure GravarMarcaSync(const AEntidade, AServidorEm: string);
  end;

  TSessaoRepository = class(TInterfacedObject, ISessaoRepository)
  private
    FConexao: IConexao;
  public
    constructor Create(AConexao: IConexao);
    function Obter: TSessaoLocal;
    procedure Gravar(ASessao: TSessaoLocal);
    procedure Apagar;
    procedure ApagarDadosDoUsuario;
    function TemPendencias: Boolean;
    function MarcaSync(const AEntidade: string): string;
    procedure GravarMarcaSync(const AEntidade, AServidorEm: string);
  end;

implementation

uses
  System.SysUtils, System.Variants, FireDAC.Comp.Client, Repository.Parametros;

constructor TSessaoRepository.Create(AConexao: IConexao);
begin
  inherited Create;
  FConexao := AConexao;
end;

function TSessaoRepository.Obter: TSessaoLocal;
var
  LQry: TFDQuery;
begin
  LQry := FConexao.NovaQuery;
  try
    LQry.Open('SELECT * FROM SESSAO_LOCAL WHERE ID = 1');
    if LQry.IsEmpty then
      Exit(nil);
    Result := TSessaoLocal.Create;
    Result.UsuarioId := LQry.FieldByName('USUARIO_ID').AsInteger;
    Result.Login := LQry.FieldByName('LOGIN').AsString;
    Result.Nome := LQry.FieldByName('NOME').AsString;
    Result.HashSenha := LQry.FieldByName('HASH_SENHA').AsBytes;
    Result.Sal := LQry.FieldByName('SAL').AsBytes;
    Result.Iteracoes := LQry.FieldByName('ITERACOES').AsInteger;
    Result.RefreshCifrado := LQry.FieldByName('REFRESH_CIFRADO').AsBytes;
    Result.Biometria := LQry.FieldByName('BIOMETRIA').AsInteger = 1;
  finally
    LQry.Free;
  end;
end;

procedure TSessaoRepository.Gravar(ASessao: TSessaoLocal);
var
  LQry: TFDQuery;
begin
  LQry := FConexao.NovaQuery;
  try
    LQry.SQL.Text := 'INSERT OR REPLACE INTO SESSAO_LOCAL (ID, USUARIO_ID, LOGIN, NOME, HASH_SENHA, SAL, ITERACOES, ' +
      'REFRESH_CIFRADO, BIOMETRIA) VALUES (1, :USUARIO, :LOGIN, :NOME, :HASH, :SAL, :ITERACOES, :REFRESH, :BIOMETRIA)';
    LQry.ParamByName('USUARIO').AsInteger := ASessao.UsuarioId;
    LQry.ParamByName('LOGIN').AsWideString := ASessao.Login;
    LQry.ParamByName('NOME').AsWideString := ASessao.Nome;
    ParamBlob(LQry.ParamByName('HASH'), ASessao.HashSenha);
    ParamBlob(LQry.ParamByName('SAL'), ASessao.Sal);
    LQry.ParamByName('ITERACOES').AsInteger := ASessao.Iteracoes;
    ParamBlob(LQry.ParamByName('REFRESH'), ASessao.RefreshCifrado);
    LQry.ParamByName('BIOMETRIA').AsInteger := Ord(ASessao.Biometria);
    LQry.ExecSQL;
  finally
    LQry.Free;
  end;
end;

procedure TSessaoRepository.Apagar;
begin
  FConexao.Connection.ExecSQL('DELETE FROM SESSAO_LOCAL');
end;

procedure TSessaoRepository.ApagarDadosDoUsuario;
begin
  FConexao.Connection.StartTransaction;
  try
    FConexao.Connection.ExecSQL('DELETE FROM PEDIDO_ITEM');
    FConexao.Connection.ExecSQL('DELETE FROM PEDIDO');
    FConexao.Connection.ExecSQL('DELETE FROM VISITA');
    FConexao.Connection.ExecSQL('DELETE FROM CLIENTE');
    FConexao.Connection.ExecSQL('DELETE FROM PRODUTO');
    FConexao.Connection.ExecSQL('DELETE FROM SYNC_MARCA');
    FConexao.Connection.ExecSQL('DELETE FROM SESSAO_LOCAL');
    FConexao.Connection.Commit;
  except
    FConexao.Connection.Rollback;
    raise;
  end;
end;

function TSessaoRepository.TemPendencias: Boolean;
begin
  Result := FConexao.Connection.ExecSQLScalar(
    'SELECT (SELECT COUNT(*) FROM CLIENTE WHERE SITUACAO_SYNC IN (''PENDENTE'', ''RECUSADO'') ' +
    '          OR LOCAL_PENDENTE = 1 OR FOTO_PENDENTE = 1) + ' +
    '       (SELECT COUNT(*) FROM PEDIDO WHERE SITUACAO_SYNC IN (''PENDENTE'', ''RECUSADO'')) + ' +
    '       (SELECT COUNT(*) FROM VISITA WHERE SITUACAO_SYNC IN (''PENDENTE'', ''RECUSADO''))') > 0;
end;

function TSessaoRepository.MarcaSync(const AEntidade: string): string;
var
  LValor: Variant;
begin
  LValor := FConexao.Connection.ExecSQLScalar('SELECT SERVIDOR_EM FROM SYNC_MARCA WHERE ENTIDADE = :E', [AEntidade]);
  if VarIsNull(LValor) or VarIsEmpty(LValor) then
    Result := ''
  else
    Result := LValor;
end;

procedure TSessaoRepository.GravarMarcaSync(const AEntidade, AServidorEm: string);
begin
  FConexao.Connection.ExecSQL('INSERT INTO SYNC_MARCA (ENTIDADE, SERVIDOR_EM) VALUES (:E, :S) ' +
    'ON CONFLICT (ENTIDADE) DO UPDATE SET SERVIDOR_EM = EXCLUDED.SERVIDOR_EM', [AEntidade, AServidorEm]);
end;

end.
