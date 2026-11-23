unit View.EmBreve;

// Lugar de uma tela ainda não montada (as próximas tarefas substituem).

interface

uses
  System.Classes, View.Tela;

type
  TTelaEmBreve = class(TTela)
  private
    FTitulo: string;
  protected
    procedure Montar; override;
  public
    class function CriarPara(AOwner: TComponent; const ATitulo: string): TTelaEmBreve;
    function Titulo: string; override;
  end;

implementation

uses
  View.Estilo;

class function TTelaEmBreve.CriarPara(AOwner: TComponent; const ATitulo: string): TTelaEmBreve;
begin
  Result := TTelaEmBreve.Create(AOwner);
  Result.FTitulo := ATitulo;
end;

procedure TTelaEmBreve.Montar;
begin
  NovoLabel(FCorpo, 'Em construção.', 16, Paleta.TextoSecundario);
end;

function TTelaEmBreve.Titulo: string;
begin
  Result := FTitulo;
end;

end.
