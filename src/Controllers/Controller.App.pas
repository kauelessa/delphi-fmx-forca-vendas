unit Controller.App;

{
  Ponto único entre as telas e o resto: monta banco, API e serviços uma vez e
  entrega às views. As telas não conhecem SQL nem HTTP; pedem aqui.

  A sincronização roda numa thread com uma conexão SQLite própria (uma conexão
  FireDAC não pode ser usada por duas threads ao mesmo tempo). A renovação do
  token feita durante a sincronização grava o refresh novo na thread da tela.
}

interface

uses
  System.SysUtils, System.Generics.Collections, Infra.Conexao, Infra.ApiCliente, Infra.Plataforma, Infra.Tema,
  Repository.Cliente, Repository.Produto, Repository.Pedido, Repository.Visita, Repository.Sessao,
  Repository.Config, Service.Auth, Service.Pedido, Service.Cliente, Service.Visita, Service.Sincronizacao,
  Service.Relatorio, Service.Inicio;

type
  TContagemPendentes = record
    Clientes: Integer;
    Pedidos: Integer;
    Visitas: Integer;
    function Total: Integer;
  end;

  TApp = class
  private
    FConexao: IConexao;
    FConexaoSync: IConexao;
    FApi: IApiCliente;
    FClientes: IClienteRepository;
    FProdutos: IProdutoRepository;
    FPedidos: IPedidoRepository;
    FVisitas: IVisitaRepository;
    FSessoes: ISessaoRepository;
    FConfig: IConfigRepository;
    FAuth: TAuthService;
    FPedidoService: TPedidoService;
    FClienteService: TClienteService;
    FVisitaService: TVisitaService;
    FSync: TSincronizacaoService;
    FRelatorios: TRelatorioService;
    FInicio: TInicioService;
    FUltimaPosicao: TPosicao;
    procedure MontarServicosDaApi;
    procedure LiberarServicosDaApi;
  public
    constructor Create(const AArquivoBanco: string);
    destructor Destroy; override;
    function UrlApi: string;
    /// Troca o servidor: recria o cliente da API (a sessão continua no aparelho).
    procedure DefinirUrlApi(const AUrl: string);
    function Tema: TTema;
    procedure DefinirTema(ATema: TTema);
    function MotorPadrao: TMotorRelatorio;
    procedure DefinirMotorPadrao(AMotor: TMotorRelatorio);
    function UltimaSincronizacao: string;
    procedure GravarUltimaSincronizacao(const AResumo: string);
    function Pendentes: TContagemPendentes;
    /// Pedidos, clientes e visitas recusados pela API, com o motivo, para a tela Sincronizar.
    function Recusados: TArray<string>;
    /// Sincroniza numa thread; AProgresso e AFim chegam na thread da tela. Se já houver uma
    /// rodando, AFim recebe o erro "já em andamento".
    /// Pede a posição ao GPS (até 10 s) e guarda a última válida para as listas por distância.
    procedure ObterPosicao(const ACallback: TProc<TPosicao>);
    property UltimaPosicao: TPosicao read FUltimaPosicao;
    procedure SincronizarEmSegundoPlano(const AProgresso: TProc<string>; const AFim: TProc<TResultadoSync>);
    property Auth: TAuthService read FAuth;
    property Pedidos: TPedidoService read FPedidoService;
    property Clientes: TClienteService read FClienteService;
    property Visitas: TVisitaService read FVisitaService;
    property Sync: TSincronizacaoService read FSync;
    property Relatorios: TRelatorioService read FRelatorios;
    property Inicio: TInicioService read FInicio;
    property Produtos: IProdutoRepository read FProdutos;
    property PedidosRepo: IPedidoRepository read FPedidos;
    property ClientesRepo: IClienteRepository read FClientes;
    property VisitasRepo: IVisitaRepository read FVisitas;
  end;

function App: TApp;
procedure IniciarApp(const AArquivoBanco: string);
procedure EncerrarApp;

implementation

uses
  System.Classes, System.IOUtils, System.Threading, Infra.Http, Infra.Migracao, Model.Sync, Model.Cliente, Model.Pedido, Model.Visita;

const
  CFG_URL = 'UrlApi';
  CFG_TEMA = 'Tema';
  CFG_MOTOR = 'MotorRelatorio';
  CFG_ULTIMA_SYNC = 'UltimaSincronizacao';
  URL_PADRAO = 'http://localhost:9000';
  TIMEOUT_HTTP_MS = 20000;

var
  GApp: TApp;

function App: TApp;
begin
  Result := GApp;
end;

procedure IniciarApp(const AArquivoBanco: string);
begin
  GApp := TApp.Create(AArquivoBanco);
end;

procedure EncerrarApp;
begin
  FreeAndNil(GApp);
end;

function TContagemPendentes.Total: Integer;
begin
  Result := Clientes + Pedidos + Visitas;
end;

{ TApp }

constructor TApp.Create(const AArquivoBanco: string);
begin
  inherited Create;
  FConexao := TConexaoSQLite.Create(AArquivoBanco);
  TMigrador.Aplicar(FConexao, ScriptsEmbutidos);
  FConexaoSync := TConexaoSQLite.Create(AArquivoBanco);
  FClientes := TClienteRepository.Create(FConexao);
  FProdutos := TProdutoRepository.Create(FConexao);
  FPedidos := TPedidoRepository.Create(FConexao);
  FVisitas := TVisitaRepository.Create(FConexao);
  FSessoes := TSessaoRepository.Create(FConexao);
  FConfig := TConfigRepository.Create(FConexao);
  FPedidoService := TPedidoService.Create(FPedidos, Plataforma.Localizacao);
  FClienteService := TClienteService.Create(FClientes);
  FVisitaService := TVisitaService.Create(FVisitas, Plataforma.Localizacao);
  FInicio := TInicioService.Create(FPedidos, FClientes, FVisitas);
  MontarServicosDaApi;
end;

destructor TApp.Destroy;
begin
  LiberarServicosDaApi;
  FInicio.Free;
  FVisitaService.Free;
  FClienteService.Free;
  FPedidoService.Free;
  inherited;
end;

procedure TApp.MontarServicosDaApi;
var
  LGravarRefresh: TProc<TTokens>;
begin
  FApi := TApiCliente.Create(TNetHttpTransporte.Create(TIMEOUT_HTTP_MS), UrlApi);
  FAuth := TAuthService.Create(FApi, FSessoes, Plataforma.Cofre, Plataforma.Biometria, 100000);
  // a renovação pode acontecer na thread da sincronização; o refresh novo é gravado na da tela
  LGravarRefresh := FApi.AoRenovar;
  FApi.AoRenovar :=
    procedure(ATokens: TTokens)
    begin
      if TThread.CurrentThread.ThreadID = MainThreadID then
        LGravarRefresh(ATokens)
      else
        TThread.Synchronize(nil,
          procedure
          begin
            LGravarRefresh(ATokens);
          end);
    end;
  FSync := TSincronizacaoService.Create(FApi, TClienteRepository.Create(FConexaoSync),
    TProdutoRepository.Create(FConexaoSync), TPedidoRepository.Create(FConexaoSync),
    TVisitaRepository.Create(FConexaoSync), TSessaoRepository.Create(FConexaoSync));
  FRelatorios := TRelatorioService.Create(FApi, TPath.GetCachePath);
end;

procedure TApp.LiberarServicosDaApi;
begin
  FreeAndNil(FRelatorios);
  FreeAndNil(FSync);
  FreeAndNil(FAuth);
  FApi := nil;
end;

function TApp.UrlApi: string;
begin
  Result := FConfig.Ler(CFG_URL, URL_PADRAO);
end;

procedure TApp.DefinirUrlApi(const AUrl: string);
begin
  if (FAuth <> nil) and (FAuth.Usuario <> nil) then
    raise Exception.Create('Saia da conta antes de trocar o servidor.');
  FConfig.Gravar(CFG_URL, AUrl.Trim);
  LiberarServicosDaApi;
  MontarServicosDaApi;
end;

function TApp.Tema: TTema;
begin
  Result := TemaDeTexto(FConfig.Ler(CFG_TEMA, 'sistema'));
end;

procedure TApp.DefinirTema(ATema: TTema);
begin
  FConfig.Gravar(CFG_TEMA, TemaParaTexto(ATema));
end;

function TApp.MotorPadrao: TMotorRelatorio;
begin
  Result := TMotorRelatorio.DeApi(FConfig.Ler(CFG_MOTOR, 'fortes'));
end;

procedure TApp.DefinirMotorPadrao(AMotor: TMotorRelatorio);
begin
  FConfig.Gravar(CFG_MOTOR, AMotor.ToApi);
end;

function TApp.UltimaSincronizacao: string;
begin
  Result := FConfig.Ler(CFG_ULTIMA_SYNC, '');
end;

procedure TApp.GravarUltimaSincronizacao(const AResumo: string);
begin
  FConfig.Gravar(CFG_ULTIMA_SYNC, AResumo);
end;

function TApp.Pendentes: TContagemPendentes;
var
  LClientes: TObjectList<TCliente>;
  LPedidos: TObjectList<TPedido>;
  LVisitas: TObjectList<TVisita>;
begin
  LClientes := FClientes.ListarPendentes;
  LPedidos := FPedidos.ListarPendentes;
  LVisitas := FVisitas.ListarPendentes;
  try
    Result.Clientes := LClientes.Count;
    Result.Pedidos := LPedidos.Count;
    Result.Visitas := LVisitas.Count;
  finally
    LVisitas.Free;
    LPedidos.Free;
    LClientes.Free;
  end;
end;

procedure TApp.ObterPosicao(const ACallback: TProc<TPosicao>);
begin
  ObterPosicaoComLimite(Plataforma.Localizacao, 10000,
    procedure(APosicao: TPosicao)
    begin
      if APosicao.Valida then
        FUltimaPosicao := APosicao;
      if Assigned(ACallback) then
        ACallback(APosicao);
    end);
end;

procedure TApp.SincronizarEmSegundoPlano(const AProgresso: TProc<string>; const AFim: TProc<TResultadoSync>);
var
  LSync: TSincronizacaoService;
begin
  LSync := FSync;
  TTask.Run(
    procedure
    var
      LResultado: TResultadoSync;
    begin
      LResultado := LSync.Sincronizar(
        procedure(ATexto: string)
        begin
          if Assigned(AProgresso) then
            TThread.Queue(nil,
              procedure
              begin
                AProgresso(ATexto);
              end);
        end);
      TThread.Queue(nil,
        procedure
        begin
          if (LResultado.Erro = '') or (LResultado.Enviados + LResultado.Recebidos > 0) then
            GravarUltimaSincronizacao(Format('%s · %d enviados, %d recusados, %d recebidos',
              [FormatDateTime('dd/mm hh:nn', Now), LResultado.Enviados, LResultado.Recusados, LResultado.Recebidos]));
          if LResultado.PrecisaLogin then
            FAuth.Online := False;
          if Assigned(AFim) then
            AFim(LResultado);
        end);
    end);
end;

function TApp.Recusados: TArray<string>;
var
  LLista: TList<string>;
  LPedidos: TObjectList<TPedido>;
  P: TPedido;
  LVisitas: TObjectList<TVisita>;
  V: TVisita;
  LClientes: TObjectList<TCliente>;
  C: TCliente;
begin
  LLista := TList<string>.Create;
  try
    LPedidos := FPedidos.Listar;
    try
      for P in LPedidos do
        if P.Situacao = TSituacaoSync.Recusado then
          LLista.Add(Format('Pedido de %s: %s', [P.ClienteNome, P.MotivoRecusa]));
    finally
      LPedidos.Free;
    end;
    LClientes := FClientes.Listar('');
    try
      for C in LClientes do
        if C.Situacao = TSituacaoSync.Recusado then
          LLista.Add(Format('Cliente %s: %s', [C.Nome, C.MotivoRecusa]));
    finally
      LClientes.Free;
    end;
    LVisitas := FVisitas.Listar;
    try
      for V in LVisitas do
        if V.Situacao = TSituacaoSync.Recusado then
          LLista.Add(Format('Visita a %s: %s', [V.ClienteNome, V.MotivoRecusa]));
    finally
      LVisitas.Free;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
