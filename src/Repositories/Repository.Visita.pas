unit Repository.Visita;

interface

uses
  System.Generics.Collections, Infra.Conexao, Model.Visita;

type
  IVisitaRepository = interface
    ['{9E1A3C5B-7D9F-4B2A-6C8E-0A2C4E6A8C68}']
    procedure Gravar(AVisita: TVisita);
    function Listar: TObjectList<TVisita>;
    function ListarPendentes: TObjectList<TVisita>;
    procedure MarcarEnviado(AIdLocal, AIdServidor: Integer);
    procedure MarcarRecusado(AIdLocal: Integer; const AMotivo: string);
    /// Recebida da API (por UUID); não mexe em visita do aparelho ainda pendente.
    procedure GravarDoServidor(AVisita: TVisita);
  end;

  TVisitaRepository = class(TInterfacedObject, IVisitaRepository)
  private
    FConexao: IConexao;
    function Consultar(const AWhere: string; const AParams: array of Variant): TObjectList<TVisita>;
  public
    constructor Create(AConexao: IConexao);
    procedure Gravar(AVisita: TVisita);
    function Listar: TObjectList<TVisita>;
    function ListarPendentes: TObjectList<TVisita>;
    procedure MarcarEnviado(AIdLocal, AIdServidor: Integer);
    procedure MarcarRecusado(AIdLocal: Integer; const AMotivo: string);
    procedure GravarDoServidor(AVisita: TVisita);
  end;

implementation

uses
  System.SysUtils, System.Variants, FireDAC.Comp.Client, Model.Sync, Repository.Parametros;

constructor TVisitaRepository.Create(AConexao: IConexao);
begin
  inherited Create;
  FConexao := AConexao;
end;

function TVisitaRepository.Consultar(const AWhere: string; const AParams: array of Variant): TObjectList<TVisita>;
var
  LQry: TFDQuery;
  V: TVisita;
begin
  Result := TObjectList<TVisita>.Create;
  try
    LQry := FConexao.NovaQuery;
    try
      LQry.Open('SELECT V.*, C.NOME AS CLIENTE_NOME FROM VISITA V ' +
        'LEFT JOIN CLIENTE C ON C.ID_LOCAL = V.CLIENTE_ID_LOCAL ' + AWhere, AParams);
      while not LQry.Eof do
      begin
        V := TVisita.Create;
        Result.Add(V);
        V.IdLocal := LQry.FieldByName('ID_LOCAL').AsInteger;
        V.IdServidor := LQry.FieldByName('ID_SERVIDOR').AsInteger;
        V.Uuid := LQry.FieldByName('UUID').AsString;
        V.ClienteIdLocal := LQry.FieldByName('CLIENTE_ID_LOCAL').AsInteger;
        V.ClienteNome := LQry.FieldByName('CLIENTE_NOME').AsString;
        V.Data := DeDataIso(LQry.FieldByName('DATA_VISITA').AsString);
        V.Motivo := TMotivoVisita.DeApi(LQry.FieldByName('MOTIVO').AsString);
        V.Observacao := LQry.FieldByName('OBSERVACAO').AsString;
        V.TemLocal := not LQry.FieldByName('LATITUDE').IsNull;
        V.Latitude := LQry.FieldByName('LATITUDE').AsFloat;
        V.Longitude := LQry.FieldByName('LONGITUDE').AsFloat;
        V.Precisao := LQry.FieldByName('PRECISAO_M').AsFloat;
        V.Situacao := TSituacaoSync.DeTexto(LQry.FieldByName('SITUACAO_SYNC').AsString);
        V.MotivoRecusa := LQry.FieldByName('MOTIVO_RECUSA').AsString;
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

procedure TVisitaRepository.Gravar(AVisita: TVisita);
var
  LQry: TFDQuery;
begin
  LQry := FConexao.NovaQuery;
  try
    if AVisita.IdLocal = 0 then
      LQry.SQL.Text :=
        'INSERT INTO VISITA (ID_SERVIDOR, UUID, CLIENTE_ID_LOCAL, DATA_VISITA, MOTIVO, OBSERVACAO, LATITUDE, ' +
        '  LONGITUDE, PRECISAO_M, SITUACAO_SYNC, MOTIVO_RECUSA) ' +
        'VALUES (:ID_SERVIDOR, :UUID, :CLIENTE, :DATA, :MOTIVO, :OBS, :LAT, :LON, :PRECISAO, :SITUACAO, :RECUSA)'
    else
      LQry.SQL.Text :=
        'UPDATE VISITA SET ID_SERVIDOR = :ID_SERVIDOR, UUID = :UUID, CLIENTE_ID_LOCAL = :CLIENTE, ' +
        '  DATA_VISITA = :DATA, MOTIVO = :MOTIVO, OBSERVACAO = :OBS, LATITUDE = :LAT, LONGITUDE = :LON, ' +
        '  PRECISAO_M = :PRECISAO, SITUACAO_SYNC = :SITUACAO, MOTIVO_RECUSA = :RECUSA WHERE ID_LOCAL = :ID_LOCAL';
    ParamInteiro(LQry.ParamByName('ID_SERVIDOR'), AVisita.IdServidor);
    LQry.ParamByName('UUID').AsString := AVisita.Uuid;
    LQry.ParamByName('CLIENTE').AsInteger := AVisita.ClienteIdLocal;
    LQry.ParamByName('DATA').AsString := DataIso(AVisita.Data);
    LQry.ParamByName('MOTIVO').AsString := AVisita.Motivo.ToApi;
    ParamTexto(LQry.ParamByName('OBS'), AVisita.Observacao);
    ParamReal(LQry.ParamByName('LAT'), AVisita.Latitude, AVisita.TemLocal);
    ParamReal(LQry.ParamByName('LON'), AVisita.Longitude, AVisita.TemLocal);
    ParamReal(LQry.ParamByName('PRECISAO'), AVisita.Precisao, AVisita.TemLocal);
    LQry.ParamByName('SITUACAO').AsString := AVisita.Situacao.ToString;
    ParamTexto(LQry.ParamByName('RECUSA'), AVisita.MotivoRecusa);
    if AVisita.IdLocal <> 0 then
      LQry.ParamByName('ID_LOCAL').AsInteger := AVisita.IdLocal;
    LQry.ExecSQL;
    if AVisita.IdLocal = 0 then
      AVisita.IdLocal := FConexao.Connection.ExecSQLScalar('SELECT LAST_INSERT_ROWID()');
  finally
    LQry.Free;
  end;
end;

function TVisitaRepository.Listar: TObjectList<TVisita>;
begin
  Result := Consultar('ORDER BY V.DATA_VISITA DESC, V.ID_LOCAL DESC', []);
end;

function TVisitaRepository.ListarPendentes: TObjectList<TVisita>;
begin
  Result := Consultar('WHERE V.SITUACAO_SYNC = ''PENDENTE'' ORDER BY V.ID_LOCAL', []);
end;

procedure TVisitaRepository.MarcarEnviado(AIdLocal, AIdServidor: Integer);
begin
  FConexao.Connection.ExecSQL('UPDATE VISITA SET ID_SERVIDOR = :S, SITUACAO_SYNC = ''ENVIADO'', MOTIVO_RECUSA = NULL ' +
    'WHERE ID_LOCAL = :L', [AIdServidor, AIdLocal]);
end;

procedure TVisitaRepository.MarcarRecusado(AIdLocal: Integer; const AMotivo: string);
begin
  FConexao.Connection.ExecSQL('UPDATE VISITA SET SITUACAO_SYNC = ''RECUSADO'', MOTIVO_RECUSA = :M WHERE ID_LOCAL = :L',
    [AMotivo, AIdLocal]);
end;

procedure TVisitaRepository.GravarDoServidor(AVisita: TVisita);
var
  LIdLocal: Variant;
begin
  LIdLocal := FConexao.Connection.ExecSQLScalar('SELECT ID_LOCAL FROM VISITA WHERE UUID = :U', [AVisita.Uuid]);
  if not (VarIsNull(LIdLocal) or VarIsEmpty(LIdLocal)) then
  begin
    // já está no aparelho; só confirma o id se ela tinha ido e voltado
    FConexao.Connection.ExecSQL('UPDATE VISITA SET ID_SERVIDOR = :S WHERE ID_LOCAL = :L AND SITUACAO_SYNC <> ''PENDENTE''',
      [AVisita.IdServidor, Integer(LIdLocal)]);
    Exit;
  end;
  AVisita.IdLocal := 0;
  AVisita.Situacao := TSituacaoSync.Enviado;
  Gravar(AVisita);
end;

end.
