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
  Test.Documento in 'Test.Documento.pas',
  Test.Migracao in 'Test.Migracao.pas';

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
