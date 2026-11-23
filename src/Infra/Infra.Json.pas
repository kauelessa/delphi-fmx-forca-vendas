unit Infra.Json;

// Leitura de JSON que aceita campo ausente ou null e não depende da configuração regional.

interface

uses
  System.JSON;

function LerTexto(AObj: TJSONObject; const ANome: string): string;
function LerInteiro(AObj: TJSONObject; const ANome: string): Integer;
function LerDouble(AObj: TJSONObject; const ANome: string): Double;
function LerCurrency(AObj: TJSONObject; const ANome: string): Currency;
function LerBooleano(AObj: TJSONObject; const ANome: string): Boolean;
/// nil quando ausente ou null.
function LerObjeto(AObj: TJSONObject; const ANome: string): TJSONObject;
function LerLista(AObj: TJSONObject; const ANome: string): TJSONArray;
function NumeroJson(AValor: Double): TJSONNumber;

implementation

function Valor(AObj: TJSONObject; const ANome: string): TJSONValue;
begin
  if AObj = nil then
    Exit(nil);
  Result := AObj.GetValue(ANome);
  if (Result <> nil) and Result.Null then
    Result := nil;
end;

function LerTexto(AObj: TJSONObject; const ANome: string): string;
var
  V: TJSONValue;
begin
  V := Valor(AObj, ANome);
  if V = nil then
    Result := ''
  else
    Result := V.Value;
end;

function LerInteiro(AObj: TJSONObject; const ANome: string): Integer;
var
  V: TJSONValue;
begin
  V := Valor(AObj, ANome);
  if V is TJSONNumber then
    Result := TJSONNumber(V).AsInt
  else
    Result := 0;
end;

function LerDouble(AObj: TJSONObject; const ANome: string): Double;
var
  V: TJSONValue;
begin
  V := Valor(AObj, ANome);
  if V is TJSONNumber then
    Result := TJSONNumber(V).AsDouble
  else
    Result := 0;
end;

function LerCurrency(AObj: TJSONObject; const ANome: string): Currency;
begin
  Result := LerDouble(AObj, ANome);
end;

function LerBooleano(AObj: TJSONObject; const ANome: string): Boolean;
begin
  Result := Valor(AObj, ANome) is TJSONTrue;
end;

function LerObjeto(AObj: TJSONObject; const ANome: string): TJSONObject;
var
  V: TJSONValue;
begin
  V := Valor(AObj, ANome);
  if V is TJSONObject then
    Result := TJSONObject(V)
  else
    Result := nil;
end;

function LerLista(AObj: TJSONObject; const ANome: string): TJSONArray;
var
  V: TJSONValue;
begin
  V := Valor(AObj, ANome);
  if V is TJSONArray then
    Result := TJSONArray(V)
  else
    Result := nil;
end;

function NumeroJson(AValor: Double): TJSONNumber;
begin
  // TJSONNumber escreve com ponto decimal, seja qual for o FormatSettings
  Result := TJSONNumber.Create(AValor);
end;

end.
