unit Infra.Tema;

interface

type
  {$SCOPEDENUMS ON}
  TTema = (Sistema, Claro, Escuro);
  {$SCOPEDENUMS OFF}

/// Tema que vale na tela: a escolha do usuário, ou o do sistema quando ele escolheu "Sistema".
function TemaEfetivo(ATema: TTema; ASistemaEscuro: Boolean): TTema;
function TemaParaTexto(ATema: TTema): string;
function TemaDeTexto(const ATexto: string): TTema;

implementation

uses
  System.SysUtils;

const
  TEXTOS: array[TTema] of string = ('sistema', 'claro', 'escuro');

function TemaEfetivo(ATema: TTema; ASistemaEscuro: Boolean): TTema;
begin
  if ATema <> TTema.Sistema then
    Exit(ATema);
  if ASistemaEscuro then
    Result := TTema.Escuro
  else
    Result := TTema.Claro;
end;

function TemaParaTexto(ATema: TTema): string;
begin
  Result := TEXTOS[ATema];
end;

function TemaDeTexto(const ATexto: string): TTema;
var
  T: TTema;
begin
  for T := Low(TTema) to High(TTema) do
    if SameText(TEXTOS[T], ATexto) then
      Exit(T);
  Result := TTema.Sistema;
end;

end.
