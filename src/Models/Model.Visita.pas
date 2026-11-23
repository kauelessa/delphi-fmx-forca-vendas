unit Model.Visita;

interface

uses
  Model.Sync;

type
  {$SCOPEDENUMS ON}
  TMotivoVisita = (Ausente, SemNecessidade, SemEstoque, Preco, Outro);
  {$SCOPEDENUMS OFF}

  TMotivoVisitaHelper = record helper for TMotivoVisita
    /// Texto que a API usa: AUSENTE, SEM_NECESSIDADE, SEM_ESTOQUE, PRECO, OUTRO.
    function ToApi: string;
    function Descricao: string;
    class function DeApi(const ATexto: string): TMotivoVisita; static;
  end;

  TVisita = class
  public
    IdLocal: Integer;
    IdServidor: Integer;
    Uuid: string;
    ClienteIdLocal: Integer;
    ClienteNome: string;
    Data: TDateTime;
    Motivo: TMotivoVisita;
    Observacao: string;
    TemLocal: Boolean;
    Latitude: Double;
    Longitude: Double;
    Precisao: Double;
    Situacao: TSituacaoSync;
    MotivoRecusa: string;
  end;

implementation

uses
  System.SysUtils;

const
  TEXTOS_API: array[TMotivoVisita] of string = ('AUSENTE', 'SEM_NECESSIDADE', 'SEM_ESTOQUE', 'PRECO', 'OUTRO');
  DESCRICOES: array[TMotivoVisita] of string = ('Comprador ausente', 'Sem necessidade', 'Sem estoque', 'Preço', 'Outro');

function TMotivoVisitaHelper.ToApi: string;
begin
  Result := TEXTOS_API[Self];
end;

function TMotivoVisitaHelper.Descricao: string;
begin
  Result := DESCRICOES[Self];
end;

class function TMotivoVisitaHelper.DeApi(const ATexto: string): TMotivoVisita;
var
  M: TMotivoVisita;
begin
  for M := Low(TMotivoVisita) to High(TMotivoVisita) do
    if SameText(TEXTOS_API[M], ATexto) then
      Exit(M);
  Result := TMotivoVisita.Outro;
end;

end.
