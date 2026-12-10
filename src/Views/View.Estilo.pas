unit View.Estilo;

{
  Visual do app: paleta dos esboços aprovados (azul #1565c0, grafite, cartões
  brancos sobre fundo claro) e as peças que todas as telas usam. O tema escuro
  troca a paleta; os controles nativos (campos de texto, chaves) seguem o
  estilo da plataforma.
}

interface

uses
  System.SysUtils, System.Classes, System.UITypes, System.Types, FMX.Types, FMX.Controls, FMX.Objects,
  FMX.StdCtrls, FMX.Edit, FMX.Layouts, FMX.Graphics, FMX.TextLayout, Infra.Tema;

type
  TPaleta = record
    Fundo: TAlphaColor;
    Cartao: TAlphaColor;
    Borda: TAlphaColor;
    Texto: TAlphaColor;
    TextoSecundario: TAlphaColor;
    Primaria: TAlphaColor;
    PrimariaClara: TAlphaColor;
    TextoNaPrimaria: TAlphaColor;
    Sucesso: TAlphaColor;
    SucessoClaro: TAlphaColor;
    Alerta: TAlphaColor;
    AlertaClaro: TAlphaColor;
    Erro: TAlphaColor;
    ErroClaro: TAlphaColor;
    Menu: TAlphaColor;
    MenuTexto: TAlphaColor;
  end;

  {$SCOPEDENUMS ON}
  TTipoBotao = (Primario, Secundario, Perigo);
  {$SCOPEDENUMS OFF}

  /// Linha que divide a largura em partes iguais entre os filhos (botões lado a lado,
  /// segmentos). O TGridPanelLayout não dividiu por igual em tempo de execução.
  TFaixaIgual = class(TLayout)
  private
    FEspaco: Single;
    FDistribuindo: Boolean;
  protected
    procedure DoRealign; override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    property Espaco: Single read FEspaco write FEspaco;
  end;

var
  Paleta: TPaleta;
  TemaAtual: TTema;

procedure AplicarPaleta(ATema: TTema);
/// O FMX empilha um controle novo alinhado no topo ANTES dos que já existem;
/// isto o manda para o fim, na ordem em que as telas são escritas.
procedure NoFim(AControle: TControl);

function NovoLabel(AParent: TFmxObject; const ATexto: string; ATamanho: Single = 14; ACor: TAlphaColor = 0;
  ANegrito: Boolean = False; AAlign: TAlignLayout = TAlignLayout.Top): TLabel;
function NovoCartao(AParent: TFmxObject; AAltura: Single = 0; AAlign: TAlignLayout = TAlignLayout.Top): TRectangle;
function NovoBotao(AParent: TFmxObject; const ATexto: string; AOnClick: TNotifyEvent;
  ATipo: TTipoBotao = TTipoBotao.Primario; AAlign: TAlignLayout = TAlignLayout.Top): TRectangle;
procedure HabilitarBotao(ABotao: TRectangle; AHabilitado: Boolean);
function NovoCampo(AParent: TFmxObject; const ARotulo: string; const ADica: string = ''): TEdit;
function NovaBusca(AParent: TFmxObject; const ADica: string; AOnChange: TNotifyEvent): TEdit;
/// Cor do texto digitado: no Android o campo não tem fundo próprio (fica sobre o cartão).
procedure CorDoCampo(ACampo: TControl);
function NovoEspaco(AParent: TFmxObject; AAltura: Single): TLayout;
/// Linha de lista: título, detalhe e um selo (situação) à direita; Tag recebe o id.
function NovaLinha(AParent: TFmxObject; const ATitulo, ADetalhe, ASelo: string; ACorSelo: TAlphaColor;
  AId: Integer; AOnClick: TNotifyEvent): TRectangle;
/// Link "← Voltar" no topo das telas com mais de um modo.
function NovoVoltar(AParent: TFmxObject; AOnClick: TNotifyEvent; const ATexto: string = '← Voltar'): TLabel;
function Moeda(AValor: Currency): string;
/// Altura = o que está dentro (filhos alinhados no topo) + padding. Para cartões e corpos com rolagem.
procedure AjustarAoConteudo(AControle: TControl);

implementation

procedure AplicarPaleta(ATema: TTema);
begin
  TemaAtual := ATema;
  if ATema = TTema.Escuro then
  begin
    Paleta.Fundo := $FF121417;
    Paleta.Cartao := $FF1E2227;
    Paleta.Borda := $FF2F353C;
    Paleta.Texto := $FFECEFF1;
    Paleta.TextoSecundario := $FF9AA5B1;
    Paleta.Primaria := $FF64B5F6;
    Paleta.PrimariaClara := $FF1A2B3D;
    Paleta.TextoNaPrimaria := $FF0D1B2A;
    Paleta.Sucesso := $FF81C784;
    Paleta.SucessoClaro := $FF1B2E1C;
    Paleta.Alerta := $FFFFB74D;
    Paleta.AlertaClaro := $FF33261A;
    Paleta.Erro := $FFE57373;
    Paleta.ErroClaro := $FF3A1F1F;
    Paleta.Menu := $FF181B1F;
    Paleta.MenuTexto := $FFECEFF1;
  end
  else
  begin
    Paleta.Fundo := $FFFAFAFA;
    Paleta.Cartao := TAlphaColors.White;
    Paleta.Borda := $FFE0E4E8;
    Paleta.Texto := $FF263238;
    Paleta.TextoSecundario := $FF607D8B;
    Paleta.Primaria := $FF1565C0;
    Paleta.PrimariaClara := $FFE3F2FD;
    Paleta.TextoNaPrimaria := TAlphaColors.White;
    Paleta.Sucesso := $FF2E7D32;
    Paleta.SucessoClaro := $FFDCEDC8;
    Paleta.Alerta := $FFE65100;
    Paleta.AlertaClaro := $FFFFF3E0;
    Paleta.Erro := $FFC62828;
    Paleta.ErroClaro := $FFFFEBEE;
    Paleta.Menu := $FF263238;
    Paleta.MenuTexto := TAlphaColors.White;
  end;
end;

{ TFaixaIgual }

constructor TFaixaIgual.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FEspaco := 8;
end;

procedure TFaixaIgual.Resize;
begin
  inherited;
  // a largura final só chega depois dos filhos: sem isto a divisão ficava com a largura antiga
  Realign;
end;

procedure TFaixaIgual.DoRealign;
var
  I: Integer;
  W: Single;
begin
  // sem inherited: a divisão é toda daqui e vale mesmo com o Align que o filho tiver
  // (NovoBotao põe Align = Top DEPOIS de adicionar o botão; com Resize isso desfazia a
  // divisão sempre que a faixa era refeita com a mesma largura)
  if FDistribuindo or (ControlsCount = 0) then
    Exit;
  FDistribuindo := True;
  try
    W := (Width - FEspaco * (ControlsCount - 1)) / ControlsCount;
    for I := 0 to ControlsCount - 1 do
      Controls[I].SetBounds(I * (W + FEspaco), 0, W, Height);
  finally
    FDistribuindo := False;
  end;
end;

procedure NoFim(AControle: TControl);
begin
  AControle.Position.Y := 1E6;
  AControle.Position.X := 1E6;
end;

function NovoLabel(AParent: TFmxObject; const ATexto: string; ATamanho: Single; ACor: TAlphaColor;
  ANegrito: Boolean; AAlign: TAlignLayout): TLabel;
begin
  Result := TLabel.Create(AParent);
  Result.Parent := AParent;
  NoFim(Result);
  Result.Align := AAlign;
  Result.StyledSettings := [TStyledSetting.Family];
  Result.TextSettings.Font.Size := ATamanho;
  if ANegrito then
    Result.TextSettings.Font.Style := [TFontStyle.fsBold];
  if ACor = 0 then
    ACor := Paleta.Texto;
  Result.TextSettings.FontColor := ACor;
  Result.TextSettings.WordWrap := True;
  // AutoSize do TLabel recalcula tarde demais para medir a tela; a altura é calculada em
  // AjustarAoConteudo (texto com quebra) e começa com a de uma linha
  Result.AutoSize := False;
  Result.Height := Round(ATamanho * 1.5);
  Result.Text := ATexto;
end;

function NovoCartao(AParent: TFmxObject; AAltura: Single; AAlign: TAlignLayout): TRectangle;
begin
  Result := TRectangle.Create(AParent);
  Result.Parent := AParent;
  NoFim(Result);
  Result.Align := AAlign;
  if AAltura > 0 then
    Result.Height := AAltura;
  Result.Fill.Color := Paleta.Cartao;
  Result.Stroke.Color := Paleta.Borda;
  Result.XRadius := 12;
  Result.YRadius := 12;
  Result.TagString := 'ajustar'; // a altura acompanha o conteúdo (TTela.AjustarAltura)
  Result.Margins.Rect := TRectF.Create(0, 0, 0, 10);
  Result.Padding.Rect := TRectF.Create(14, 10, 14, 10);
end;

procedure PintarBotao(ABotao: TRectangle; ATipo: TTipoBotao);
var
  LTexto: TLabel;
begin
  LTexto := ABotao.Children[0] as TLabel;
  case ATipo of
    TTipoBotao.Primario:
      begin
        ABotao.Fill.Color := Paleta.Primaria;
        LTexto.TextSettings.FontColor := Paleta.TextoNaPrimaria;
      end;
    TTipoBotao.Perigo:
      begin
        ABotao.Fill.Color := Paleta.ErroClaro;
        LTexto.TextSettings.FontColor := Paleta.Erro;
      end;
  else
    ABotao.Fill.Color := Paleta.PrimariaClara;
    LTexto.TextSettings.FontColor := Paleta.Primaria;
  end;
end;

function NovoBotao(AParent: TFmxObject; const ATexto: string; AOnClick: TNotifyEvent; ATipo: TTipoBotao;
  AAlign: TAlignLayout): TRectangle;
var
  LTexto: TLabel;
begin
  // botão desenhado: o TButton nativo não aceita a cor de destaque nas duas plataformas
  Result := TRectangle.Create(AParent);
  Result.Parent := AParent;
  NoFim(Result);
  Result.Align := AAlign;
  Result.Height := 46;
  Result.XRadius := 10;
  Result.YRadius := 10;
  Result.Stroke.Kind := TBrushKind.None;
  Result.Margins.Rect := TRectF.Create(0, 4, 0, 6);
  Result.Cursor := crHandPoint;
  Result.OnClick := AOnClick;
  Result.Tag := Ord(ATipo);
  LTexto := TLabel.Create(Result);
  LTexto.Parent := Result;
  LTexto.Align := TAlignLayout.Client;
  LTexto.HitTest := False;
  LTexto.StyledSettings := [TStyledSetting.Family];
  LTexto.TextSettings.HorzAlign := TTextAlign.Center;
  LTexto.TextSettings.Font.Size := 15;
  LTexto.TextSettings.Font.Style := [TFontStyle.fsBold];
  LTexto.Text := ATexto;
  PintarBotao(Result, ATipo);
end;

procedure HabilitarBotao(ABotao: TRectangle; AHabilitado: Boolean);
begin
  ABotao.Enabled := AHabilitado;
  if AHabilitado then
    ABotao.Opacity := 1
  else
    ABotao.Opacity := 0.5;
end;

procedure CorDoCampo(ACampo: TControl);
{$IFDEF ANDROID}
var
  LTexto: ITextSettings;
{$ENDIF}
begin
  // no Windows o campo é branco e o texto padrão (escuro) já serve
  {$IFDEF ANDROID}
  if Supports(ACampo, ITextSettings, LTexto) then
  begin
    LTexto.StyledSettings := LTexto.StyledSettings - [TStyledSetting.FontColor];
    LTexto.TextSettings.FontColor := Paleta.Texto;
  end;
  {$ENDIF}
end;

function NovoCampo(AParent: TFmxObject; const ARotulo, ADica: string): TEdit;
begin
  NovoLabel(AParent, ARotulo, 13, Paleta.TextoSecundario).Margins.Top := 6;
  Result := TEdit.Create(AParent);
  Result.Parent := AParent;
  NoFim(Result);
  Result.Align := TAlignLayout.Top;
  Result.Height := 40;
  Result.TextPrompt := ADica;
  Result.Margins.Rect := TRectF.Create(0, 2, 0, 6);
  CorDoCampo(Result);
end;

function NovaBusca(AParent: TFmxObject; const ADica: string; AOnChange: TNotifyEvent): TEdit;
begin
  Result := TEdit.Create(AParent);
  Result.Parent := AParent;
  NoFim(Result);
  Result.Align := TAlignLayout.Top;
  Result.Height := 42;
  Result.TextPrompt := ADica;
  Result.Margins.Rect := TRectF.Create(0, 0, 0, 10);
  Result.OnChangeTracking := AOnChange;
  CorDoCampo(Result);
end;

function NovoEspaco(AParent: TFmxObject; AAltura: Single): TLayout;
begin
  Result := TLayout.Create(AParent);
  Result.Parent := AParent;
  NoFim(Result);
  Result.Align := TAlignLayout.Top;
  Result.Height := AAltura;
end;

function NovaLinha(AParent: TFmxObject; const ATitulo, ADetalhe, ASelo: string; ACorSelo: TAlphaColor;
  AId: Integer; AOnClick: TNotifyEvent): TRectangle;
var
  LTextos: TLayout;
  LSelo: TLabel;
begin
  Result := NovoCartao(AParent, 64);
  Result.TagString := ''; // linha tem altura fixa
  Result.Margins.Bottom := 8;
  Result.Tag := AId;
  Result.OnClick := AOnClick;
  if Assigned(AOnClick) then
    Result.Cursor := crHandPoint;
  if ASelo <> '' then
  begin
    LSelo := NovoLabel(Result, ASelo, 12, ACorSelo, True, TAlignLayout.Right);
    LSelo.AutoSize := False;
    LSelo.Width := 130;
    LSelo.TextSettings.HorzAlign := TTextAlign.Trailing;
    LSelo.HitTest := False;
  end;
  LTextos := TLayout.Create(Result);
  LTextos.Parent := Result;
  LTextos.Align := TAlignLayout.Client;
  LTextos.HitTest := False;
  NovoLabel(LTextos, ATitulo, 15, 0, True).HitTest := False;
  NovoLabel(LTextos, ADetalhe, 13, Paleta.TextoSecundario).HitTest := False;
end;

function NovoVoltar(AParent: TFmxObject; AOnClick: TNotifyEvent; const ATexto: string): TLabel;
begin
  Result := NovoLabel(AParent, ATexto, 15, Paleta.Primaria, True);
  Result.HitTest := True;
  Result.Cursor := crHandPoint;
  Result.OnClick := AOnClick;
  Result.Margins.Bottom := 8;
end;

type
  TControlAcesso = class(TControl); // Realign é protegido

procedure AjustarLabel(ALabel: TLabel; AParent: TControl);
var
  LLayout: TTextLayout;
  LLargura: Single;
begin
  // largura do pai: a do próprio label pode ainda não ter sido realinhada
  LLargura := AParent.Width - AParent.Padding.Left - AParent.Padding.Right - ALabel.Margins.Left -
    ALabel.Margins.Right;
  if LLargura <= 0 then
    Exit;
  LLayout := TTextLayoutManager.DefaultTextLayout.Create;
  try
    LLayout.BeginUpdate;
    LLayout.MaxSize := TPointF.Create(LLargura, 100000);
    LLayout.WordWrap := ALabel.TextSettings.WordWrap;
    LLayout.Font.Assign(ALabel.TextSettings.Font);
    LLayout.Text := ALabel.Text;
    LLayout.EndUpdate;
    if ALabel.Text = '' then
      ALabel.Height := 4
    else
      ALabel.Height := Round(LLayout.TextHeight) + 3;
  finally
    LLayout.Free;
  end;
end;

procedure AjustarAoConteudo(AControle: TControl);
var
  I: Integer;
  LFundo: Single;
  C: TControl;
begin
  // não precisa crescer antes: alinhados no topo se empilham mesmo passando da altura do pai
  // (e crescer faria a barra de rolagem aparecer e mudar a largura no meio da medição)
  TControlAcesso(AControle).Realign;
  // texto com quebra: a altura depende da largura que o Realign acabou de dar
  for I := 0 to AControle.ControlsCount - 1 do
    if (AControle.Controls[I] is TLabel) and (AControle.Controls[I].Align = TAlignLayout.Top) then
      AjustarLabel(TLabel(AControle.Controls[I]), AControle);
  TControlAcesso(AControle).Realign;
  LFundo := 0;
  for I := 0 to AControle.ControlsCount - 1 do
  begin
    C := AControle.Controls[I];
    if C.Visible and (C.Align in [TAlignLayout.Top, TAlignLayout.MostTop]) and
      (C.BoundsRect.Bottom + C.Margins.Bottom > LFundo) then
      LFundo := C.BoundsRect.Bottom + C.Margins.Bottom;
  end;
  AControle.Height := LFundo + AControle.Padding.Bottom;
end;

var
  GFormatoBr: TFormatSettings;

function Moeda(AValor: Currency): string;
begin
  // sempre no formato brasileiro, mesmo com o aparelho em outro idioma
  Result := FormatCurr('"R$ "#,##0.00', AValor, GFormatoBr);
end;

initialization
  GFormatoBr := TFormatSettings.Create('pt-BR');
  AplicarPaleta(TTema.Claro);

end.
