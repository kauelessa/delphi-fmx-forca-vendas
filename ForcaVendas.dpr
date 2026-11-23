program ForcaVendas;

uses
  System.StartUpCopy,
  FMX.Forms,
  View.Principal in 'src\Views\View.Principal.pas' {frmPrincipal};

{$R *.res}
{$R 'database\ForcaVendasBanco.res' 'database\ForcaVendasBanco.rc'}

begin
  Application.Initialize;
  Application.CreateForm(TfrmPrincipal, frmPrincipal);
  Application.Run;
end.
