unit Comp.Assinatura;

{
  Quadro de assinatura do cliente. O dedo (ou o mouse) desenha traços num TPathData;
  ComoPng devolve a imagem em fundo branco no tamanho pedido, que vai com o pedido
  para a API.

  Dentro de uma tela com rolagem, arrastar o dedo rolaria a tela em vez de desenhar:
  enquanto o traço está sendo feito, o toque da rolagem fica desligado.
}

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, System.Math, FMX.Types, FMX.Controls,
  FMX.Objects, FMX.Graphics, FMX.Layouts, FMX.InertialMovement;

type
  TAssinatura = class(TPaintBox)
  private
    FTracos: TPathData;
    FSegmentos: Integer;
    FTracando: Boolean;
    FRolagem: TCustomScrollBox;
    FToqueDaRolagem: TTouchTracking;
    FAoMudar: TNotifyEvent;
    procedure PrenderRolagem;
    procedure SoltarRolagem;
    procedure Mudou;
  protected
    procedure Paint; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Single); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Single); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Single); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure IniciarTraco(const APonto: TPointF);
    procedure EstenderTraco(const APonto: TPointF);
    procedure Limpar;
    /// Só um toque, sem arrastar, não conta como assinatura.
    function Vazia: Boolean;
    /// PNG em fundo branco, com os traços na mesma proporção do quadro. Vazia → bytes vazios.
    function ComoPng(ALargura, AAltura: Integer): TBytes;
    property AoMudar: TNotifyEvent read FAoMudar write FAoMudar;
  end;

implementation

const
  COR_TINTA = $FF1F2937;
  ESPESSURA = 2.5;

procedure PrepararCaneta(ACanvas: TCanvas; AEspessura: Single);
begin
  ACanvas.Stroke.Kind := TBrushKind.Solid;
  ACanvas.Stroke.Color := COR_TINTA;
  ACanvas.Stroke.Thickness := AEspessura;
  ACanvas.Stroke.Cap := TStrokeCap.Round;
  ACanvas.Stroke.Join := TStrokeJoin.Round;
end;

constructor TAssinatura.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTracos := TPathData.Create;
  HitTest := True;
  AutoCapture := True; // o traço continua mesmo se o dedo sair do quadro
end;

destructor TAssinatura.Destroy;
begin
  FTracos.Free;
  inherited;
end;

procedure TAssinatura.IniciarTraco(const APonto: TPointF);
begin
  FTracos.MoveTo(APonto);
end;

procedure TAssinatura.EstenderTraco(const APonto: TPointF);
begin
  FTracos.LineTo(APonto);
  Inc(FSegmentos);
  Mudou;
end;

procedure TAssinatura.Limpar;
begin
  FTracos.Clear;
  FSegmentos := 0;
  Mudou;
end;

function TAssinatura.Vazia: Boolean;
begin
  Result := FSegmentos = 0;
end;

procedure TAssinatura.Mudou;
begin
  Repaint;
  if Assigned(FAoMudar) then
    FAoMudar(Self);
end;

procedure TAssinatura.PrenderRolagem;
var
  O: TFmxObject;
begin
  O := Parent;
  while (O <> nil) and not (O is TCustomScrollBox) do
    O := O.Parent;
  FRolagem := TCustomScrollBox(O);
  if FRolagem <> nil then
  begin
    FToqueDaRolagem := FRolagem.AniCalculations.TouchTracking;
    FRolagem.AniCalculations.TouchTracking := [];
  end;
end;

procedure TAssinatura.SoltarRolagem;
begin
  if FRolagem <> nil then
    FRolagem.AniCalculations.TouchTracking := FToqueDaRolagem;
  FRolagem := nil;
end;

procedure TAssinatura.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  inherited;
  if Button <> TMouseButton.mbLeft then
    Exit;
  FTracando := True;
  PrenderRolagem;
  IniciarTraco(PointF(X, Y));
end;

procedure TAssinatura.MouseMove(Shift: TShiftState; X, Y: Single);
begin
  inherited;
  if FTracando then
    EstenderTraco(PointF(X, Y));
end;

procedure TAssinatura.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
  inherited;
  if not FTracando then
    Exit;
  FTracando := False;
  SoltarRolagem;
end;

procedure TAssinatura.Paint;
var
  R: TRectF;
begin
  R := LocalRect;
  Canvas.Fill.Kind := TBrushKind.Solid;
  Canvas.Fill.Color := TAlphaColors.White;
  Canvas.FillRect(R, 8, 8, AllCorners, AbsoluteOpacity);

  // linha de base e dica, como num papel
  Canvas.Stroke.Kind := TBrushKind.Solid;
  Canvas.Stroke.Color := $FFD1D5DB;
  Canvas.Stroke.Thickness := 1;
  Canvas.DrawLine(PointF(R.Left + 20, R.Bottom - 28), PointF(R.Right - 20, R.Bottom - 28), AbsoluteOpacity);
  if Vazia then
  begin
    Canvas.Fill.Color := $FF9CA3AF;
    Canvas.Font.Size := 13;
    Canvas.FillText(RectF(R.Left, R.Bottom - 26, R.Right, R.Bottom - 4), 'assine aqui', False, AbsoluteOpacity,
      [], TTextAlign.Center, TTextAlign.Center);
  end;

  PrepararCaneta(Canvas, ESPESSURA);
  Canvas.DrawPath(FTracos, AbsoluteOpacity);
  inherited; // OnPaint, se alguém usar
end;

function TAssinatura.ComoPng(ALargura, AAltura: Integer): TBytes;
var
  LBmp: TBitmap;
  LTracos: TPathData;
  LEscala: Single;
  LStream: TBytesStream;
begin
  if Vazia then
    Exit(nil);
  // mesma escala nos dois eixos (a assinatura não deforma) e centralizada
  LEscala := 1;
  if (Width > 0) and (Height > 0) then
    LEscala := Min(ALargura / Width, AAltura / Height);

  LBmp := TBitmap.Create(ALargura, AAltura);
  LTracos := TPathData.Create;
  LStream := TBytesStream.Create;
  try
    LTracos.Assign(FTracos);
    LTracos.Scale(LEscala, LEscala);
    LTracos.Translate((ALargura - Width * LEscala) / 2, (AAltura - Height * LEscala) / 2);
    if LBmp.Canvas.BeginScene then
    try
      LBmp.Canvas.Clear(TAlphaColors.White);
      PrepararCaneta(LBmp.Canvas, ESPESSURA * LEscala);
      LBmp.Canvas.DrawPath(LTracos, 1);
    finally
      LBmp.Canvas.EndScene;
    end;
    LBmp.SaveToStream(LStream); // TBitmap do FMX grava PNG
    Result := Copy(LStream.Bytes, 0, LStream.Size);
  finally
    LStream.Free;
    LTracos.Free;
    LBmp.Free;
  end;
end;

end.
