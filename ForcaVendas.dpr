program ForcaVendas;

uses
  System.StartUpCopy,
  FMX.Forms,
  View.Principal in 'src\Views\View.Principal.pas' {frmPrincipal};

{$R *.res}

begin
  Application.Initialize;
  Application.CreateForm(TfrmPrincipal, frmPrincipal);
  Application.Run;
end.
