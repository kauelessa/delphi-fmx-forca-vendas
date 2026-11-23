unit Model.Documento;

// CPF/CNPJ do cliente novo criado no app: a API também valida, mas offline o
// vendedor precisa saber na hora que digitou errado.

interface

type
  TDocumento = class
  public
    class function SoNumeros(const ATexto: string): string; static;
    /// CPF (11) ou CNPJ (14) com dígitos verificadores certos; aceita máscara.
    class function Valido(const ADocumento: string): Boolean; static;
  end;

implementation

uses
  System.SysUtils;

function Digito(const ANumeros: string; const APesos: array of Integer): Integer;
var
  I, LSoma: Integer;
begin
  LSoma := 0;
  for I := 0 to High(APesos) do
    Inc(LSoma, (Ord(ANumeros[I + 1]) - Ord('0')) * APesos[I]);
  Result := LSoma mod 11;
  if Result < 2 then
    Result := 0
  else
    Result := 11 - Result;
end;

function TodosIguais(const ANumeros: string): Boolean;
begin
  Result := ANumeros = StringOfChar(ANumeros[1], Length(ANumeros));
end;

class function TDocumento.SoNumeros(const ATexto: string): string;
var
  C: Char;
begin
  Result := '';
  for C in ATexto do
    if CharInSet(C, ['0'..'9']) then
      Result := Result + C;
end;

class function TDocumento.Valido(const ADocumento: string): Boolean;
var
  N: string;
begin
  N := SoNumeros(ADocumento);
  case Length(N) of
    11:
      Result := not TodosIguais(N)
        and (Digito(N, [10, 9, 8, 7, 6, 5, 4, 3, 2]) = Ord(N[10]) - Ord('0'))
        and (Digito(N, [11, 10, 9, 8, 7, 6, 5, 4, 3, 2]) = Ord(N[11]) - Ord('0'));
    14:
      Result := not TodosIguais(N)
        and (Digito(N, [5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2]) = Ord(N[13]) - Ord('0'))
        and (Digito(N, [6, 5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2]) = Ord(N[14]) - Ord('0'));
  else
    Result := False;
  end;
end;

end.
