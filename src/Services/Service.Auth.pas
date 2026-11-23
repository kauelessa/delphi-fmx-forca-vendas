unit Service.Auth;

{
  Entrada no app:
  - online: usuário e senha na API; o aparelho guarda o hash PBKDF2 da senha
    (para entrar offline depois) e o refresh token cifrado pelo cofre;
  - offline: confere a senha com o hash; no Windows o refresh abre sem pedir nada
    e a sincronização renova a sessão quando a rede voltar;
  - biometria (Android): o cofre pede a digital para abrir o refresh; com rede
    renova, sem rede entra offline (a digital já provou quem é).
  Toda renovação regrava o refresh novo, porque a API o troca a cada uso.
}

interface

uses
  System.SysUtils, Infra.ApiCliente, Infra.Plataforma, Model.Sessao, Repository.Sessao;

type
  {$SCOPEDENUMS ON}
  TResultadoEntrada = (Online, Offline, VoltarParaSenha, Cancelado);
  {$SCOPEDENUMS OFF}

  TAuthService = class
  private
    FApi: IApiCliente;
    FSessoes: ISessaoRepository;
    FCofre: ICofreSegredos;
    FBiometria: IBiometria;
    FIteracoes: Integer;
    FUsuario: TSessaoLocal;
    FOnline: Boolean;
    procedure GuardarRefresh(const ARefresh: string);
    procedure TrocarUsuario(ASessao: TSessaoLocal);
    procedure DesligarBiometria;
  public
    constructor Create(AApi: IApiCliente; ASessoes: ISessaoRepository; ACofre: ICofreSegredos;
      ABiometria: IBiometria; AIteracoes: Integer);
    destructor Destroy; override;
    procedure EntrarOnline(const ALogin, ASenha: string; AUsarBiometria: Boolean);
    procedure EntrarOffline(const ALogin, ASenha: string);
    /// Pede a digital e responde em AResultado (na thread do cofre, que é a principal).
    procedure EntrarComBiometria(const AResultado: TProc<TResultadoEntrada>);
    /// Avisa a API (se houver rede) e apaga a sessão e os dados do vendedor no aparelho.
    procedure Sair;
    function BiometriaLigada: Boolean;
    procedure LigarBiometria(ALigar: Boolean);
    /// Quem está no aparelho (último acesso), mesmo antes de entrar; nil = nunca entrou.
    function UltimoUsuario: TSessaoLocal;
    property Usuario: TSessaoLocal read FUsuario;
    property Online: Boolean read FOnline write FOnline;
  end;

implementation

uses
  Infra.Http, Infra.Senha, Model.Excecoes;

constructor TAuthService.Create(AApi: IApiCliente; ASessoes: ISessaoRepository; ACofre: ICofreSegredos;
  ABiometria: IBiometria; AIteracoes: Integer);
begin
  inherited Create;
  FApi := AApi;
  FSessoes := ASessoes;
  FCofre := ACofre;
  FBiometria := ABiometria;
  FIteracoes := AIteracoes;
  // a API troca o refresh a cada renovação: o novo precisa ir para o cofre na hora
  FApi.AoRenovar :=
    procedure(ATokens: TTokens)
    begin
      GuardarRefresh(ATokens.Refresh);
    end;
end;

destructor TAuthService.Destroy;
begin
  if FApi <> nil then
    FApi.AoRenovar := nil;
  FUsuario.Free;
  inherited;
end;

procedure TAuthService.TrocarUsuario(ASessao: TSessaoLocal);
begin
  if ASessao = FUsuario then
    Exit;
  FUsuario.Free;
  FUsuario := ASessao;
end;

procedure TAuthService.GuardarRefresh(const ARefresh: string);
var
  LSessao: TSessaoLocal;
begin
  LSessao := FSessoes.Obter;
  if LSessao = nil then
    Exit;
  try
    LSessao.RefreshCifrado := FCofre.Guardar(ARefresh);
    FSessoes.Gravar(LSessao);
  finally
    LSessao.Free;
  end;
end;

function TAuthService.UltimoUsuario: TSessaoLocal;
begin
  Result := FSessoes.Obter;
end;

procedure TAuthService.EntrarOnline(const ALogin, ASenha: string; AUsarBiometria: Boolean);
var
  LAnterior, LSessao: TSessaoLocal;
  LTokens: TTokens;
  LOutroUsuario: Boolean;
begin
  LAnterior := FSessoes.Obter;
  try
    LOutroUsuario := (LAnterior <> nil) and not SameText(LAnterior.Login, ALogin.Trim);
    if LOutroUsuario and FSessoes.TemPendencias then
      raise EValidacao.CreateFmt('Há registros de %s ainda não enviados. Sincronize antes de trocar de usuário.',
        [LAnterior.Nome]);
  finally
    LAnterior.Free;
  end;

  LTokens := FApi.Entrar(ALogin.Trim, ASenha, 'Força de Vendas');
  if LOutroUsuario then
    FSessoes.ApagarDadosDoUsuario; // os dados do aparelho eram do outro vendedor

  LSessao := TSessaoLocal.Create;
  try
    LSessao.UsuarioId := LTokens.UsuarioId;
    LSessao.Login := ALogin.Trim;
    LSessao.Nome := LTokens.Nome;
    if LSessao.Nome = '' then
      LSessao.Nome := LSessao.Login;
    LSessao.Sal := GerarSal;
    LSessao.Iteracoes := FIteracoes;
    LSessao.HashSenha := HashSenha(ASenha, LSessao.Sal, FIteracoes);
    LSessao.RefreshCifrado := FCofre.Guardar(LTokens.Refresh);
    LSessao.Biometria := AUsarBiometria and FBiometria.Disponivel;
    FSessoes.Gravar(LSessao);
  except
    LSessao.Free;
    raise;
  end;
  TrocarUsuario(LSessao);
  FOnline := True;
end;

procedure TAuthService.EntrarOffline(const ALogin, ASenha: string);
var
  LSessao: TSessaoLocal;
begin
  LSessao := FSessoes.Obter;
  if LSessao = nil then
    raise EValidacao.Create('O primeiro acesso precisa de internet.');
  try
    if not SameText(LSessao.Login, ALogin.Trim) or not ConfereSenha(ASenha, LSessao) then
      raise EValidacao.Create('Usuário ou senha inválidos.');
  except
    LSessao.Free;
    raise;
  end;
  TrocarUsuario(LSessao);
  FOnline := False;

  // Windows: o refresh abre sem digital, então a sessão volta sozinha quando houver rede
  if not FCofre.ExigeBiometria and (Length(LSessao.RefreshCifrado) > 0) then
    FCofre.Abrir(LSessao.RefreshCifrado,
      procedure(ARefresh: string)
      begin
        FApi.DefinirRenovacao(ARefresh);
      end,
      procedure(AFalha: TFalhaCofre)
      begin
        // sem refresh: a sincronização vai pedir login quando a rede voltar
      end);
end;

procedure TAuthService.DesligarBiometria;
var
  LSessao: TSessaoLocal;
begin
  FCofre.Esquecer;
  LSessao := FSessoes.Obter;
  if LSessao = nil then
    Exit;
  try
    LSessao.Biometria := False;
    LSessao.RefreshCifrado := nil;
    FSessoes.Gravar(LSessao);
  finally
    LSessao.Free;
  end;
end;

procedure TAuthService.EntrarComBiometria(const AResultado: TProc<TResultadoEntrada>);
var
  LSessao: TSessaoLocal;
begin
  LSessao := FSessoes.Obter;
  if (LSessao = nil) or not LSessao.Biometria or (Length(LSessao.RefreshCifrado) = 0) then
  begin
    LSessao.Free;
    AResultado(TResultadoEntrada.VoltarParaSenha);
    Exit;
  end;

  FCofre.Abrir(LSessao.RefreshCifrado,
    procedure(ARefresh: string)
    begin
      TrocarUsuario(LSessao);
      FApi.DefinirRenovacao(ARefresh);
      try
        FApi.Renovar;
        FOnline := True;
        AResultado(TResultadoEntrada.Online);
      except
        on EApiIndisponivel do
        begin
          FOnline := False;
          AResultado(TResultadoEntrada.Offline);
        end;
        on EApi do
        begin
          // sessão revogada na API: só com senha
          TrocarUsuario(nil);
          AResultado(TResultadoEntrada.VoltarParaSenha);
        end;
      end;
    end,
    procedure(AFalha: TFalhaCofre)
    begin
      LSessao.Free;
      case AFalha of
        TFalhaCofre.Cancelado:
          AResultado(TResultadoEntrada.Cancelado);
        TFalhaCofre.ChaveInvalidada:
          begin
            // digital nova no aparelho: a chave antiga não vale mais
            DesligarBiometria;
            AResultado(TResultadoEntrada.VoltarParaSenha);
          end;
      else
        AResultado(TResultadoEntrada.VoltarParaSenha);
      end;
    end);
end;

function TAuthService.BiometriaLigada: Boolean;
var
  LSessao: TSessaoLocal;
begin
  LSessao := FSessoes.Obter;
  try
    Result := (LSessao <> nil) and LSessao.Biometria;
  finally
    LSessao.Free;
  end;
end;

procedure TAuthService.LigarBiometria(ALigar: Boolean);
var
  LSessao: TSessaoLocal;
begin
  if not ALigar then
  begin
    DesligarBiometria;
    Exit;
  end;
  if not FBiometria.Disponivel or (FApi.TokenRenovacao = '') then
    raise EValidacao.Create('Entre com a senha e com internet para ligar a biometria.');
  LSessao := FSessoes.Obter;
  try
    LSessao.Biometria := True;
    LSessao.RefreshCifrado := FCofre.Guardar(FApi.TokenRenovacao);
    FSessoes.Gravar(LSessao);
  finally
    LSessao.Free;
  end;
end;

procedure TAuthService.Sair;
begin
  try
    FApi.Sair;
  except
    on EApi do
      ; // sem rede a sessão expira sozinha na API; o aparelho fica limpo do mesmo jeito
  end;
  FSessoes.ApagarDadosDoUsuario;
  FCofre.Esquecer;
  TrocarUsuario(nil);
  FOnline := False;
end;

end.
