unit View.Tela;

// Base das telas: um TLayout com rolagem, montado em código (sem .fmx), que o principal
// coloca na área de conteúdo. Mostrar é chamado sempre que a tela volta a aparecer.

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, FMX.Types, FMX.Controls, FMX.Layouts,
  FMX.StdCtrls, FMX.Objects, FMX.Graphics, Infra.Async;

type
  TTela = class(TLayout)
  protected
    FConteudo: TVertScrollBox;
    FCorpo: TLayout;
    FAjustePendente: Boolean;
    FLarguraMedida: Single;
    procedure CorpoRedimensionado(Sender: TObject);
    procedure Montar; virtual; abstract;
    /// Mensagem curta no rodapé da tela (some sozinha).
    procedure Avisar(const ATexto: string; AErro: Boolean = False);
    procedure Limpar(AContainer: TFmxObject);
    /// Recalcula a altura do corpo pelo que está nele (chamar depois de montar ou recarregar).
    procedure AjustarAltura;
    /// Roda AProc na volta da fila. Para trocar o conteúdo da tela a partir de um clique de
    /// algo que está nela (liberar o controle no meio do próprio evento derruba o app).
    procedure Depois(const AProc: TProc);
  public
    constructor Create(AOwner: TComponent); override;
    function Titulo: string; virtual; abstract;
    /// A tela foi aberta pelo menu (volta ao estado inicial dela).
    procedure Mostrar; virtual;
    /// Os dados mudaram (fim da sincronização): recarrega sem tirar o vendedor do que está fazendo.
    procedure Atualizar; virtual;
    /// Remede textos e cartões. O principal chama depois que a tela aparece e está alinhada:
    /// antes disso as larguras ainda não são as finais.
    procedure Reajustar;
  end;

  TTelaClasse = class of TTela;

/// Mostra a mensagem de um erro vindo de ExecutarAsync.
procedure MostrarErro(AErro: TErroAsync);
procedure Confirmar(const APergunta: string; const ASim: TProc);

implementation

uses
  FMX.DialogService, View.Estilo;

procedure MostrarErro(AErro: TErroAsync);
begin
  TDialogService.ShowMessage(AErro.Mensagem);
end;

procedure Confirmar(const APergunta: string; const ASim: TProc);
begin
  TDialogService.MessageDialog(APergunta, TMsgDlgType.mtConfirmation, [TMsgDlgBtn.mbYes, TMsgDlgBtn.mbNo],
    TMsgDlgBtn.mbNo, 0,
    procedure(const AResultado: TModalResult)
    begin
      if AResultado = mrYes then
        ASim();
    end);
end;

constructor TTela.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Align := TAlignLayout.Client;
  FConteudo := TVertScrollBox.Create(Self);
  FConteudo.Parent := Self;
  FConteudo.Align := TAlignLayout.Client;
  FCorpo := TLayout.Create(Self);
  FCorpo.Parent := FConteudo;
  FCorpo.Align := TAlignLayout.Top;
  FCorpo.Padding.Rect := TRectF.Create(16, 14, 16, 14);
  FCorpo.OnResized := CorpoRedimensionado;
  Montar;
  AjustarAltura;
end;

procedure TTela.AjustarAltura;
var
  I: Integer;
  C: TControl;
begin
  // texto com quebra de linha muda de altura com a largura: cartões primeiro, depois o corpo
  for I := 0 to FCorpo.ControlsCount - 1 do
  begin
    C := FCorpo.Controls[I];
    if C.Visible and (C.TagString = 'ajustar') then
      AjustarAoConteudo(C);
  end;
  // o corpo cresce até caber tudo, para a rolagem funcionar
  AjustarAoConteudo(FCorpo);
end;

procedure TTela.CorpoRedimensionado(Sender: TObject);
begin
  // a altura dos textos depende da LARGURA; quando ela muda (a tela aparece, a janela ou o
  // aparelho gira), remede na próxima volta da fila. Mudança só de altura é a própria medição.
  if (Abs(FCorpo.Width - FLarguraMedida) < 0.5) or FAjustePendente then
    Exit;
  FLarguraMedida := FCorpo.Width;
  FAjustePendente := True;
  TThread.ForceQueue(nil,
    procedure
    begin
      FAjustePendente := False;
      AjustarAltura;
    end);
end;

procedure TTela.Mostrar;
begin
end;

procedure TTela.Atualizar;
begin
  Mostrar;
end;

procedure TTela.Depois(const AProc: TProc);
begin
  TThread.ForceQueue(nil,
    procedure
    begin
      AProc();
    end);
end;

procedure TTela.Reajustar;
begin
  AjustarAltura;
end;

procedure TTela.Limpar(AContainer: TFmxObject);
var
  I: Integer;
begin
  for I := AContainer.ChildrenCount - 1 downto 0 do
    AContainer.Children[I].Free;
end;

procedure TTela.Avisar(const ATexto: string; AErro: Boolean);
var
  LFaixa: TRectangle;
  LTexto: TLabel;
begin
  LFaixa := TRectangle.Create(Self);
  LFaixa.Parent := Self;
  LFaixa.Align := TAlignLayout.Bottom;
  LFaixa.Height := 52;
  LFaixa.Stroke.Kind := TBrushKind.None;
  if AErro then
    LFaixa.Fill.Color := Paleta.Erro
  else
    LFaixa.Fill.Color := Paleta.Menu;
  LTexto := NovoLabel(LFaixa, ATexto, 14, TAlphaColors.White, False, TAlignLayout.Client);
  LTexto.Margins.Rect := TRectF.Create(14, 0, 14, 0);
  LTexto.TextSettings.VertAlign := TTextAlign.Center;
  TThread.ForceQueue(nil,
    procedure
    begin
      LFaixa.Free;
    end, 3500);
end;

end.
