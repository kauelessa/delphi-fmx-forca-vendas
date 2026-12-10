unit View.Login;

{
  Entrada no app, nos três estados dos esboços:
  - primeiro acesso / senha: usuário, senha, chave de biometria (só onde existe) e servidor;
  - próximos acessos no Android: "Entrar com biometria", "Usar senha", "Trocar de usuário";
  - sem conexão: "Entrar offline" (com os dados do último acesso) ou "Tentar de novo".
}

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, FMX.Types, FMX.Controls, FMX.Layouts,
  FMX.StdCtrls, FMX.Edit, FMX.Objects, View.Tela;

type
  TTelaLogin = class(TTela)
  private
    FCartao: TRectangle;
    FUsuario: TEdit;
    FSenha: TEdit;
    FBiometria: TSwitch;
    FServidor: TEdit;
    FMensagem: TLabel;
    FBotaoEntrar: TRectangle;
    FOcupado: Boolean;
    // o que foi digitado: a tela "Sem conexão" libera os edits, e os botões dela ainda precisam disto
    FLoginDigitado: string;
    FSenhaDigitada: string;
    FAoEntrar: TProc<Boolean>;
    procedure ModoSenha(const AMensagem: string = '');
    procedure ModoBiometria;
    procedure ModoSemConexao;
    procedure EntrarClick(Sender: TObject);
    procedure BiometriaClick(Sender: TObject);
    procedure UsarSenhaClick(Sender: TObject);
    procedure TrocarUsuarioClick(Sender: TObject);
    procedure OfflineClick(Sender: TObject);
    procedure TentarDeNovoClick(Sender: TObject);
    procedure ServidorClick(Sender: TObject);
    procedure SalvarServidorClick(Sender: TObject);
    procedure Ocupado(AOcupado: Boolean; const ATexto: string = '');
    procedure Entrou(AOnline: Boolean);
    /// Troca o texto do aviso e remede a tela (o texto pode ocupar mais de uma linha).
    procedure Mensagem(const ATexto: string; ACor: TAlphaColor = 0);
  protected
    procedure Montar; override;
  public
    function Titulo: string; override;
    procedure Mostrar; override;
    /// Chamado ao entrar; o parâmetro diz se entrou online.
    property AoEntrar: TProc<Boolean> read FAoEntrar write FAoEntrar;
  end;

implementation

uses
  Infra.Http, Infra.Async, Infra.Plataforma, Model.Sessao, Model.Excecoes, Service.Auth, Controller.App, View.Estilo;

function TTelaLogin.Titulo: string;
begin
  Result := 'Entrar';
end;

procedure TTelaLogin.Montar;
var
  LTopo: TLayout;
begin
  LTopo := NovoEspaco(FCorpo, 120);
  NovoLabel(LTopo, 'Força de Vendas', 28, Paleta.Primaria, True, TAlignLayout.Bottom)
    .TextSettings.HorzAlign := TTextAlign.Center;
  NovoLabel(FCorpo, 'pedidos na rua, até sem internet', 14, Paleta.TextoSecundario)
    .TextSettings.HorzAlign := TTextAlign.Center;
  NovoEspaco(FCorpo, 18);
  FCartao := NovoCartao(FCorpo);
  FCartao.Padding.Rect := TRectF.Create(18, 14, 18, 14);
end;

procedure TTelaLogin.Mostrar;
var
  LSessao: TSessaoLocal;
begin
  LSessao := App.Auth.UltimoUsuario;
  try
    if (LSessao <> nil) and LSessao.Biometria and Plataforma.Biometria.Disponivel then
    begin
      ModoBiometria;
      BiometriaClick(nil); // próximos acessos: a digital já abre sozinha
    end
    else
      ModoSenha;
  finally
    LSessao.Free;
  end;
end;

procedure TTelaLogin.Mensagem(const ATexto: string; ACor: TAlphaColor);
begin
  if FMensagem = nil then
    Exit;
  if ACor = 0 then
    ACor := Paleta.Erro;
  FMensagem.TextSettings.FontColor := ACor;
  FMensagem.Text := ATexto;
  AjustarAltura;
end;

procedure TTelaLogin.Ocupado(AOcupado: Boolean; const ATexto: string);
begin
  FOcupado := AOcupado;
  if FBotaoEntrar <> nil then
    HabilitarBotao(FBotaoEntrar, not AOcupado);
  if ATexto <> '' then
    Mensagem(ATexto, Paleta.TextoSecundario);
end;

procedure TTelaLogin.ModoSenha(const AMensagem: string);
var
  LSessao: TSessaoLocal;
  LLinha: TLayout;
  LLink: TLabel;
begin
  FSenhaDigitada := ''; // a senha não fica na memória além da tela "Sem conexão"
  Limpar(FCartao);
  FBotaoEntrar := nil;
  FUsuario := NovoCampo(FCartao, 'Usuário', 'o mesmo da API');
  LSessao := App.Auth.UltimoUsuario;
  try
    if LSessao <> nil then
      FUsuario.Text := LSessao.Login;
  finally
    LSessao.Free;
  end;
  FSenha := NovoCampo(FCartao, 'Senha');
  FSenha.Password := True;
  FSenha.ReturnKeyType := TReturnKeyType.Go;

  FBiometria := nil;
  if Plataforma.Biometria.Disponivel then
  begin
    LLinha := NovoEspaco(FCartao, 40);
    FBiometria := TSwitch.Create(LLinha);
    FBiometria.Parent := LLinha;
    FBiometria.Align := TAlignLayout.Right;
    FBiometria.IsChecked := True;
    NovoLabel(LLinha, 'Entrar com biometria nas próximas vezes', 14, 0, False, TAlignLayout.Client)
      .TextSettings.VertAlign := TTextAlign.Center;
  end;

  FMensagem := NovoLabel(FCartao, AMensagem, 13, Paleta.Erro);
  FBotaoEntrar := NovoBotao(FCartao, 'Entrar', EntrarClick);
  LLink := NovoLabel(FCartao, 'Servidor: ' + App.UrlApi, 13, Paleta.Primaria);
  LLink.TextSettings.HorzAlign := TTextAlign.Center;
  LLink.HitTest := True;
  LLink.Cursor := crHandPoint;
  LLink.OnClick := ServidorClick;
  FServidor := nil;
  AjustarAoConteudo(FCartao);
  AjustarAltura;
end;

procedure TTelaLogin.ServidorClick(Sender: TObject);
begin
  if FServidor <> nil then
    Exit;
  FServidor := NovoCampo(FCartao, 'Endereço da API', 'http://192.168.0.10:9000');
  FServidor.Text := App.UrlApi;
  FServidor.KeyboardType := TVirtualKeyboardType.URL;
  NovoBotao(FCartao, 'Salvar servidor', SalvarServidorClick, TTipoBotao.Secundario);
  AjustarAoConteudo(FCartao);
  AjustarAltura;
end;

procedure TTelaLogin.SalvarServidorClick(Sender: TObject);
begin
  try
    App.DefinirUrlApi(FServidor.Text);
  except
    on E: Exception do
    begin
      Avisar(E.Message, True);
      Exit;
    end;
  end;
  // refazer o cartão libera este botão: só depois que o clique terminar
  Depois(
    procedure
    begin
      ModoSenha;
      Avisar('Servidor alterado.');
    end);
end;

procedure TTelaLogin.ModoBiometria;
var
  LSessao: TSessaoLocal;
begin
  FSenhaDigitada := '';
  Limpar(FCartao);
  FBotaoEntrar := nil;
  LSessao := App.Auth.UltimoUsuario;
  try
    NovoLabel(FCartao, 'Olá, ' + LSessao.Nome, 20, 0, True).TextSettings.HorzAlign := TTextAlign.Center;
  finally
    LSessao.Free;
  end;
  FMensagem := NovoLabel(FCartao, '', 13, Paleta.TextoSecundario);
  FMensagem.TextSettings.HorzAlign := TTextAlign.Center;
  NovoBotao(FCartao, 'Entrar com biometria', BiometriaClick);
  NovoBotao(FCartao, 'Usar senha', UsarSenhaClick, TTipoBotao.Secundario);
  NovoBotao(FCartao, 'Trocar de usuário', TrocarUsuarioClick, TTipoBotao.Secundario);
  AjustarAoConteudo(FCartao);
  AjustarAltura;
end;

procedure TTelaLogin.ModoSemConexao;
begin
  Limpar(FCartao);
  // os controles do modo senha foram liberados: sem isto os ponteiros ficam soltos
  FBotaoEntrar := nil;
  FUsuario := nil;
  FSenha := nil;
  FBiometria := nil;
  FServidor := nil;
  NovoLabel(FCartao, 'Sem conexão', 20, Paleta.Alerta, True);
  NovoLabel(FCartao, 'A API não respondeu. Você pode entrar com os dados do último acesso e trabalhar ' +
    'offline; os pedidos ficam guardados no aparelho.', 14, Paleta.TextoSecundario);
  NovoEspaco(FCartao, 8);
  FMensagem := NovoLabel(FCartao, '', 13, Paleta.Erro);
  NovoBotao(FCartao, 'Entrar offline', OfflineClick);
  NovoBotao(FCartao, 'Tentar de novo', TentarDeNovoClick, TTipoBotao.Secundario);
  AjustarAoConteudo(FCartao);
  AjustarAltura;
end;

procedure TTelaLogin.Entrou(AOnline: Boolean);
begin
  FSenhaDigitada := '';
  Ocupado(False);
  if Assigned(FAoEntrar) then
    FAoEntrar(AOnline);
end;

procedure TTelaLogin.EntrarClick(Sender: TObject);
var
  LLogin, LSenha: string;
  LBiometria: Boolean;
begin
  if FOcupado then
    Exit;
  LLogin := FUsuario.Text.Trim;
  LSenha := FSenha.Text;
  if (LLogin = '') or (LSenha = '') then
  begin
    Mensagem('Informe usuário e senha.');
    Exit;
  end;
  FLoginDigitado := LLogin;
  FSenhaDigitada := LSenha;
  LBiometria := (FBiometria <> nil) and FBiometria.IsChecked;
  Ocupado(True, 'Entrando...');
  ExecutarAsync(
    procedure
    begin
      App.Auth.EntrarOnline(LLogin, LSenha, LBiometria);
    end,
    procedure
    begin
      Entrou(True);
    end,
    procedure(AErro: TErroAsync)
    begin
      Ocupado(False);
      if AErro.Classe.InheritsFrom(EApiIndisponivel) then
        ModoSemConexao
      else
        Mensagem(AErro.Mensagem);
    end);
end;

procedure TTelaLogin.OfflineClick(Sender: TObject);
var
  LLogin, LSenha: string;
begin
  LLogin := FLoginDigitado;
  LSenha := FSenhaDigitada;
  if (LLogin = '') or (LSenha = '') then
    Exit;
  ExecutarAsync(
    procedure
    begin
      App.Auth.EntrarOffline(LLogin, LSenha);
    end,
    procedure
    begin
      Entrou(False);
    end,
    procedure(AErro: TErroAsync)
    begin
      Mensagem(AErro.Mensagem);
    end);
end;

procedure TTelaLogin.TentarDeNovoClick(Sender: TObject);
var
  LLogin, LSenha: string;
begin
  // o que foi digitado vem dos campos de texto próprios: os edits já foram liberados
  LLogin := FLoginDigitado;
  LSenha := FSenhaDigitada;
  Depois(
    procedure
    begin
      ModoSenha;
      FUsuario.Text := LLogin;
      FSenha.Text := LSenha;
      EntrarClick(nil);
    end);
end;

procedure TTelaLogin.BiometriaClick(Sender: TObject);
begin
  if FOcupado then
    Exit;
  Ocupado(True, 'Confirme a digital...');
  App.Auth.EntrarComBiometria(
    procedure(AResultado: TResultadoEntrada)
    begin
      Ocupado(False);
      case AResultado of
        TResultadoEntrada.Online:
          Entrou(True);
        TResultadoEntrada.Offline:
          Entrou(False);
        TResultadoEntrada.VoltarParaSenha:
          ModoSenha('Entre com a senha para reativar a biometria.');
        TResultadoEntrada.Cancelado:
          Mensagem('');
      end;
    end);
end;

procedure TTelaLogin.UsarSenhaClick(Sender: TObject);
begin
  // ModoSenha refaz o cartão e libera o botão que acabou de ser clicado: ao fim do clique
  Depois(
    procedure
    begin
      ModoSenha;
    end);
end;

procedure TTelaLogin.TrocarUsuarioClick(Sender: TObject);
begin
  Depois(
    procedure
    begin
      ModoSenha;
      FUsuario.Text := '';
      FUsuario.SetFocus;
    end);
end;

end.
