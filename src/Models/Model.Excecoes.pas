unit Model.Excecoes;

interface

uses
  System.SysUtils;

type
  /// Regra do app recusou o que o vendedor fez; a mensagem vai direto para a tela.
  EValidacao = class(Exception);

implementation

end.
