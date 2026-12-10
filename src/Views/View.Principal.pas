unit View.Principal;

{
  Casca do app: cabeçalho, menu e a área onde as telas aparecem.
  O menu é um TMultiView: gaveta no Android (abre pelo ☰) e painel fixo no Windows,
  com o mesmo código. Antes de entrar, o form mostra só a tela de login.
}

interface

uses
  System.SysUtils, System.Types, System.UITypes, System.Classes, FMX.Types, FMX.Controls, FMX.Forms,
  FMX.Graphics, FMX.Dialogs, FMX.Layouts, FMX.Objects, FMX.StdCtrls, FMX.MultiView, View.Tela, View.Login;

type
  {$SCOPEDENUMS ON}
  // PedidoNovo não aparece no menu: abre pelos Pedidos e pelo detalhe do cliente
  TArea = (Inicio, Clientes, Produtos, Pedidos, Mapa, Visitas, Relatorios, Sincronizar, Configuracoes, PedidoNovo);
  {$SCOPEDENUMS OFF}

  TfrmPrincipal = class(TForm)
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
  private
    FFundo: TRectangle;
    FLogin: TTelaLogin;
    FCasca: TLayout;
    FMenu: TMultiView;
    FNomeVendedor: TLabel;
    FSituacao: TLabel;
    FTitulo: TLabel;
    FArea: TLayout;
    FTelas: array[TArea] of TTela;
    FAtual: TArea;
    procedure AplicarTemaSalvo;
    procedure MontarLogin;
    procedure MontarCasca;
    procedure MenuClick(Sender: TObject);
    procedure SincronizarClick(Sender: TObject);
    procedure Saiu;
    procedure TemaMudou;
    function CriarTela(AArea: TArea): TTela;
    procedure Reajustar(ATela: TTela);
    procedure AtualizarSituacao;
    {$IFDEF ANDROID}
    procedure GavetaAbrindo(Sender: TObject);
    procedure GavetaFechou(Sender: TObject);
    {$ENDIF}
  public
    /// Depois do login: monta o menu e abre o Início (online → já sincroniza).
    procedure Entrou(AOnline: Boolean);
    procedure Abrir(AArea: TArea);
    /// Dispara a sincronização em segundo plano e atualiza a tela atual no fim.
    procedure Sincronizar;
    function Tela(AArea: TArea): TTela;
  end;

var
  frmPrincipal: TfrmPrincipal;

const
  NOMES_AREA: array[TArea] of string = ('Início', 'Clientes', 'Produtos', 'Pedidos', 'Mapa', 'Visitas',
    'Relatórios', 'Sincronizar', 'Configurações', 'Novo pedido');

implementation

{$R *.fmx}

uses
  FMX.Platform, Infra.Tema, Controller.App, Service.Sincronizacao, View.Estilo, View.Sincronizar,
  View.Configuracoes, View.SeletorCliente, View.Clientes, View.Produtos, View.Visitas, View.Pedidos,
  View.PedidoNovo, View.Inicio, View.Mapa, View.Relatorios;

function SistemaEscuro: Boolean;
var
  LAparencia: IFMXSystemAppearanceService;
begin
  Result := TPlatformServices.Current.SupportsPlatformService(IFMXSystemAppearanceService, LAparencia) and
    (LAparencia.ThemeKind = TSystemThemeKind.Dark);
end;

procedure TfrmPrincipal.FormCreate(Sender: TObject);
begin
  AplicarTemaSalvo;
  FFundo := TRectangle.Create(Self);
  FFundo.Parent := Self;
  FFundo.Align := TAlignLayout.Contents;
  FFundo.Stroke.Kind := TBrushKind.None;
  FFundo.Fill.Color := Paleta.Fundo;
  MontarLogin;
end;

procedure TfrmPrincipal.FormDestroy(Sender: TObject);
begin
  EncerrarApp;
end;

procedure TfrmPrincipal.AplicarTemaSalvo;
begin
  AplicarPaleta(TemaEfetivo(App.Tema, SistemaEscuro));
end;

procedure TfrmPrincipal.MontarLogin;
begin
  FreeAndNil(FCasca);
  FLogin := TTelaLogin.Create(Self);
  FLogin.Parent := FFundo;
  FLogin.AoEntrar := Entrou;
  FLogin.Mostrar;
  Reajustar(FLogin);
end;

procedure TfrmPrincipal.Reajustar(ATela: TTela);
begin
  // na volta da fila a tela já está visível e alinhada com a largura final
  TThread.ForceQueue(nil,
    procedure
    begin
      if (ATela = FLogin) or ((FCasca <> nil) and (ATela = FTelas[FAtual])) then
        ATela.Reajustar;
    end);
end;

procedure TfrmPrincipal.MontarCasca;
var
  LCabecalho: TRectangle;
  LBotao: TLabel;
  LTopoMenu: TRectangle;
  LItens: TVertScrollBox;
  A: TArea;
  LItem: TLabel;
begin
  FillChar(FTelas, SizeOf(FTelas), 0);
  FCasca := TLayout.Create(Self);
  FCasca.Parent := FFundo;
  FCasca.Align := TAlignLayout.Client;

  FMenu := TMultiView.Create(Self);
  FMenu.Parent := FCasca;
  FMenu.Width := 240;
  {$IFDEF ANDROID}
  FMenu.Mode := TMultiViewMode.Drawer;
  // o mapa é uma janela nativa e ficaria por cima da gaveta
  FMenu.OnStartShowing := GavetaAbrindo;
  FMenu.OnHidden := GavetaFechou;
  {$ELSE}
  FMenu.Mode := TMultiViewMode.Panel;
  {$ENDIF}

  LTopoMenu := TRectangle.Create(FMenu);
  LTopoMenu.Parent := FMenu;
  LTopoMenu.Align := TAlignLayout.Top;
  LTopoMenu.Height := 84;
  LTopoMenu.Stroke.Kind := TBrushKind.None;
  LTopoMenu.Fill.Color := Paleta.Primaria;
  LTopoMenu.Padding.Rect := TRectF.Create(16, 18, 16, 10);
  FNomeVendedor := NovoLabel(LTopoMenu, '', 17, Paleta.TextoNaPrimaria, True);
  FSituacao := NovoLabel(LTopoMenu, '', 12, Paleta.TextoNaPrimaria);

  LItens := TVertScrollBox.Create(FMenu);
  LItens.Parent := FMenu;
  LItens.Align := TAlignLayout.Client;
  for A := Low(TArea) to TArea.Configuracoes do
  begin
    LItem := NovoLabel(LItens, NOMES_AREA[A], 16, Paleta.MenuTexto, False, TAlignLayout.Top);
    LItem.AutoSize := False;
    LItem.Height := 48;
    LItem.Margins.Left := 18;
    LItem.TextSettings.VertAlign := TTextAlign.Center;
    LItem.HitTest := True;
    LItem.Cursor := crHandPoint;
    LItem.Tag := Ord(A);
    LItem.OnClick := MenuClick;
  end;
  // fundo do menu (grafite), atrás dos itens
  with TRectangle.Create(FMenu) do
  begin
    Parent := FMenu;
    Align := TAlignLayout.Contents;
    Stroke.Kind := TBrushKind.None;
    Fill.Color := Paleta.Menu;
    SendToBack;
  end;

  LCabecalho := TRectangle.Create(FCasca);
  LCabecalho.Parent := FCasca;
  LCabecalho.Align := TAlignLayout.Top;
  LCabecalho.Height := 56;
  LCabecalho.Stroke.Kind := TBrushKind.None;
  LCabecalho.Fill.Color := Paleta.Primaria;
  LCabecalho.Padding.Rect := TRectF.Create(8, 0, 8, 0);
  {$IFDEF ANDROID}
  LBotao := NovoLabel(LCabecalho, '☰', 24, Paleta.TextoNaPrimaria, False, TAlignLayout.Left);
  LBotao.AutoSize := False;
  LBotao.Width := 44;
  LBotao.TextSettings.HorzAlign := TTextAlign.Center;
  LBotao.TextSettings.VertAlign := TTextAlign.Center;
  LBotao.HitTest := True;
  FMenu.MasterButton := LBotao;
  {$ENDIF}
  LBotao := NovoLabel(LCabecalho, '⟳', 24, Paleta.TextoNaPrimaria, False, TAlignLayout.Right);
  LBotao.AutoSize := False;
  LBotao.Width := 44;
  LBotao.TextSettings.HorzAlign := TTextAlign.Center;
  LBotao.TextSettings.VertAlign := TTextAlign.Center;
  LBotao.HitTest := True;
  LBotao.Cursor := crHandPoint;
  LBotao.OnClick := SincronizarClick;
  FTitulo := NovoLabel(LCabecalho, '', 19, Paleta.TextoNaPrimaria, True, TAlignLayout.Client);
  FTitulo.TextSettings.VertAlign := TTextAlign.Center;
  FTitulo.Margins.Left := 8;

  FArea := TLayout.Create(FCasca);
  FArea.Parent := FCasca;
  FArea.Align := TAlignLayout.Client;
  FMenu.TargetControl := FArea;
end;

{$IFDEF ANDROID}
procedure TfrmPrincipal.GavetaAbrindo(Sender: TObject);
begin
  if FTelas[TArea.Mapa] <> nil then
    TTelaMapa(FTelas[TArea.Mapa]).Encobrir(True);
end;

procedure TfrmPrincipal.GavetaFechou(Sender: TObject);
begin
  if FTelas[TArea.Mapa] <> nil then
    TTelaMapa(FTelas[TArea.Mapa]).Encobrir(False);
end;
{$ENDIF}

procedure TfrmPrincipal.AtualizarSituacao;
begin
  if (FNomeVendedor = nil) or (App.Auth.Usuario = nil) then
    Exit;
  FNomeVendedor.Text := App.Auth.Usuario.Nome;
  if App.Auth.Online then
    FSituacao.Text := 'online'
  else
    FSituacao.Text := 'offline · os pedidos ficam no aparelho';
end;

procedure TfrmPrincipal.Entrou(AOnline: Boolean);
begin
  // chamado de dentro da tela de login: ela só pode ser liberada depois que o evento terminar
  TThread.ForceQueue(nil,
    procedure
    begin
      FreeAndNil(FLogin);
      MontarCasca;
      AtualizarSituacao;
      Abrir(TArea.Inicio);
      if AOnline then
        Sincronizar;
    end);
end;

procedure TfrmPrincipal.Saiu;
begin
  TThread.ForceQueue(nil,
    procedure
    var
      A: TArea;
    begin
      for A := Low(TArea) to High(TArea) do
        FTelas[A] := nil; // são filhas da casca
      FreeAndNil(FCasca);
      FMenu := nil;
      FNomeVendedor := nil;
      MontarLogin;
    end);
end;

procedure TfrmPrincipal.TemaMudou;
begin
  // a tela de Configurações que pediu a troca é liberada junto: só depois do clique
  TThread.ForceQueue(nil,
    procedure
    var
      A: TArea;
    begin
      AplicarTemaSalvo;
      FFundo.Fill.Color := Paleta.Fundo;
      for A := Low(TArea) to High(TArea) do
        FTelas[A] := nil;
      FreeAndNil(FCasca);
      MontarCasca;
      AtualizarSituacao;
      Abrir(TArea.Configuracoes);
    end);
end;

function TfrmPrincipal.CriarTela(AArea: TArea): TTela;
begin
  case AArea of
    TArea.Inicio:
      begin
        Result := TTelaInicio.Create(Self);
        TTelaInicio(Result).AoNovoPedido :=
          procedure
          begin
            Abrir(TArea.PedidoNovo);
          end;
        TTelaInicio(Result).AoSincronizar :=
          procedure
          begin
            Abrir(TArea.Sincronizar);
            Sincronizar;
          end;
      end;
    TArea.Mapa:
      begin
        Result := TTelaMapa.Create(Self);
        TTelaMapa(Result).AoNovoPedido :=
          procedure(ACliente: TClienteEscolhido)
          begin
            Abrir(TArea.PedidoNovo);
            TTelaPedidoNovo(Tela(TArea.PedidoNovo)).ComCliente(ACliente);
          end;
        TTelaMapa(Result).AoAbrirPedido :=
          procedure(AIdLocal: Integer)
          begin
            Abrir(TArea.Pedidos);
            TTelaPedidos(Tela(TArea.Pedidos)).AbrirDetalhe(AIdLocal);
          end;
      end;
    TArea.Relatorios:
      Result := TTelaRelatorios.Create(Self);
    TArea.Clientes:
      begin
        Result := TTelaClientes.Create(Self);
        TTelaClientes(Result).AoCheckIn :=
          procedure(ACliente: TClienteEscolhido)
          begin
            Abrir(TArea.Visitas);
            TTelaVisitas(Tela(TArea.Visitas)).IniciarCheckIn(ACliente);
          end;
        TTelaClientes(Result).AoNovoPedido :=
          procedure(ACliente: TClienteEscolhido)
          begin
            Abrir(TArea.PedidoNovo);
            TTelaPedidoNovo(Tela(TArea.PedidoNovo)).ComCliente(ACliente);
          end;
      end;
    TArea.Pedidos:
      begin
        Result := TTelaPedidos.Create(Self);
        TTelaPedidos(Result).AoNovo :=
          procedure
          begin
            Abrir(TArea.PedidoNovo);
          end;
        TTelaPedidos(Result).AoEditar :=
          procedure(AIdLocal: Integer)
          begin
            Abrir(TArea.PedidoNovo);
            TTelaPedidoNovo(Tela(TArea.PedidoNovo)).Editar(AIdLocal);
            FTitulo.Text := Tela(TArea.PedidoNovo).Titulo;
          end;
      end;
    TArea.PedidoNovo:
      begin
        Result := TTelaPedidoNovo.Create(Self);
        TTelaPedidoNovo(Result).AoSair :=
          procedure
          begin
            Abrir(TArea.Pedidos);
          end;
        TTelaPedidoNovo(Result).AoNovoCliente :=
          procedure
          begin
            Abrir(TArea.Clientes);
            TTelaClientes(Tela(TArea.Clientes)).NovoCliente;
          end;
        TTelaPedidoNovo(Result).AoGravou :=
          procedure(AComLocal: Boolean)
          begin
            Abrir(TArea.Pedidos);
            TTelaPedidos(Tela(TArea.Pedidos)).Gravado(AComLocal);
            // com conexão o pedido já segue para a API
            if App.Auth.Online then
              Sincronizar;
          end;
      end;
    TArea.Produtos:
      Result := TTelaProdutos.Create(Self);
    TArea.Visitas:
      Result := TTelaVisitas.Create(Self);
    TArea.Sincronizar:
      Result := TTelaSincronizar.Create(Self);
    TArea.Configuracoes:
      begin
        Result := TTelaConfiguracoes.Create(Self);
        TTelaConfiguracoes(Result).AoSair := Saiu;
        TTelaConfiguracoes(Result).AoMudarTema := TemaMudou;
      end;
  else
    raise Exception.Create('Área sem tela: ' + NOMES_AREA[AArea]);
  end;
end;

function TfrmPrincipal.Tela(AArea: TArea): TTela;
begin
  if FTelas[AArea] = nil then
  begin
    FTelas[AArea] := CriarTela(AArea);
    FTelas[AArea].Parent := FArea;
  end;
  Result := FTelas[AArea];
end;

procedure TfrmPrincipal.Abrir(AArea: TArea);
var
  A: TArea;
begin
  FAtual := AArea;
  Tela(AArea);
  for A := Low(TArea) to High(TArea) do
    if FTelas[A] <> nil then
      FTelas[A].Visible := A = AArea;
  FTitulo.Text := FTelas[AArea].Titulo;
  FTelas[AArea].Mostrar;
  Reajustar(FTelas[AArea]);
  {$IFDEF ANDROID}
  FMenu.HideMaster;
  {$ENDIF}
end;

procedure TfrmPrincipal.MenuClick(Sender: TObject);
begin
  Abrir(TArea((Sender as TComponent).Tag));
end;

procedure TfrmPrincipal.SincronizarClick(Sender: TObject);
begin
  Abrir(TArea.Sincronizar);
  Sincronizar;
end;

procedure TfrmPrincipal.Sincronizar;
begin
  App.SincronizarEmSegundoPlano(nil,
    procedure(AResultado: TResultadoSync)
    begin
      if FCasca = nil then
        Exit;
      if AResultado.PrecisaLogin then
      begin
        AtualizarSituacao;
        ShowMessage('A sessão expirou. Entre de novo com a senha para sincronizar; nada do aparelho foi perdido.');
      end
      else if AResultado.Erro = '' then
      begin
        App.Auth.Online := True;
        AtualizarSituacao;
      end;
      if FTelas[TArea.Sincronizar] <> nil then
        TTelaSincronizar(FTelas[TArea.Sincronizar]).Sincronizou(AResultado);
      if FTelas[FAtual] <> nil then
        FTelas[FAtual].Atualizar;
    end);
end;

end.
