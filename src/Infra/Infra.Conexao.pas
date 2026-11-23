unit Infra.Conexao;

interface

uses
  FireDAC.Comp.Client;

type
  IConexao = interface
    ['{7B3E1C5A-2D4F-4A6B-9C8E-0F1A3B5C7D92}']
    function Connection: TFDConnection;
    function NovaQuery: TFDQuery;
  end;

  TConexaoSQLite = class(TInterfacedObject, IConexao)
  private
    FConnection: TFDConnection;
  public
    /// ':memory:' cria um banco só em memória (testes).
    constructor Create(const AArquivo: string);
    destructor Destroy; override;
    function Connection: TFDConnection;
    function NovaQuery: TFDQuery;
  end;

/// Banco do app, na pasta de documentos do aparelho.
function Conexao: IConexao;
function ArquivoBanco: string;

implementation

uses
  System.SysUtils, System.IOUtils, FireDAC.Stan.Def, FireDAC.Stan.Async, FireDAC.Stan.Intf,
  FireDAC.DApt, FireDAC.Phys, FireDAC.Phys.SQLite, FireDAC.Phys.SQLiteDef,
  FireDAC.Phys.SQLiteWrapper.Stat;

var
  GConexao: IConexao;

function ArquivoBanco: string;
begin
  Result := TPath.Combine(TPath.GetDocumentsPath, 'forcavendas.db');
end;

function Conexao: IConexao;
begin
  if GConexao = nil then
    GConexao := TConexaoSQLite.Create(ArquivoBanco);
  Result := GConexao;
end;

constructor TConexaoSQLite.Create(const AArquivo: string);
begin
  inherited Create;
  FConnection := TFDConnection.Create(nil);
  FConnection.DriverName := 'SQLite';
  FConnection.LoginPrompt := False;
  FConnection.Params.Values['Database'] := AArquivo;
  FConnection.Params.Values['ForeignKeys'] := 'On';
  FConnection.Params.Values['StringFormat'] := 'Unicode';
  FConnection.Params.Values['LockingMode'] := 'Normal';
  // sem cursor de espera: o app roda em FMX (Windows e Android) e os testes em console
  FConnection.ResourceOptions.SilentMode := True;
  FConnection.Open;
end;

destructor TConexaoSQLite.Destroy;
begin
  FConnection.Free;
  inherited;
end;

function TConexaoSQLite.Connection: TFDConnection;
begin
  Result := FConnection;
end;

function TConexaoSQLite.NovaQuery: TFDQuery;
begin
  Result := TFDQuery.Create(nil);
  Result.Connection := FConnection;
end;

end.
