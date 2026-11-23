unit Model.CodigoLido;

interface

type
  /// O que a câmera (ou a digitação) trouxe: código de barras do produto ou QR "produto:<id>".
  TCodigoLido = record
    Valido: Boolean;
    ProdutoId: Integer;
    CodigoBarras: string;
    class function Interpretar(const ATexto: string): TCodigoLido; static;
  end;

implementation

uses
  System.SysUtils;

class function TCodigoLido.Interpretar(const ATexto: string): TCodigoLido;
var
  LTexto: string;
  C: Char;
begin
  Result := Default(TCodigoLido);
  LTexto := ATexto.Trim;
  if LTexto = '' then
    Exit;

  if LTexto.StartsWith('produto:', True) then
  begin
    Result.ProdutoId := StrToIntDef(LTexto.Substring(8), 0);
    Result.Valido := Result.ProdutoId > 0;
    Exit;
  end;

  for C in LTexto do
    if not CharInSet(C, ['0'..'9']) then
      Exit;
  Result.CodigoBarras := LTexto;
  Result.Valido := True;
end;

end.
