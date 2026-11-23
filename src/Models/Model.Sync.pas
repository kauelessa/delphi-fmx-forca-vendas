unit Model.Sync;

interface

type
  {$SCOPEDENUMS ON}
  /// Situação de um registro do aparelho em relação à API.
  TSituacaoSync = (Pendente, Enviado, Recusado, Sincronizado);
  {$SCOPEDENUMS OFF}

  TSituacaoSyncHelper = record helper for TSituacaoSync
    function ToString: string;
    class function DeTexto(const ATexto: string): TSituacaoSync; static;
  end;

/// Datas ficam no SQLite como texto ISO 8601 com o fuso (hora local do aparelho).
function DataIso(ADataHora: TDateTime): string;
/// Texto vazio devolve 0.
function DeDataIso(const ATexto: string): TDateTime;

implementation

uses
  System.SysUtils, System.DateUtils;

const
  TEXTOS: array[TSituacaoSync] of string = ('PENDENTE', 'ENVIADO', 'RECUSADO', 'SINCRONIZADO');

function TSituacaoSyncHelper.ToString: string;
begin
  Result := TEXTOS[Self];
end;

class function TSituacaoSyncHelper.DeTexto(const ATexto: string): TSituacaoSync;
var
  S: TSituacaoSync;
begin
  for S := Low(TSituacaoSync) to High(TSituacaoSync) do
    if SameText(TEXTOS[S], ATexto) then
      Exit(S);
  Result := TSituacaoSync.Sincronizado;
end;

function DataIso(ADataHora: TDateTime): string;
begin
  Result := DateToISO8601(ADataHora, False);
end;

function DeDataIso(const ATexto: string): TDateTime;
begin
  if ATexto = '' then
    Exit(0);
  Result := ISO8601ToDate(ATexto, False);
end;

end.
