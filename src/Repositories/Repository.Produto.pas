unit Repository.Produto;

interface

uses
  System.Generics.Collections, Infra.Conexao, Model.Produto;

type
  IProdutoRepository = interface
    ['{8D2B4F6A-1C3E-4A5B-7D9F-2E4A6C8B0D35}']
    /// Ativos, por descrição; ABusca procura na descrição ou é o código de barras exato.
    function Listar(const ABusca: string): TObjectList<TProduto>;
    function ObterPorId(AId: Integer): TProduto;
    function ObterPorCodigoBarras(const ACodigo: string): TProduto;
    procedure GravarDoServidor(AProduto: TProduto);
  end;

  TProdutoRepository = class(TInterfacedObject, IProdutoRepository)
  private
    FConexao: IConexao;
    function Consultar(const AWhere: string; const AParams: array of Variant): TObjectList<TProduto>;
    function Um(const AWhere: string; const AParams: array of Variant): TProduto;
  public
    constructor Create(AConexao: IConexao);
    function Listar(const ABusca: string): TObjectList<TProduto>;
    function ObterPorId(AId: Integer): TProduto;
    function ObterPorCodigoBarras(const ACodigo: string): TProduto;
    procedure GravarDoServidor(AProduto: TProduto);
  end;

implementation

uses
  System.SysUtils, FireDAC.Comp.Client, Repository.Parametros;

constructor TProdutoRepository.Create(AConexao: IConexao);
begin
  inherited Create;
  FConexao := AConexao;
end;

function TProdutoRepository.Consultar(const AWhere: string; const AParams: array of Variant): TObjectList<TProduto>;
var
  LQry: TFDQuery;
  P: TProduto;
begin
  Result := TObjectList<TProduto>.Create;
  try
    LQry := FConexao.NovaQuery;
    try
      LQry.Open('SELECT * FROM PRODUTO ' + AWhere, AParams);
      while not LQry.Eof do
      begin
        P := TProduto.Create;
        Result.Add(P);
        P.Id := LQry.FieldByName('ID_SERVIDOR').AsInteger;
        P.Descricao := LQry.FieldByName('DESCRICAO').AsString;
        P.Preco := LQry.FieldByName('PRECO').AsFloat;
        P.Estoque := LQry.FieldByName('ESTOQUE').AsInteger;
        P.CodigoBarras := LQry.FieldByName('CODIGO_BARRAS').AsString;
        P.Ativo := LQry.FieldByName('ATIVO').AsInteger = 1;
        P.AtualizadoEm := LQry.FieldByName('ATUALIZADO_EM').AsString;
        LQry.Next;
      end;
    finally
      LQry.Free;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TProdutoRepository.Um(const AWhere: string; const AParams: array of Variant): TProduto;
var
  LLista: TObjectList<TProduto>;
begin
  LLista := Consultar(AWhere, AParams);
  try
    if LLista.Count = 0 then
      Exit(nil);
    Result := LLista.Extract(LLista[0]);
  finally
    LLista.Free;
  end;
end;

function TProdutoRepository.Listar(const ABusca: string): TObjectList<TProduto>;
begin
  Result := Consultar('WHERE ATIVO = 1 AND (UPPER(DESCRICAO) LIKE :B OR CODIGO_BARRAS = :C) ORDER BY DESCRICAO',
    ['%' + ABusca.Trim.ToUpper + '%', ABusca.Trim]);
end;

function TProdutoRepository.ObterPorId(AId: Integer): TProduto;
begin
  Result := Um('WHERE ID_SERVIDOR = :ID', [AId]);
end;

function TProdutoRepository.ObterPorCodigoBarras(const ACodigo: string): TProduto;
begin
  Result := Um('WHERE CODIGO_BARRAS = :C AND ATIVO = 1', [ACodigo.Trim]);
end;

procedure TProdutoRepository.GravarDoServidor(AProduto: TProduto);
var
  LQry: TFDQuery;
begin
  LQry := FConexao.NovaQuery;
  try
    LQry.SQL.Text :=
      'INSERT INTO PRODUTO (ID_SERVIDOR, DESCRICAO, PRECO, ESTOQUE, CODIGO_BARRAS, ATIVO, ATUALIZADO_EM) ' +
      'VALUES (:ID, :DESCRICAO, :PRECO, :ESTOQUE, :CODIGO, :ATIVO, :ATUALIZADO_EM) ' +
      'ON CONFLICT (ID_SERVIDOR) DO UPDATE SET DESCRICAO = EXCLUDED.DESCRICAO, PRECO = EXCLUDED.PRECO, ' +
      '  ESTOQUE = EXCLUDED.ESTOQUE, CODIGO_BARRAS = EXCLUDED.CODIGO_BARRAS, ATIVO = EXCLUDED.ATIVO, ' +
      '  ATUALIZADO_EM = EXCLUDED.ATUALIZADO_EM';
    LQry.ParamByName('ID').AsInteger := AProduto.Id;
    LQry.ParamByName('DESCRICAO').AsWideString := AProduto.Descricao;
    LQry.ParamByName('PRECO').AsFloat := AProduto.Preco;
    LQry.ParamByName('ESTOQUE').AsInteger := AProduto.Estoque;
    ParamTexto(LQry.ParamByName('CODIGO'), AProduto.CodigoBarras);
    LQry.ParamByName('ATIVO').AsInteger := Ord(AProduto.Ativo);
    ParamTexto(LQry.ParamByName('ATUALIZADO_EM'), AProduto.AtualizadoEm);
    LQry.ExecSQL;
  finally
    LQry.Free;
  end;
end;

end.
