unit Service.Sincronizacao;

{
  Envia a fila do aparelho e recebe o que mudou na API.

  Envio, nesta ordem: clientes novos → localização/foto de clientes que já
  existem na API → pedidos → visitas. Pedido ou visita de cliente que ainda não
  tem id na API espera a próxima rodada. Cada item é independente: recusa da
  API (400/404/409/422) marca RECUSADO com a mensagem e segue; sem rede para
  tudo e mantém pendente; sessão revogada para tudo e pede login.

  Recebimento por entidade com ?desde=<servidorEm da última vez>, paginado.
  A marca nova só é gravada depois de todas as páginas: se a rede cair no meio,
  a próxima rodada recomeça do mesmo ponto (a API trata repetição sem problema).

  Roda em qualquer thread (a tela usa TTask) e só uma por vez.
}

interface

uses
  System.SysUtils, System.JSON, Infra.ApiCliente, Repository.Cliente, Repository.Produto, Repository.Pedido,
  Repository.Visita, Repository.Sessao;

type
  TResultadoSync = record
    Enviados: Integer;
    Recusados: Integer;
    Recebidos: Integer;
    Erro: string;
    PrecisaLogin: Boolean;
  end;

  TSincronizacaoService = class
  private
    FApi: IApiCliente;
    FClientes: IClienteRepository;
    FProdutos: IProdutoRepository;
    FPedidos: IPedidoRepository;
    FVisitas: IVisitaRepository;
    FSessoes: ISessaoRepository;
    FEmAndamento: Integer;
    FProgresso: TProc<string>;
    FResultado: TResultadoSync;
    procedure Avisar(const ATexto: string);
    procedure EnviarClientes;
    procedure EnviarAlteracoesDeClientes;
    procedure EnviarPedidos;
    procedure EnviarVisitas;
    procedure Receber(const AEntidade, ARota: string; const AGravar: TProc<TJSONObject>);
    procedure GravarCliente(AJson: TJSONObject);
    procedure GravarProduto(AJson: TJSONObject);
    procedure GravarPedido(AJson: TJSONObject);
    procedure GravarVisita(AJson: TJSONObject);
    function IdServidorDoCliente(AClienteIdLocal: Integer): Integer;
    function IdLocalDoCliente(AIdServidor: Integer): Integer;
  public
    constructor Create(AApi: IApiCliente; AClientes: IClienteRepository; AProdutos: IProdutoRepository;
      APedidos: IPedidoRepository; AVisitas: IVisitaRepository; ASessoes: ISessaoRepository);
    function Sincronizar(const AProgresso: TProc<string>): TResultadoSync;
    function EmAndamento: Boolean;
  end;

implementation

uses
  System.SyncObjs, System.Generics.Collections, System.DateUtils, System.NetEncoding, Infra.Http, Infra.Json,
  Model.Sync, Model.Cliente, Model.Produto, Model.Pedido, Model.Visita;

const
  LIMITE = 100;

constructor TSincronizacaoService.Create(AApi: IApiCliente; AClientes: IClienteRepository;
  AProdutos: IProdutoRepository; APedidos: IPedidoRepository; AVisitas: IVisitaRepository;
  ASessoes: ISessaoRepository);
begin
  inherited Create;
  FApi := AApi;
  FClientes := AClientes;
  FProdutos := AProdutos;
  FPedidos := APedidos;
  FVisitas := AVisitas;
  FSessoes := ASessoes;
end;

function TSincronizacaoService.EmAndamento: Boolean;
begin
  Result := TInterlocked.CompareExchange(FEmAndamento, 0, 0) = 1;
end;

procedure TSincronizacaoService.Avisar(const ATexto: string);
begin
  if Assigned(FProgresso) then
    FProgresso(ATexto);
end;

function TSincronizacaoService.Sincronizar(const AProgresso: TProc<string>): TResultadoSync;
begin
  if TInterlocked.CompareExchange(FEmAndamento, 1, 0) <> 0 then
  begin
    Result := Default(TResultadoSync);
    Result.Erro := 'Sincronização já em andamento.';
    Exit;
  end;
  try
    FResultado := Default(TResultadoSync);
    FProgresso := AProgresso;
    try
      EnviarClientes;
      EnviarAlteracoesDeClientes;
      EnviarPedidos;
      EnviarVisitas;
      // clientes antes de pedidos e visitas: eles trazem o id do cliente
      Receber('clientes', '/clientes?', GravarCliente);
      Receber('produtos', '/produtos?', GravarProduto);
      Receber('pedidos', '/pedidos?vendedor=eu&', GravarPedido);
      Receber('visitas', '/visitas?vendedor=eu&', GravarVisita);
      Avisar('Sincronização concluída.');
    except
      on E: EApiNaoAutorizado do
      begin
        FResultado.PrecisaLogin := True;
        FResultado.Erro := E.Message;
      end;
      on E: EApiIndisponivel do
        FResultado.Erro := E.Message;
    end;
    Result := FResultado;
  finally
    FProgresso := nil;
    TInterlocked.Exchange(FEmAndamento, 0);
  end;
end;

{ --- envio --- }

function JsonComLocal(AJson: TJSONObject; ATemLocal: Boolean; ALat, ALon: Double): TJSONObject;
begin
  Result := AJson;
  if ATemLocal then
    AJson.AddPair('latitude', NumeroJson(ALat)).AddPair('longitude', NumeroJson(ALon));
end;

procedure TSincronizacaoService.EnviarClientes;
var
  LLista: TObjectList<TCliente>;
  C: TCliente;
  LCorpo: TJSONObject;
  LResposta: TJSONValue;
begin
  LLista := FClientes.ListarPendentes;
  try
    for C in LLista do
    begin
      Avisar('Enviando cliente ' + C.Nome);
      LCorpo := TJSONObject.Create;
      try
        LCorpo.AddPair('uuid', C.Uuid).AddPair('nome', C.Nome).AddPair('documento', C.Documento)
          .AddPair('email', C.Email).AddPair('telefone', C.Telefone);
        JsonComLocal(LCorpo, C.TemLocal, C.Latitude, C.Longitude);
        try
          LResposta := FApi.PostJson('/clientes', LCorpo);
          try
            FClientes.MarcarEnviado(C.IdLocal, LerInteiro(LResposta as TJSONObject, 'id'));
            Inc(FResultado.Enviados);
          finally
            LResposta.Free;
          end;
        except
          on E: EApiRecusa do
          begin
            FClientes.MarcarRecusado(C.IdLocal, E.Message);
            Inc(FResultado.Recusados);
          end;
        end;
      finally
        LCorpo.Free;
      end;
    end;
  finally
    LLista.Free;
  end;
end;

procedure TSincronizacaoService.EnviarAlteracoesDeClientes;
var
  LLista: TObjectList<TCliente>;
  C: TCliente;
  LCorpo: TJSONObject;
begin
  LLista := FClientes.ListarComAlteracaoPendente;
  try
    for C in LLista do
    begin
      if C.LocalPendente then
      begin
        LCorpo := TJSONObject.Create;
        try
          JsonComLocal(LCorpo, True, C.Latitude, C.Longitude);
          try
            FApi.PutJson(Format('/clientes/%d/localizacao', [C.IdServidor]), LCorpo).Free;
            Inc(FResultado.Enviados);
          except
            on EApiRecusa do
              Inc(FResultado.Recusados); // reenviar não vai mudar a resposta
          end;
          FClientes.MarcarLocalEnviado(C.IdLocal);
        finally
          LCorpo.Free;
        end;
      end;
      if C.FotoPendente and (Length(C.Foto) > 0) then
      begin
        try
          FApi.PutBytes(Format('/clientes/%d/foto', [C.IdServidor]), C.Foto, 'image/jpeg');
          Inc(FResultado.Enviados);
        except
          on EApiRecusa do
            Inc(FResultado.Recusados);
        end;
        FClientes.MarcarFotoEnviada(C.IdLocal);
      end;
    end;
  finally
    LLista.Free;
  end;
end;

function TSincronizacaoService.IdServidorDoCliente(AClienteIdLocal: Integer): Integer;
var
  C: TCliente;
begin
  C := FClientes.ObterPorIdLocal(AClienteIdLocal);
  try
    if C = nil then
      Result := 0
    else
      Result := C.IdServidor;
  finally
    C.Free;
  end;
end;

function TSincronizacaoService.IdLocalDoCliente(AIdServidor: Integer): Integer;
var
  C: TCliente;
begin
  C := FClientes.ObterPorIdServidor(AIdServidor);
  try
    if C = nil then
      Result := 0
    else
      Result := C.IdLocal;
  finally
    C.Free;
  end;
end;

procedure TSincronizacaoService.EnviarPedidos;
var
  LLista: TObjectList<TPedido>;
  P: TPedido;
  LItem: TPedidoItem;
  LClienteId: Integer;
  LCorpo, LResposta: TJSONObject;
  LItens: TJSONArray;
  LValor: TJSONValue;
begin
  LLista := FPedidos.ListarPendentes;
  try
    for P in LLista do
    begin
      LClienteId := IdServidorDoCliente(P.ClienteIdLocal);
      if LClienteId = 0 then
        Continue; // o cliente ainda não chegou à API
      Avisar('Enviando pedido de ' + P.ClienteNome);
      LCorpo := TJSONObject.Create;
      try
        LCorpo.AddPair('uuid', P.Uuid).AddPair('clienteId', TJSONNumber.Create(LClienteId))
          .AddPair('dataPedido', DateToISO8601(P.Data, False)).AddPair('observacao', P.Observacao);
        JsonComLocal(LCorpo, P.TemLocal, P.Latitude, P.Longitude);
        if P.TemLocal then
          LCorpo.AddPair('precisao', NumeroJson(P.Precisao));
        if Length(P.Assinatura) > 0 then
          LCorpo.AddPair('assinatura', TNetEncoding.Base64String.EncodeBytesToString(P.Assinatura));
        LItens := TJSONArray.Create;
        LCorpo.AddPair('itens', LItens);
        for LItem in P.Itens do
          LItens.AddElement(TJSONObject.Create.AddPair('produtoId', TJSONNumber.Create(LItem.ProdutoId))
            .AddPair('quantidade', TJSONNumber.Create(LItem.Quantidade)));
        try
          // 201 novo ou 200 com o que já existia (mesmo UUID): os dois confirmam o envio
          LValor := FApi.PostJson('/pedidos', LCorpo);
          try
            LResposta := LValor as TJSONObject;
            FPedidos.MarcarEnviado(P.IdLocal, LerInteiro(LResposta, 'id'), LerCurrency(LResposta, 'valorTotal'));
            Inc(FResultado.Enviados);
          finally
            LValor.Free;
          end;
        except
          on E: EApiRecusa do
          begin
            FPedidos.MarcarRecusado(P.IdLocal, E.Message);
            Inc(FResultado.Recusados);
          end;
        end;
      finally
        LCorpo.Free;
      end;
    end;
  finally
    LLista.Free;
  end;
end;

procedure TSincronizacaoService.EnviarVisitas;
var
  LLista: TObjectList<TVisita>;
  V: TVisita;
  LClienteId: Integer;
  LCorpo: TJSONObject;
  LValor: TJSONValue;
begin
  LLista := FVisitas.ListarPendentes;
  try
    for V in LLista do
    begin
      LClienteId := IdServidorDoCliente(V.ClienteIdLocal);
      if LClienteId = 0 then
        Continue;
      LCorpo := TJSONObject.Create;
      try
        LCorpo.AddPair('uuid', V.Uuid).AddPair('clienteId', TJSONNumber.Create(LClienteId))
          .AddPair('dataVisita', DateToISO8601(V.Data, False)).AddPair('motivo', V.Motivo.ToApi)
          .AddPair('observacao', V.Observacao);
        JsonComLocal(LCorpo, V.TemLocal, V.Latitude, V.Longitude);
        if V.TemLocal then
          LCorpo.AddPair('precisao', NumeroJson(V.Precisao));
        try
          LValor := FApi.PostJson('/visitas', LCorpo);
          try
            FVisitas.MarcarEnviado(V.IdLocal, LerInteiro(LValor as TJSONObject, 'id'));
            Inc(FResultado.Enviados);
          finally
            LValor.Free;
          end;
        except
          on E: EApiRecusa do
          begin
            FVisitas.MarcarRecusado(V.IdLocal, E.Message);
            Inc(FResultado.Recusados);
          end;
        end;
      finally
        LCorpo.Free;
      end;
    end;
  finally
    LLista.Free;
  end;
end;

{ --- recebimento --- }

procedure TSincronizacaoService.Receber(const AEntidade, ARota: string; const AGravar: TProc<TJSONObject>);
var
  LMarca, LServidorEm, LRota: string;
  LPagina, LTotal: Integer;
  LValor, LItem: TJSONValue;
  LJson: TJSONObject;
  LDados: TJSONArray;
begin
  Avisar('Recebendo ' + AEntidade);
  LMarca := FSessoes.MarcaSync(AEntidade);
  LServidorEm := '';
  LPagina := 1;
  repeat
    LRota := Format('%spagina=%d&limite=%d', [ARota, LPagina, LIMITE]);
    if LMarca <> '' then
      LRota := LRota + '&desde=' + TNetEncoding.URL.Encode(LMarca);
    LValor := FApi.GetJson(LRota);
    try
      LJson := LValor as TJSONObject;
      if LPagina = 1 then
        LServidorEm := LerTexto(LJson, 'servidorEm'); // a hora do servidor, nunca a do aparelho
      LTotal := LerInteiro(LJson, 'total');
      LDados := LerLista(LJson, 'dados');
      if LDados <> nil then
        for LItem in LDados do
        begin
          AGravar(LItem as TJSONObject);
          Inc(FResultado.Recebidos);
        end;
    finally
      LValor.Free;
    end;
    Inc(LPagina);
  until (LPagina - 1) * LIMITE >= LTotal;
  if LServidorEm <> '' then
    FSessoes.GravarMarcaSync(AEntidade, LServidorEm);
end;

procedure LerLocal(AJson: TJSONObject; out ATemLocal: Boolean; out ALat, ALon, APrecisao: Double);
var
  LLocal: TJSONObject;
begin
  LLocal := LerObjeto(AJson, 'localizacao');
  ATemLocal := LLocal <> nil;
  ALat := LerDouble(LLocal, 'latitude');
  ALon := LerDouble(LLocal, 'longitude');
  APrecisao := LerDouble(LLocal, 'precisao');
end;

procedure TSincronizacaoService.GravarCliente(AJson: TJSONObject);
var
  C: TCliente;
begin
  C := TCliente.Create;
  try
    C.IdServidor := LerInteiro(AJson, 'id');
    C.Uuid := LerTexto(AJson, 'uuid');
    C.Nome := LerTexto(AJson, 'nome');
    C.Documento := LerTexto(AJson, 'documento');
    C.Email := LerTexto(AJson, 'email');
    C.Telefone := LerTexto(AJson, 'telefone');
    C.Ativo := LerBooleano(AJson, 'ativo');
    C.TemFoto := LerBooleano(AJson, 'temFoto');
    C.AtualizadoEm := LerTexto(AJson, 'atualizadoEm');
    // no cliente a API manda latitude/longitude soltas (null quando não tem)
    C.TemLocal := AJson.GetValue('latitude') is TJSONNumber;
    C.Latitude := LerDouble(AJson, 'latitude');
    C.Longitude := LerDouble(AJson, 'longitude');
    FClientes.GravarDoServidor(C);
  finally
    C.Free;
  end;
end;

procedure TSincronizacaoService.GravarProduto(AJson: TJSONObject);
var
  P: TProduto;
begin
  P := TProduto.Create;
  try
    P.Id := LerInteiro(AJson, 'id');
    P.Descricao := LerTexto(AJson, 'descricao');
    P.Preco := LerCurrency(AJson, 'preco');
    P.Estoque := LerInteiro(AJson, 'estoque');
    P.CodigoBarras := LerTexto(AJson, 'codigoBarras');
    P.Ativo := LerBooleano(AJson, 'ativo');
    P.AtualizadoEm := LerTexto(AJson, 'atualizadoEm');
    FProdutos.GravarDoServidor(P);
  finally
    P.Free;
  end;
end;

procedure TSincronizacaoService.GravarPedido(AJson: TJSONObject);
var
  P: TPedido;
  LNota: TJSONObject;
  LData: string;
begin
  P := TPedido.Create;
  try
    P.IdServidor := LerInteiro(AJson, 'id');
    P.Uuid := LerTexto(AJson, 'uuid');
    P.ClienteIdLocal := IdLocalDoCliente(LerInteiro(LerObjeto(AJson, 'cliente'), 'id'));
    if P.ClienteIdLocal = 0 then
      Exit; // cliente inativo que não veio: o pedido entra quando ele vier
    LData := LerTexto(AJson, 'data');
    if LData <> '' then
      P.Data := ISO8601ToDate(LData, False);
    P.Status := StatusPedidoDeTexto(LerTexto(AJson, 'status'));
    P.ValorTotal := LerCurrency(AJson, 'valorTotal');
    P.Observacao := LerTexto(AJson, 'observacao');
    LerLocal(AJson, P.TemLocal, P.Latitude, P.Longitude, P.Precisao);
    LNota := LerObjeto(AJson, 'nota');
    P.NotaNumero := LerInteiro(LNota, 'numero');
    P.NotaSerie := LerInteiro(LNota, 'serie');
    P.NotaChave := LerTexto(LNota, 'chave');
    P.AtualizadoEm := LerTexto(AJson, 'atualizadoEm');
    FPedidos.GravarDoServidor(P);
  finally
    P.Free;
  end;
end;

procedure TSincronizacaoService.GravarVisita(AJson: TJSONObject);
var
  V: TVisita;
  LData: string;
begin
  V := TVisita.Create;
  try
    V.IdServidor := LerInteiro(AJson, 'id');
    V.Uuid := LerTexto(AJson, 'uuid');
    V.ClienteIdLocal := IdLocalDoCliente(LerInteiro(LerObjeto(AJson, 'cliente'), 'id'));
    if (V.ClienteIdLocal = 0) or (V.Uuid = '') then
      Exit;
    LData := LerTexto(AJson, 'data');
    if LData <> '' then
      V.Data := ISO8601ToDate(LData, False);
    V.Motivo := TMotivoVisita.DeApi(LerTexto(AJson, 'motivo'));
    V.Observacao := LerTexto(AJson, 'observacao');
    LerLocal(AJson, V.TemLocal, V.Latitude, V.Longitude, V.Precisao);
    FVisitas.GravarDoServidor(V);
  finally
    V.Free;
  end;
end;

end.
