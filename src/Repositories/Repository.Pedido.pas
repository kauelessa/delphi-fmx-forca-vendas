unit Repository.Pedido;

interface

uses
  System.Generics.Collections, Infra.Conexao, Model.Pedido;

type
  IPedidoRepository = interface
    ['{5C7E9A1B-3D5F-4B6A-8C0E-4F6A8C0E2B57}']
    /// Cabeçalho + itens, numa transação. IdLocal = 0 insere.
    procedure Gravar(APedido: TPedido);
    function Obter(AIdLocal: Integer): TPedido;
    /// Mais recentes primeiro, sem itens nem assinatura.
    function Listar: TObjectList<TPedido>;
    /// PENDENTE, na ordem em que foram gravados, com itens e assinatura (para enviar).
    function ListarPendentes: TObjectList<TPedido>;
    procedure MarcarEnviado(AIdLocal, AIdServidor: Integer; AValorConfirmado: Currency);
    procedure MarcarRecusado(AIdLocal: Integer; const AMotivo: string);
    /// Recebido da API (por UUID, ou ID_SERVIDOR nos pedidos sem UUID). Nunca mexe num pedido
    /// do aparelho ainda PENDENTE ou RECUSADO. Desconhecido entra só com o cabeçalho.
    procedure GravarDoServidor(APedido: TPedido);
    /// Pedidos não cancelados por dia (data do aparelho), a partir de ADesde.
    function VendasPorDia(ADesde: TDate): TArray<TVendaDia>;
  end;

  TPedidoRepository = class(TInterfacedObject, IPedidoRepository)
  private
    FConexao: IConexao;
    function Consultar(const AWhere: string; const AParams: array of Variant; ACompleto: Boolean): TObjectList<TPedido>;
    procedure CarregarItens(APedido: TPedido);
    procedure GravarItens(APedido: TPedido);
  public
    constructor Create(AConexao: IConexao);
    procedure Gravar(APedido: TPedido);
    function Obter(AIdLocal: Integer): TPedido;
    function Listar: TObjectList<TPedido>;
    function ListarPendentes: TObjectList<TPedido>;
    procedure MarcarEnviado(AIdLocal, AIdServidor: Integer; AValorConfirmado: Currency);
    procedure MarcarRecusado(AIdLocal: Integer; const AMotivo: string);
    procedure GravarDoServidor(APedido: TPedido);
    function VendasPorDia(ADesde: TDate): TArray<TVendaDia>;
  end;

implementation

uses
  System.SysUtils, System.DateUtils, System.Variants, FireDAC.Comp.Client, Model.Sync, Repository.Parametros;

const
  SQL_SELECT = 'SELECT P.*, C.NOME AS CLIENTE_NOME FROM PEDIDO P LEFT JOIN CLIENTE C ON C.ID_LOCAL = P.CLIENTE_ID_LOCAL ';

constructor TPedidoRepository.Create(AConexao: IConexao);
begin
  inherited Create;
  FConexao := AConexao;
end;

function TPedidoRepository.Consultar(const AWhere: string; const AParams: array of Variant;
  ACompleto: Boolean): TObjectList<TPedido>;
var
  LQry: TFDQuery;
  P: TPedido;
begin
  Result := TObjectList<TPedido>.Create;
  try
    LQry := FConexao.NovaQuery;
    try
      LQry.Open(SQL_SELECT + AWhere, AParams);
      while not LQry.Eof do
      begin
        P := TPedido.Create;
        Result.Add(P);
        P.IdLocal := LQry.FieldByName('ID_LOCAL').AsInteger;
        P.IdServidor := LQry.FieldByName('ID_SERVIDOR').AsInteger;
        P.Uuid := LQry.FieldByName('UUID').AsString;
        P.ClienteIdLocal := LQry.FieldByName('CLIENTE_ID_LOCAL').AsInteger;
        P.ClienteNome := LQry.FieldByName('CLIENTE_NOME').AsString;
        P.Data := DeDataIso(LQry.FieldByName('DATA_PEDIDO').AsString);
        P.Status := StatusPedidoDeTexto(LQry.FieldByName('STATUS').AsString);
        P.ValorTotal := LQry.FieldByName('VALOR_TOTAL').AsFloat;
        P.ValorConfirmado := LQry.FieldByName('VALOR_CONFIRMADO').AsFloat;
        P.TemLocal := not LQry.FieldByName('LATITUDE').IsNull;
        P.Latitude := LQry.FieldByName('LATITUDE').AsFloat;
        P.Longitude := LQry.FieldByName('LONGITUDE').AsFloat;
        P.Precisao := LQry.FieldByName('PRECISAO_M').AsFloat;
        P.Observacao := LQry.FieldByName('OBSERVACAO').AsString;
        P.NotaNumero := LQry.FieldByName('NOTA_NUMERO').AsInteger;
        P.NotaSerie := LQry.FieldByName('NOTA_SERIE').AsInteger;
        P.NotaChave := LQry.FieldByName('NOTA_CHAVE').AsString;
        P.Situacao := TSituacaoSync.DeTexto(LQry.FieldByName('SITUACAO_SYNC').AsString);
        P.MotivoRecusa := LQry.FieldByName('MOTIVO_RECUSA').AsString;
        P.AtualizadoEm := LQry.FieldByName('ATUALIZADO_EM').AsString;
        if ACompleto then
          P.Assinatura := LQry.FieldByName('ASSINATURA').AsBytes;
        LQry.Next;
      end;
    finally
      LQry.Free;
    end;
    if ACompleto then
      for P in Result do
        CarregarItens(P);
  except
    Result.Free;
    raise;
  end;
end;

procedure TPedidoRepository.CarregarItens(APedido: TPedido);
var
  LQry: TFDQuery;
  LItem: TPedidoItem;
begin
  LQry := FConexao.NovaQuery;
  try
    LQry.Open('SELECT * FROM PEDIDO_ITEM WHERE PEDIDO_ID_LOCAL = :P ORDER BY ID_LOCAL', [APedido.IdLocal]);
    while not LQry.Eof do
    begin
      LItem := TPedidoItem.Create;
      APedido.Itens.Add(LItem);
      LItem.IdLocal := LQry.FieldByName('ID_LOCAL').AsInteger;
      LItem.ProdutoId := LQry.FieldByName('PRODUTO_ID').AsInteger;
      LItem.Descricao := LQry.FieldByName('DESCRICAO').AsString;
      LItem.Quantidade := LQry.FieldByName('QUANTIDADE').AsInteger;
      LItem.PrecoUnitario := LQry.FieldByName('PRECO_UNITARIO').AsFloat;
      LQry.Next;
    end;
  finally
    LQry.Free;
  end;
end;

procedure TPedidoRepository.GravarItens(APedido: TPedido);
var
  LItem: TPedidoItem;
begin
  FConexao.Connection.ExecSQL('DELETE FROM PEDIDO_ITEM WHERE PEDIDO_ID_LOCAL = :P', [APedido.IdLocal]);
  for LItem in APedido.Itens do
  begin
    FConexao.Connection.ExecSQL('INSERT INTO PEDIDO_ITEM (PEDIDO_ID_LOCAL, PRODUTO_ID, DESCRICAO, QUANTIDADE, ' +
      'PRECO_UNITARIO) VALUES (:P, :PR, :D, :Q, :V)',
      [APedido.IdLocal, LItem.ProdutoId, LItem.Descricao, LItem.Quantidade, Double(LItem.PrecoUnitario)]);
    LItem.IdLocal := FConexao.Connection.ExecSQLScalar('SELECT LAST_INSERT_ROWID()');
  end;
end;

procedure TPedidoRepository.Gravar(APedido: TPedido);
var
  LQry: TFDQuery;
begin
  FConexao.Connection.StartTransaction;
  try
    LQry := FConexao.NovaQuery;
    try
      if APedido.IdLocal = 0 then
        LQry.SQL.Text :=
          'INSERT INTO PEDIDO (ID_SERVIDOR, UUID, CLIENTE_ID_LOCAL, DATA_PEDIDO, STATUS, VALOR_TOTAL, VALOR_CONFIRMADO, ' +
          '  LATITUDE, LONGITUDE, PRECISAO_M, OBSERVACAO, ASSINATURA, NOTA_NUMERO, NOTA_SERIE, NOTA_CHAVE, ' +
          '  SITUACAO_SYNC, MOTIVO_RECUSA, ATUALIZADO_EM) ' +
          'VALUES (:ID_SERVIDOR, :UUID, :CLIENTE, :DATA, :STATUS, :VALOR, :CONFIRMADO, :LAT, :LON, :PRECISAO, ' +
          '  :OBS, :ASSINATURA, :NOTA_NUMERO, :NOTA_SERIE, :NOTA_CHAVE, :SITUACAO, :MOTIVO, :ATUALIZADO_EM)'
      else
        LQry.SQL.Text :=
          'UPDATE PEDIDO SET ID_SERVIDOR = :ID_SERVIDOR, UUID = :UUID, CLIENTE_ID_LOCAL = :CLIENTE, DATA_PEDIDO = :DATA, ' +
          '  STATUS = :STATUS, VALOR_TOTAL = :VALOR, VALOR_CONFIRMADO = :CONFIRMADO, LATITUDE = :LAT, ' +
          '  LONGITUDE = :LON, PRECISAO_M = :PRECISAO, OBSERVACAO = :OBS, ASSINATURA = :ASSINATURA, ' +
          '  NOTA_NUMERO = :NOTA_NUMERO, NOTA_SERIE = :NOTA_SERIE, NOTA_CHAVE = :NOTA_CHAVE, ' +
          '  SITUACAO_SYNC = :SITUACAO, MOTIVO_RECUSA = :MOTIVO, ATUALIZADO_EM = :ATUALIZADO_EM ' +
          'WHERE ID_LOCAL = :ID_LOCAL';
      ParamInteiro(LQry.ParamByName('ID_SERVIDOR'), APedido.IdServidor);
      LQry.ParamByName('UUID').AsString := APedido.Uuid;
      LQry.ParamByName('CLIENTE').AsInteger := APedido.ClienteIdLocal;
      LQry.ParamByName('DATA').AsString := DataIso(APedido.Data);
      LQry.ParamByName('STATUS').AsString := STATUS_PEDIDO[APedido.Status];
      LQry.ParamByName('VALOR').AsFloat := APedido.ValorTotal;
      ParamReal(LQry.ParamByName('CONFIRMADO'), APedido.ValorConfirmado, APedido.ValorConfirmado <> 0);
      ParamReal(LQry.ParamByName('LAT'), APedido.Latitude, APedido.TemLocal);
      ParamReal(LQry.ParamByName('LON'), APedido.Longitude, APedido.TemLocal);
      ParamReal(LQry.ParamByName('PRECISAO'), APedido.Precisao, APedido.TemLocal);
      ParamTexto(LQry.ParamByName('OBS'), APedido.Observacao);
      ParamBlob(LQry.ParamByName('ASSINATURA'), APedido.Assinatura);
      ParamInteiro(LQry.ParamByName('NOTA_NUMERO'), APedido.NotaNumero);
      ParamInteiro(LQry.ParamByName('NOTA_SERIE'), APedido.NotaSerie);
      ParamTexto(LQry.ParamByName('NOTA_CHAVE'), APedido.NotaChave);
      LQry.ParamByName('SITUACAO').AsString := APedido.Situacao.ToString;
      ParamTexto(LQry.ParamByName('MOTIVO'), APedido.MotivoRecusa);
      ParamTexto(LQry.ParamByName('ATUALIZADO_EM'), APedido.AtualizadoEm);
      if APedido.IdLocal <> 0 then
        LQry.ParamByName('ID_LOCAL').AsInteger := APedido.IdLocal;
      LQry.ExecSQL;
      if APedido.IdLocal = 0 then
        APedido.IdLocal := FConexao.Connection.ExecSQLScalar('SELECT LAST_INSERT_ROWID()');
    finally
      LQry.Free;
    end;
    GravarItens(APedido);
    FConexao.Connection.Commit;
  except
    FConexao.Connection.Rollback;
    raise;
  end;
end;

function TPedidoRepository.Obter(AIdLocal: Integer): TPedido;
var
  LLista: TObjectList<TPedido>;
begin
  LLista := Consultar('WHERE P.ID_LOCAL = :ID', [AIdLocal], True);
  try
    if LLista.Count = 0 then
      Exit(nil);
    Result := LLista.Extract(LLista[0]);
  finally
    LLista.Free;
  end;
end;

function TPedidoRepository.Listar: TObjectList<TPedido>;
begin
  Result := Consultar('ORDER BY P.DATA_PEDIDO DESC, P.ID_LOCAL DESC', [], False);
end;

function TPedidoRepository.ListarPendentes: TObjectList<TPedido>;
begin
  Result := Consultar('WHERE P.SITUACAO_SYNC = ''PENDENTE'' ORDER BY P.ID_LOCAL', [], True);
end;

procedure TPedidoRepository.MarcarEnviado(AIdLocal, AIdServidor: Integer; AValorConfirmado: Currency);
begin
  FConexao.Connection.ExecSQL('UPDATE PEDIDO SET ID_SERVIDOR = :S, VALOR_CONFIRMADO = :V, SITUACAO_SYNC = ''ENVIADO'', ' +
    'MOTIVO_RECUSA = NULL WHERE ID_LOCAL = :L', [AIdServidor, Double(AValorConfirmado), AIdLocal]);
end;

procedure TPedidoRepository.MarcarRecusado(AIdLocal: Integer; const AMotivo: string);
begin
  FConexao.Connection.ExecSQL('UPDATE PEDIDO SET SITUACAO_SYNC = ''RECUSADO'', MOTIVO_RECUSA = :M WHERE ID_LOCAL = :L',
    [AMotivo, AIdLocal]);
end;

procedure TPedidoRepository.GravarDoServidor(APedido: TPedido);
var
  LIdLocal: Variant;
  LSituacao: string;
  LLocal: TPedido;
begin
  // pedido feito fora do app (cliente VCL) não tem UUID: a chave passa a ser o id do servidor
  if APedido.Uuid = '' then
    APedido.Uuid := 'servidor-' + APedido.IdServidor.ToString;

  LIdLocal := FConexao.Connection.ExecSQLScalar(
    'SELECT ID_LOCAL FROM PEDIDO WHERE UUID = :U OR ID_SERVIDOR = :S', [APedido.Uuid, APedido.IdServidor]);
  if VarIsNull(LIdLocal) or VarIsEmpty(LIdLocal) then
  begin
    APedido.IdLocal := 0;
    APedido.Situacao := TSituacaoSync.Enviado;
    APedido.ValorConfirmado := APedido.ValorTotal;
    Gravar(APedido);
    Exit;
  end;

  LSituacao := FConexao.Connection.ExecSQLScalar('SELECT SITUACAO_SYNC FROM PEDIDO WHERE ID_LOCAL = :L', [LIdLocal]);
  if TSituacaoSync.DeTexto(LSituacao) in [TSituacaoSync.Pendente, TSituacaoSync.Recusado] then
    Exit; // o que o vendedor ainda não mandou vale mais do que a cópia do servidor

  LLocal := Obter(LIdLocal);
  try
    LLocal.IdServidor := APedido.IdServidor;
    LLocal.Status := APedido.Status;
    LLocal.ValorConfirmado := APedido.ValorTotal;
    LLocal.NotaNumero := APedido.NotaNumero;
    LLocal.NotaSerie := APedido.NotaSerie;
    LLocal.NotaChave := APedido.NotaChave;
    LLocal.AtualizadoEm := APedido.AtualizadoEm;
    Gravar(LLocal);
    APedido.IdLocal := LLocal.IdLocal;
  finally
    LLocal.Free;
  end;
end;

function TPedidoRepository.VendasPorDia(ADesde: TDate): TArray<TVendaDia>;
var
  LQry: TFDQuery;
  LDias: TList<TVendaDia>;
  LDia: TVendaDia;
begin
  LDias := TList<TVendaDia>.Create;
  LQry := FConexao.NovaQuery;
  try
    // DATA_PEDIDO é ISO com a hora local do aparelho: os 10 primeiros caracteres são o dia
    LQry.Open('SELECT SUBSTR(DATA_PEDIDO, 1, 10) AS DIA, COUNT(*) AS QTD, ' +
      'SUM(COALESCE(VALOR_CONFIRMADO, VALOR_TOTAL)) AS VALOR FROM PEDIDO ' +
      'WHERE STATUS <> ''CANCELADO'' AND SUBSTR(DATA_PEDIDO, 1, 10) >= :D ' +
      'GROUP BY SUBSTR(DATA_PEDIDO, 1, 10) ORDER BY 1', [FormatDateTime('yyyy-mm-dd', ADesde)]);
    while not LQry.Eof do
    begin
      LDia.Dia := ISO8601ToDate(LQry.FieldByName('DIA').AsString);
      LDia.Quantidade := LQry.FieldByName('QTD').AsInteger;
      LDia.Valor := LQry.FieldByName('VALOR').AsFloat;
      LDias.Add(LDia);
      LQry.Next;
    end;
    Result := LDias.ToArray;
  finally
    LQry.Free;
    LDias.Free;
  end;
end;

end.
