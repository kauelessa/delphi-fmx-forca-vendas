unit Model.Uuid;

interface

/// UUID v4 em minúsculas, sem chaves (o formato que a API valida).
function NovoUuid: string;

implementation

uses
  System.SysUtils;

function NovoUuid: string;
begin
  Result := TGUID.NewGuid.ToString.Substring(1, 36).ToLower;
end;

end.
