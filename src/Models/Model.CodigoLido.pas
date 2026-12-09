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

/// Dígito verificador GS1 (EAN-8, UPC-A, EAN-13, GTIN-14): pesos 3 e 1 da direita para a esquerda.
function DigitoVerificadorGs1Confere(const ACodigo: string): Boolean;
var
  I, LSoma, LPeso: Integer;
begin
  LSoma := 0;
  LPeso := 3;
  for I := Length(ACodigo) - 1 downto 1 do
  begin
    LSoma := LSoma + (Ord(ACodigo[I]) - Ord('0')) * LPeso;
    LPeso := 4 - LPeso;
  end;
  Result := (10 - LSoma mod 10) mod 10 = Ord(ACodigo[Length(ACodigo)]) - Ord('0');
end;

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
  // câmera lendo de longe ou desfocada erra dígitos: nos tamanhos de EAN/UPC/GTIN o dígito
  // verificador tem de bater, senão a leitura é descartada e o leitor continua tentando
  if (Length(LTexto) in [8, 12, 13, 14]) and not DigitoVerificadorGs1Confere(LTexto) then
    Exit;
  Result.CodigoBarras := LTexto;
  Result.Valido := True;
end;

end.
