unit Repository.Parametros;

// Parâmetros que aceitam nulo, para não repetir o mesmo if em todo repositório.

interface

uses
  System.SysUtils, FireDAC.Stan.Param;

procedure ParamTexto(AParam: TFDParam; const AValor: string);
procedure ParamInteiro(AParam: TFDParam; AValor: Integer);
procedure ParamReal(AParam: TFDParam; AValor: Double; ATemValor: Boolean);
procedure ParamBlob(AParam: TFDParam; const AValor: TBytes);

implementation

uses
  System.Classes, Data.DB;

procedure ParamTexto(AParam: TFDParam; const AValor: string);
begin
  AParam.DataType := ftWideString;
  if AValor = '' then
    AParam.Clear
  else
    AParam.AsWideString := AValor;
end;

procedure ParamInteiro(AParam: TFDParam; AValor: Integer);
begin
  AParam.DataType := ftInteger;
  if AValor = 0 then
    AParam.Clear
  else
    AParam.AsInteger := AValor;
end;

procedure ParamReal(AParam: TFDParam; AValor: Double; ATemValor: Boolean);
begin
  AParam.DataType := ftFloat;
  if ATemValor then
    AParam.AsFloat := AValor
  else
    AParam.Clear;
end;

procedure ParamBlob(AParam: TFDParam; const AValor: TBytes);
var
  LStream: TBytesStream;
begin
  AParam.DataType := ftBlob;
  if Length(AValor) = 0 then
  begin
    AParam.Clear;
    Exit;
  end;
  LStream := TBytesStream.Create(AValor);
  try
    AParam.LoadFromStream(LStream, ftBlob);
  finally
    LStream.Free;
  end;
end;

end.
