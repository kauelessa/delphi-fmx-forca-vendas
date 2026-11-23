unit Repository.Config;

interface

uses
  Infra.Conexao;

type
  IConfigRepository = interface
    ['{2A4C6E8F-0B1D-4F3A-5C7E-9B1D3F5A7C46}']
    function Ler(const AChave, APadrao: string): string;
    procedure Gravar(const AChave, AValor: string);
  end;

  TConfigRepository = class(TInterfacedObject, IConfigRepository)
  private
    FConexao: IConexao;
  public
    constructor Create(AConexao: IConexao);
    function Ler(const AChave, APadrao: string): string;
    procedure Gravar(const AChave, AValor: string);
  end;

implementation

uses
  System.Variants;

constructor TConfigRepository.Create(AConexao: IConexao);
begin
  inherited Create;
  FConexao := AConexao;
end;

function TConfigRepository.Ler(const AChave, APadrao: string): string;
var
  LValor: Variant;
begin
  LValor := FConexao.Connection.ExecSQLScalar('SELECT VALOR FROM CONFIG WHERE CHAVE = :C', [AChave]);
  if VarIsNull(LValor) or VarIsEmpty(LValor) then
    Result := APadrao
  else
    Result := LValor;
end;

procedure TConfigRepository.Gravar(const AChave, AValor: string);
begin
  FConexao.Connection.ExecSQL('INSERT INTO CONFIG (CHAVE, VALOR) VALUES (:C, :V) ' +
    'ON CONFLICT (CHAVE) DO UPDATE SET VALOR = EXCLUDED.VALOR', [AChave, AValor]);
end;

end.
