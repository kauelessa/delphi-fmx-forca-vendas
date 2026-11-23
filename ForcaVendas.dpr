program ForcaVendas;

uses
  System.StartUpCopy,
  FMX.Forms,
  Infra.Plataforma in 'src\Infra\Infra.Plataforma.pas',
  Infra.Localizacao in 'src\Infra\Infra.Localizacao.pas',
  Infra.Plataforma.Windows in 'src\Infra\Infra.Plataforma.Windows.pas',
  Infra.Android.Keystore in 'src\Infra\Infra.Android.Keystore.pas',
  Infra.Plataforma.Android in 'src\Infra\Infra.Plataforma.Android.pas',
  View.LeitorCodigo in 'src\Views\View.LeitorCodigo.pas',
  View.Principal in 'src\Views\View.Principal.pas' {frmPrincipal};

{$R *.res}
{$R 'database\ForcaVendasBanco.res' 'database\ForcaVendasBanco.rc'}

begin
  {$IFDEF ANDROID}
  RegistrarPlataforma(PlataformaAndroid);
  {$ELSE}
  RegistrarPlataforma(PlataformaWindows);
  {$ENDIF}
  Application.Initialize;
  Application.CreateForm(TfrmPrincipal, frmPrincipal);
  Application.Run;
end.
