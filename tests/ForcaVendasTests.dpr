program ForcaVendasTests;

{$APPTYPE CONSOLE}

{$R '..\database\ForcaVendasBanco.res' '..\database\ForcaVendasBanco.rc'}
{$STRONGLINKTYPES ON}

uses
  System.SysUtils,
  DUnitX.Loggers.Console,
  DUnitX.Loggers.Xml.NUnit,
  DUnitX.TestFramework,
  Model.Documento in '..\src\Models\Model.Documento.pas',
  Infra.Conexao in '..\src\Infra\Infra.Conexao.pas',
  Infra.Migracao in '..\src\Infra\Infra.Migracao.pas',
  Model.Sync in '..\src\Models\Model.Sync.pas',
  Model.Cliente in '..\src\Models\Model.Cliente.pas',
  Model.Produto in '..\src\Models\Model.Produto.pas',
  Model.Pedido in '..\src\Models\Model.Pedido.pas',
  Model.Visita in '..\src\Models\Model.Visita.pas',
  Model.Sessao in '..\src\Models\Model.Sessao.pas',
  Repository.Parametros in '..\src\Repositories\Repository.Parametros.pas',
  Repository.Cliente in '..\src\Repositories\Repository.Cliente.pas',
  Repository.Produto in '..\src\Repositories\Repository.Produto.pas',
  Repository.Pedido in '..\src\Repositories\Repository.Pedido.pas',
  Repository.Visita in '..\src\Repositories\Repository.Visita.pas',
  Repository.Sessao in '..\src\Repositories\Repository.Sessao.pas',
  Repository.Config in '..\src\Repositories\Repository.Config.pas',
  Model.Excecoes in '..\src\Models\Model.Excecoes.pas',
  Infra.Plataforma in '..\src\Infra\Infra.Plataforma.pas',
  Infra.Senha in '..\src\Infra\Infra.Senha.pas',
  Infra.Http in '..\src\Infra\Infra.Http.pas',
  Infra.Json in '..\src\Infra\Infra.Json.pas',
  Infra.ApiCliente in '..\src\Infra\Infra.ApiCliente.pas',
  Service.Auth in '..\src\Services\Service.Auth.pas',
  Model.Uuid in '..\src\Models\Model.Uuid.pas',
  Model.Geo in '..\src\Models\Model.Geo.pas',
  Model.CodigoLido in '..\src\Models\Model.CodigoLido.pas',
  Service.Pedido in '..\src\Services\Service.Pedido.pas',
  Service.Cliente in '..\src\Services\Service.Cliente.pas',
  Service.Visita in '..\src\Services\Service.Visita.pas',
  Service.Sincronizacao in '..\src\Services\Service.Sincronizacao.pas',
  Service.Relatorio in '..\src\Services\Service.Relatorio.pas',
  Service.Inicio in '..\src\Services\Service.Inicio.pas',
  Infra.Mapa in '..\src\Infra\Infra.Mapa.pas',
  Infra.Plataforma.Windows in '..\src\Infra\Infra.Plataforma.Windows.pas',
  Infra.Localizacao in '..\src\Infra\Infra.Localizacao.pas',
  Infra.Tema in '..\src\Infra\Infra.Tema.pas',
  Test.Fakes in 'Test.Fakes.pas',
  Test.Documento in 'Test.Documento.pas',
  Test.Migracao in 'Test.Migracao.pas',
  Test.Repositorios in 'Test.Repositorios.pas',
  Test.ApiCliente in 'Test.ApiCliente.pas',
  Test.Senha in 'Test.Senha.pas',
  Test.Auth in 'Test.Auth.pas',
  Test.Pedido in 'Test.Pedido.pas',
  Test.Sincronizacao in 'Test.Sincronizacao.pas',
  Test.Relatorio in 'Test.Relatorio.pas',
  Test.PlataformaWindows in 'Test.PlataformaWindows.pas',
  Test.Tema in 'Test.Tema.pas',
  Comp.Assinatura in '..\src\Views\Componentes\Comp.Assinatura.pas',
  Test.Assinatura in 'Test.Assinatura.pas';

var
  LRunner: ITestRunner;
  LResultados: IRunResults;
begin
  ReportMemoryLeaksOnShutdown := True;
  try
    TDUnitX.CheckCommandLine;
    LRunner := TDUnitX.CreateRunner;
    LRunner.UseRTTI := True;
    LRunner.FailsOnNoAsserts := False;
    LRunner.AddLogger(TDUnitXConsoleLogger.Create(True));
    LRunner.AddLogger(TDUnitXXMLNUnitFileLogger.Create(TDUnitX.Options.XMLOutputFile));

    LResultados := LRunner.Execute;
    if not LResultados.AllPassed then
      System.ExitCode := EXIT_ERRORS;

    if TDUnitX.Options.ExitBehavior = TDUnitXExitBehavior.Pause then
    begin
      System.Write('Pressione <Enter> para sair.');
      System.Readln;
    end;
  except
    on E: Exception do
    begin
      System.Writeln(E.ClassName, ': ', E.Message);
      System.ExitCode := EXIT_ERRORS;
    end;
  end;
end.
