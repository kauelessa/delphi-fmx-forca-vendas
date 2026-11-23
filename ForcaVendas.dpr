program ForcaVendas;

uses
  System.StartUpCopy,
  FMX.Forms,
  FireDAC.FMXUI.Wait, // o FireDAC exige o cursor de espera registrado num app com janela
  Infra.Plataforma in 'src\Infra\Infra.Plataforma.pas',
  Infra.Localizacao in 'src\Infra\Infra.Localizacao.pas',
  Infra.Plataforma.Windows in 'src\Infra\Infra.Plataforma.Windows.pas',
  Infra.Android.Keystore in 'src\Infra\Infra.Android.Keystore.pas',
  Infra.Plataforma.Android in 'src\Infra\Infra.Plataforma.Android.pas',
  Infra.Conexao in 'src\Infra\Infra.Conexao.pas',
  Infra.Migracao in 'src\Infra\Infra.Migracao.pas',
  Infra.Http in 'src\Infra\Infra.Http.pas',
  Infra.Json in 'src\Infra\Infra.Json.pas',
  Infra.ApiCliente in 'src\Infra\Infra.ApiCliente.pas',
  Infra.Senha in 'src\Infra\Infra.Senha.pas',
  Infra.Tema in 'src\Infra\Infra.Tema.pas',
  Infra.Async in 'src\Infra\Infra.Async.pas',
  Infra.Mapa in 'src\Infra\Infra.Mapa.pas',
  Model.Excecoes in 'src\Models\Model.Excecoes.pas',
  Model.Sync in 'src\Models\Model.Sync.pas',
  Model.Uuid in 'src\Models\Model.Uuid.pas',
  Model.Documento in 'src\Models\Model.Documento.pas',
  Model.Geo in 'src\Models\Model.Geo.pas',
  Model.CodigoLido in 'src\Models\Model.CodigoLido.pas',
  Model.Cliente in 'src\Models\Model.Cliente.pas',
  Model.Produto in 'src\Models\Model.Produto.pas',
  Model.Pedido in 'src\Models\Model.Pedido.pas',
  Model.Visita in 'src\Models\Model.Visita.pas',
  Model.Sessao in 'src\Models\Model.Sessao.pas',
  Repository.Parametros in 'src\Repositories\Repository.Parametros.pas',
  Repository.Cliente in 'src\Repositories\Repository.Cliente.pas',
  Repository.Produto in 'src\Repositories\Repository.Produto.pas',
  Repository.Pedido in 'src\Repositories\Repository.Pedido.pas',
  Repository.Visita in 'src\Repositories\Repository.Visita.pas',
  Repository.Sessao in 'src\Repositories\Repository.Sessao.pas',
  Repository.Config in 'src\Repositories\Repository.Config.pas',
  Service.Auth in 'src\Services\Service.Auth.pas',
  Service.Pedido in 'src\Services\Service.Pedido.pas',
  Service.Cliente in 'src\Services\Service.Cliente.pas',
  Service.Visita in 'src\Services\Service.Visita.pas',
  Service.Sincronizacao in 'src\Services\Service.Sincronizacao.pas',
  Service.Relatorio in 'src\Services\Service.Relatorio.pas',
  Service.Inicio in 'src\Services\Service.Inicio.pas',
  Controller.App in 'src\Controllers\Controller.App.pas',
  View.Estilo in 'src\Views\View.Estilo.pas',
  View.Tela in 'src\Views\View.Tela.pas',
  View.LeitorCodigo in 'src\Views\View.LeitorCodigo.pas',
  View.Login in 'src\Views\View.Login.pas',
  View.Sincronizar in 'src\Views\View.Sincronizar.pas',
  View.Configuracoes in 'src\Views\View.Configuracoes.pas',
  View.SeletorCliente in 'src\Views\View.SeletorCliente.pas',
  View.Clientes in 'src\Views\View.Clientes.pas',
  View.Produtos in 'src\Views\View.Produtos.pas',
  View.Visitas in 'src\Views\View.Visitas.pas',
  Comp.Assinatura in 'src\Views\Componentes\Comp.Assinatura.pas',
  Comp.MapaLocal in 'src\Views\Componentes\Comp.MapaLocal.pas',
  View.Pedidos in 'src\Views\View.Pedidos.pas',
  View.PedidoNovo in 'src\Views\View.PedidoNovo.pas',
  View.Inicio in 'src\Views\View.Inicio.pas',
  View.Mapa in 'src\Views\View.Mapa.pas',
  View.Relatorios in 'src\Views\View.Relatorios.pas',
  View.Principal in 'src\Views\View.Principal.pas' {frmPrincipal};

{$R *.res}
{$R 'database\ForcaVendasBanco.res' 'database\ForcaVendasBanco.rc'}

begin
  {$IFDEF ANDROID}
  RegistrarPlataforma(PlataformaAndroid);
  {$ELSE}
  RegistrarPlataforma(PlataformaWindows);
  {$ENDIF}
  IniciarApp(ArquivoBanco);
  Application.Initialize;
  Application.CreateForm(TfrmPrincipal, frmPrincipal);
  Application.Run;
end.
