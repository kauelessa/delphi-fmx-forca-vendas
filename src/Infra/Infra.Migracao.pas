unit Infra.Migracao;

{
  Cria e atualiza o banco local na abertura do app.

  Os scripts de database/ vão embutidos no executável como RCDATA (o Android não
  tem a pasta do projeto). Cada script roda numa transação e, se der certo, fica
  registrado em SCHEMA_VERSAO para nunca rodar de novo. Script já publicado não
  se edita: mudança vai num script novo, com o próximo número, aqui e no .rc.
}

interface

uses
  Infra.Conexao;

type
  TScriptMigracao = record
    Nome: string;
    Sql: string;
  end;

  TMigrador = class
  public
    /// Aplica, em ordem, os scripts ainda não registrados. Devolve os nomes aplicados.
    class function Aplicar(AConexao: IConexao; const AScripts: TArray<TScriptMigracao>): TArray<string>; static;
  end;

const
  // mesma ordem do database/ForcaVendasBanco.rc; o recurso tem o nome em maiúsculas, sem ".sql"
  SCRIPTS: array[0..0] of string = ('001_estrutura.sql');

function ScriptsEmbutidos: TArray<TScriptMigracao>;

implementation

uses
  System.SysUtils, System.Classes, System.Types, System.DateUtils, System.Generics.Collections,
  FireDAC.Comp.Client, FireDAC.Comp.Script, FireDAC.Comp.ScriptCommands, FireDAC.Stan.Util
  {$IFDEF MSWINDOWS}, Winapi.Windows{$ENDIF};

function NomeDoRecurso(const AArquivo: string): string;
begin
  Result := ChangeFileExt(AArquivo, '').ToUpper;
end;

function ScriptsEmbutidos: TArray<TScriptMigracao>;
var
  I: Integer;
  LStream: TResourceStream;
  LTexto: TStringStream;
begin
  SetLength(Result, Length(SCRIPTS));
  for I := 0 to High(SCRIPTS) do
  begin
    LStream := TResourceStream.Create(HInstance, NomeDoRecurso(SCRIPTS[I]), RT_RCDATA);
    LTexto := TStringStream.Create('', TEncoding.UTF8);
    try
      LTexto.CopyFrom(LStream, 0);
      Result[I].Nome := SCRIPTS[I];
      Result[I].Sql := LTexto.DataString;
    finally
      LTexto.Free;
      LStream.Free;
    end;
  end;
end;

procedure GarantirTabela(AConexao: IConexao);
begin
  AConexao.Connection.ExecSQL(
    'CREATE TABLE IF NOT EXISTS SCHEMA_VERSAO (SCRIPT TEXT PRIMARY KEY, APLICADO_EM TEXT NOT NULL)');
end;

function JaAplicado(AConexao: IConexao; const ANome: string): Boolean;
begin
  Result := AConexao.Connection.ExecSQLScalar(
    'SELECT COUNT(*) FROM SCHEMA_VERSAO WHERE UPPER(SCRIPT) = UPPER(:S)', [ANome]) > 0;
end;

procedure Executar(AConexao: IConexao; const AScript: TScriptMigracao);
var
  LScript: TFDScript;
begin
  LScript := TFDScript.Create(nil);
  try
    LScript.Connection := AConexao.Connection;
    LScript.ScriptOptions.BreakOnError := True;
    LScript.ScriptOptions.CommitEachNCommands := 0;
    LScript.SQLScripts.Add.SQL.Text := AScript.Sql;
    if not LScript.ValidateAll or not LScript.ExecuteAll or (LScript.TotalErrors > 0) then
      raise Exception.CreateFmt('Falha no script de migração %s.', [AScript.Nome]);
  finally
    LScript.Free;
  end;
end;

class function TMigrador.Aplicar(AConexao: IConexao; const AScripts: TArray<TScriptMigracao>): TArray<string>;
var
  LScript: TScriptMigracao;
  LAplicados: TList<string>;
begin
  GarantirTabela(AConexao);
  LAplicados := TList<string>.Create;
  try
    for LScript in AScripts do
    begin
      if JaAplicado(AConexao, LScript.Nome) then
        Continue;
      AConexao.Connection.StartTransaction;
      try
        Executar(AConexao, LScript);
        AConexao.Connection.ExecSQL('INSERT INTO SCHEMA_VERSAO (SCRIPT, APLICADO_EM) VALUES (:S, :D)',
          [LScript.Nome, DateToISO8601(Now, False)]);
        AConexao.Connection.Commit;
      except
        AConexao.Connection.Rollback;
        raise;
      end;
      LAplicados.Add(LScript.Nome);
    end;
    Result := LAplicados.ToArray;
  finally
    LAplicados.Free;
  end;
end;

end.
