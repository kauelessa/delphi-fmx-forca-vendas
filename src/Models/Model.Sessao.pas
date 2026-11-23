unit Model.Sessao;

interface

uses
  System.SysUtils;

type
  /// Quem está logado neste aparelho. A senha nunca fica aqui: só o hash PBKDF2.
  TSessaoLocal = class
  public
    UsuarioId: Integer;
    Login: string;
    Nome: string;
    HashSenha: TBytes;
    Sal: TBytes;
    Iteracoes: Integer;
    RefreshCifrado: TBytes;   // cifrado pelo cofre da plataforma (Keystore / DPAPI)
    Biometria: Boolean;
  end;

implementation

end.
