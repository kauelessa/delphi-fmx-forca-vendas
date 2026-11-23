unit Repository.Cliente;

interface

uses
  System.Generics.Collections, Infra.Conexao, Model.Cliente;

type
  IClienteRepository = interface
    ['{3F6A8C1E-5B2D-4E7F-9A0C-1D3E5F7A9B24}']
    /// Ativos, por nome; ABusca procura no nome e no documento.
    function Listar(const ABusca: string): TObjectList<TCliente>;
    function ObterPorIdLocal(AIdLocal: Integer): TCliente;
    function ObterPorIdServidor(AIdServidor: Integer): TCliente;
    /// Insere (IdLocal = 0) ou atualiza o que o aparelho mexe.
    procedure Gravar(ACliente: TCliente);
    /// Recebido da API: o servidor vence nos cadastros, mas localização/foto ainda não enviadas ficam.
    procedure GravarDoServidor(ACliente: TCliente);
    /// Clientes criados no aparelho e ainda não aceitos pela API.
    function ListarPendentes: TObjectList<TCliente>;
    /// Já existem na API e têm localização ou foto para enviar.
    function ListarComAlteracaoPendente: TObjectList<TCliente>;
    procedure MarcarEnviado(AIdLocal, AIdServidor: Integer);
    procedure MarcarRecusado(AIdLocal: Integer; const AMotivo: string);
    procedure MarcarLocalEnviado(AIdLocal: Integer);
    procedure MarcarFotoEnviada(AIdLocal: Integer);
  end;

  TClienteRepository = class(TInterfacedObject, IClienteRepository)
  private
    FConexao: IConexao;
    function Consultar(const AWhere: string; const AParams: array of Variant; AComFoto: Boolean): TObjectList<TCliente>;
    function Um(const AWhere: string; const AParams: array of Variant): TCliente;
  public
    constructor Create(AConexao: IConexao);
    function Listar(const ABusca: string): TObjectList<TCliente>;
    function ObterPorIdLocal(AIdLocal: Integer): TCliente;
    function ObterPorIdServidor(AIdServidor: Integer): TCliente;
    procedure Gravar(ACliente: TCliente);
    procedure GravarDoServidor(ACliente: TCliente);
    function ListarPendentes: TObjectList<TCliente>;
    function ListarComAlteracaoPendente: TObjectList<TCliente>;
    procedure MarcarEnviado(AIdLocal, AIdServidor: Integer);
    procedure MarcarRecusado(AIdLocal: Integer; const AMotivo: string);
    procedure MarcarLocalEnviado(AIdLocal: Integer);
    procedure MarcarFotoEnviada(AIdLocal: Integer);
  end;

implementation

uses
  System.SysUtils, System.Variants, Data.DB, FireDAC.Comp.Client, Model.Sync, Repository.Parametros;

const
  // a foto só vem quando pedida (detalhe e envio); a lista não precisa dela
  CAMPOS = 'ID_LOCAL, ID_SERVIDOR, UUID, NOME, DOCUMENTO, EMAIL, TELEFONE, LATITUDE, LONGITUDE, TEM_FOTO, ' +
    'ATIVO, ATUALIZADO_EM, SITUACAO_SYNC, MOTIVO_RECUSA, LOCAL_PENDENTE, FOTO_PENDENTE';

constructor TClienteRepository.Create(AConexao: IConexao);
begin
  inherited Create;
  FConexao := AConexao;
end;

function TClienteRepository.Consultar(const AWhere: string; const AParams: array of Variant;
  AComFoto: Boolean): TObjectList<TCliente>;
var
  LQry: TFDQuery;
  C: TCliente;
  LCampos: string;
begin
  LCampos := CAMPOS;
  if AComFoto then
    LCampos := LCampos + ', FOTO';
  Result := TObjectList<TCliente>.Create;
  try
    LQry := FConexao.NovaQuery;
    try
      LQry.Open('SELECT ' + LCampos + ' FROM CLIENTE ' + AWhere, AParams);
      while not LQry.Eof do
      begin
        C := TCliente.Create;
        Result.Add(C);
        C.IdLocal := LQry.FieldByName('ID_LOCAL').AsInteger;
        C.IdServidor := LQry.FieldByName('ID_SERVIDOR').AsInteger;
        C.Uuid := LQry.FieldByName('UUID').AsString;
        C.Nome := LQry.FieldByName('NOME').AsString;
        C.Documento := LQry.FieldByName('DOCUMENTO').AsString;
        C.Email := LQry.FieldByName('EMAIL').AsString;
        C.Telefone := LQry.FieldByName('TELEFONE').AsString;
        C.TemLocal := not LQry.FieldByName('LATITUDE').IsNull;
        C.Latitude := LQry.FieldByName('LATITUDE').AsFloat;
        C.Longitude := LQry.FieldByName('LONGITUDE').AsFloat;
        C.TemFoto := LQry.FieldByName('TEM_FOTO').AsInteger = 1;
        C.Ativo := LQry.FieldByName('ATIVO').AsInteger = 1;
        C.AtualizadoEm := LQry.FieldByName('ATUALIZADO_EM').AsString;
        C.Situacao := TSituacaoSync.DeTexto(LQry.FieldByName('SITUACAO_SYNC').AsString);
        C.MotivoRecusa := LQry.FieldByName('MOTIVO_RECUSA').AsString;
        C.LocalPendente := LQry.FieldByName('LOCAL_PENDENTE').AsInteger = 1;
        C.FotoPendente := LQry.FieldByName('FOTO_PENDENTE').AsInteger = 1;
        if AComFoto then
          C.Foto := LQry.FieldByName('FOTO').AsBytes;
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

function TClienteRepository.Um(const AWhere: string; const AParams: array of Variant): TCliente;
var
  LLista: TObjectList<TCliente>;
begin
  LLista := Consultar(AWhere, AParams, True);
  try
    if LLista.Count = 0 then
      Exit(nil);
    Result := LLista.Extract(LLista[0]);
  finally
    LLista.Free;
  end;
end;

function TClienteRepository.Listar(const ABusca: string): TObjectList<TCliente>;
var
  LBusca: string;
begin
  LBusca := '%' + ABusca.Trim.ToUpper + '%';
  Result := Consultar('WHERE ATIVO = 1 AND (UPPER(NOME) LIKE :B OR DOCUMENTO LIKE :B) ORDER BY NOME',
    [LBusca], False);
end;

function TClienteRepository.ObterPorIdLocal(AIdLocal: Integer): TCliente;
begin
  Result := Um('WHERE ID_LOCAL = :ID', [AIdLocal]);
end;

function TClienteRepository.ObterPorIdServidor(AIdServidor: Integer): TCliente;
begin
  Result := Um('WHERE ID_SERVIDOR = :ID', [AIdServidor]);
end;

procedure TClienteRepository.Gravar(ACliente: TCliente);
var
  LQry: TFDQuery;
begin
  LQry := FConexao.NovaQuery;
  try
    if ACliente.IdLocal = 0 then
      LQry.SQL.Text :=
        'INSERT INTO CLIENTE (ID_SERVIDOR, UUID, NOME, DOCUMENTO, EMAIL, TELEFONE, LATITUDE, LONGITUDE, FOTO, ' +
        '  TEM_FOTO, ATIVO, ATUALIZADO_EM, SITUACAO_SYNC, MOTIVO_RECUSA, LOCAL_PENDENTE, FOTO_PENDENTE) ' +
        'VALUES (:ID_SERVIDOR, :UUID, :NOME, :DOCUMENTO, :EMAIL, :TELEFONE, :LATITUDE, :LONGITUDE, :FOTO, ' +
        '  :TEM_FOTO, :ATIVO, :ATUALIZADO_EM, :SITUACAO_SYNC, :MOTIVO_RECUSA, :LOCAL_PENDENTE, :FOTO_PENDENTE)'
    else
      LQry.SQL.Text :=
        'UPDATE CLIENTE SET ID_SERVIDOR = :ID_SERVIDOR, UUID = :UUID, NOME = :NOME, DOCUMENTO = :DOCUMENTO, ' +
        '  EMAIL = :EMAIL, TELEFONE = :TELEFONE, LATITUDE = :LATITUDE, LONGITUDE = :LONGITUDE, FOTO = :FOTO, ' +
        '  TEM_FOTO = :TEM_FOTO, ATIVO = :ATIVO, ATUALIZADO_EM = :ATUALIZADO_EM, SITUACAO_SYNC = :SITUACAO_SYNC, ' +
        '  MOTIVO_RECUSA = :MOTIVO_RECUSA, LOCAL_PENDENTE = :LOCAL_PENDENTE, FOTO_PENDENTE = :FOTO_PENDENTE ' +
        'WHERE ID_LOCAL = :ID_LOCAL';
    ParamInteiro(LQry.ParamByName('ID_SERVIDOR'), ACliente.IdServidor);
    ParamTexto(LQry.ParamByName('UUID'), ACliente.Uuid);
    LQry.ParamByName('NOME').AsWideString := ACliente.Nome;
    ParamTexto(LQry.ParamByName('DOCUMENTO'), ACliente.Documento);
    ParamTexto(LQry.ParamByName('EMAIL'), ACliente.Email);
    ParamTexto(LQry.ParamByName('TELEFONE'), ACliente.Telefone);
    ParamReal(LQry.ParamByName('LATITUDE'), ACliente.Latitude, ACliente.TemLocal);
    ParamReal(LQry.ParamByName('LONGITUDE'), ACliente.Longitude, ACliente.TemLocal);
    ParamBlob(LQry.ParamByName('FOTO'), ACliente.Foto);
    LQry.ParamByName('TEM_FOTO').AsInteger := Ord(ACliente.TemFoto or (Length(ACliente.Foto) > 0));
    LQry.ParamByName('ATIVO').AsInteger := Ord(ACliente.Ativo);
    ParamTexto(LQry.ParamByName('ATUALIZADO_EM'), ACliente.AtualizadoEm);
    LQry.ParamByName('SITUACAO_SYNC').AsString := ACliente.Situacao.ToString;
    ParamTexto(LQry.ParamByName('MOTIVO_RECUSA'), ACliente.MotivoRecusa);
    LQry.ParamByName('LOCAL_PENDENTE').AsInteger := Ord(ACliente.LocalPendente);
    LQry.ParamByName('FOTO_PENDENTE').AsInteger := Ord(ACliente.FotoPendente);
    if ACliente.IdLocal <> 0 then
      LQry.ParamByName('ID_LOCAL').AsInteger := ACliente.IdLocal;
    LQry.ExecSQL;
    if ACliente.IdLocal = 0 then
      ACliente.IdLocal := FConexao.Connection.ExecSQLScalar('SELECT LAST_INSERT_ROWID()');
  finally
    LQry.Free;
  end;
end;

procedure TClienteRepository.GravarDoServidor(ACliente: TCliente);
var
  LLocal: TCliente;
begin
  LLocal := Um('WHERE ID_SERVIDOR = :ID OR (UUID IS NOT NULL AND UUID = :UUID)', [ACliente.IdServidor, ACliente.Uuid]);
  try
    if LLocal = nil then
    begin
      ACliente.IdLocal := 0;
      ACliente.Situacao := TSituacaoSync.Sincronizado;
      ACliente.LocalPendente := False;
      ACliente.FotoPendente := False;
      Gravar(ACliente);
      Exit;
    end;
    // o servidor vence no cadastro; o que o aparelho ainda não mandou continua
    LLocal.IdServidor := ACliente.IdServidor;
    LLocal.Nome := ACliente.Nome;
    LLocal.Documento := ACliente.Documento;
    LLocal.Email := ACliente.Email;
    LLocal.Telefone := ACliente.Telefone;
    LLocal.Ativo := ACliente.Ativo;
    LLocal.AtualizadoEm := ACliente.AtualizadoEm;
    if not LLocal.LocalPendente then
    begin
      LLocal.TemLocal := ACliente.TemLocal;
      LLocal.Latitude := ACliente.Latitude;
      LLocal.Longitude := ACliente.Longitude;
    end;
    if not LLocal.FotoPendente then
      LLocal.TemFoto := ACliente.TemFoto;
    LLocal.Situacao := TSituacaoSync.Sincronizado;
    LLocal.MotivoRecusa := '';
    Gravar(LLocal);
    ACliente.IdLocal := LLocal.IdLocal;
  finally
    LLocal.Free;
  end;
end;

function TClienteRepository.ListarPendentes: TObjectList<TCliente>;
begin
  Result := Consultar('WHERE SITUACAO_SYNC = ''PENDENTE'' ORDER BY ID_LOCAL', [], False);
end;

function TClienteRepository.ListarComAlteracaoPendente: TObjectList<TCliente>;
begin
  Result := Consultar('WHERE ID_SERVIDOR IS NOT NULL AND (LOCAL_PENDENTE = 1 OR FOTO_PENDENTE = 1) ORDER BY ID_LOCAL',
    [], True);
end;

procedure TClienteRepository.MarcarEnviado(AIdLocal, AIdServidor: Integer);
begin
  FConexao.Connection.ExecSQL('UPDATE CLIENTE SET ID_SERVIDOR = :S, SITUACAO_SYNC = ''SINCRONIZADO'', ' +
    'MOTIVO_RECUSA = NULL WHERE ID_LOCAL = :L', [AIdServidor, AIdLocal]);
end;

procedure TClienteRepository.MarcarRecusado(AIdLocal: Integer; const AMotivo: string);
begin
  FConexao.Connection.ExecSQL('UPDATE CLIENTE SET SITUACAO_SYNC = ''RECUSADO'', MOTIVO_RECUSA = :M ' +
    'WHERE ID_LOCAL = :L', [AMotivo, AIdLocal]);
end;

procedure TClienteRepository.MarcarLocalEnviado(AIdLocal: Integer);
begin
  FConexao.Connection.ExecSQL('UPDATE CLIENTE SET LOCAL_PENDENTE = 0 WHERE ID_LOCAL = :L', [AIdLocal]);
end;

procedure TClienteRepository.MarcarFotoEnviada(AIdLocal: Integer);
begin
  FConexao.Connection.ExecSQL('UPDATE CLIENTE SET FOTO_PENDENTE = 0, TEM_FOTO = 1 WHERE ID_LOCAL = :L', [AIdLocal]);
end;

end.
