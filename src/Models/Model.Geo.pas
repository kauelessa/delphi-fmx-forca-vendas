unit Model.Geo;

interface

/// Distância em km entre dois pontos (haversine, raio médio da Terra 6371 km).
function DistanciaKm(ALat1, ALon1, ALat2, ALon2: Double): Double;
/// "850 m", "1,2 km", "357 km".
function DistanciaTexto(AKm: Double): string;

implementation

uses
  System.SysUtils, System.Math;

function DistanciaKm(ALat1, ALon1, ALat2, ALon2: Double): Double;
var
  LDLat, LDLon, A: Double;
begin
  LDLat := DegToRad(ALat2 - ALat1);
  LDLon := DegToRad(ALon2 - ALon1);
  A := Sqr(Sin(LDLat / 2)) + Cos(DegToRad(ALat1)) * Cos(DegToRad(ALat2)) * Sqr(Sin(LDLon / 2));
  Result := 6371 * 2 * ArcTan2(Sqrt(A), Sqrt(1 - A));
end;

function DistanciaTexto(AKm: Double): string;
begin
  if AKm < 1 then
    Result := Format('%d m', [Round(AKm * 1000)])
  else if AKm < 10 then
    Result := FormatFloat('0.0', AKm) + ' km'
  else
    Result := Format('%d km', [Round(AKm)]);
end;

end.
