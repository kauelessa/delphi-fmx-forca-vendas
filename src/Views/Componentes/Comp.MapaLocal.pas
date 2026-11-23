unit Comp.MapaLocal;

{
  Mapinha de um ponto só: baixa os tiles do OpenStreetMap em volta e desenha o marcador
  no centro. Serve dentro das telas com rolagem, onde o TWebBrowser (uma janela nativa
  por cima do FMX) não acompanha o recorte. O mapa navegável, com Leaflet, é a tela Mapa.
}

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, FMX.Types, FMX.Controls, FMX.Objects,
  FMX.Graphics, FMX.StdCtrls, Infra.Plataforma;

type
  TMapaLocal = class(TRectangle)
  private
    FImagem: TImage;
    FAviso: TLabel;
    FVida: IInterface;
    FPedido: Integer; // só o último Mostrar desenha
    procedure Compor(const ATiles: TArray<TPoint>; const ABytes: TArray<TBytes>; AEsquerda, ATopo: Integer);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Mostrar(const APosicao: TPosicao);
    /// Sem posição: o quadro fica com o aviso no lugar do mapa.
    procedure SemLocal(const ATexto: string);
  end;

implementation

uses
  System.Math, System.Net.HttpClient, Infra.Async, Infra.Mapa;

const
  ZOOM = 16;
  LARGURA = 768; // cobre a área de conteúdo no Windows; no celular a imagem é cortada no centro
  ALTURA = 240;
  TILE = 256;

type
  // o download volta depois; se a tela já liberou o mapinha, ele não mexe em nada
  TVida = class(TInterfacedObject)
  public
    Viva: Boolean;
  end;

constructor TMapaLocal.Create(AOwner: TComponent);
var
  LCredito: TLabel;
begin
  inherited Create(AOwner);
  Height := 170;
  XRadius := 10;
  YRadius := 10;
  Stroke.Kind := TBrushKind.None;
  Fill.Color := $FFE5E7EB;
  ClipChildren := True;
  Margins.Bottom := 10;
  FVida := TVida.Create;
  (FVida as TVida).Viva := True;

  FImagem := TImage.Create(Self);
  FImagem.Parent := Self;
  FImagem.Align := TAlignLayout.Contents;
  FImagem.WrapMode := TImageWrapMode.Center;
  FImagem.HitTest := False;

  FAviso := TLabel.Create(Self);
  FAviso.Parent := Self;
  FAviso.Align := TAlignLayout.Contents;
  FAviso.Margins.Rect := TRectF.Create(14, 0, 14, 0);
  FAviso.StyledSettings := [TStyledSetting.Family];
  FAviso.TextSettings.FontColor := $FF4B5563;
  FAviso.TextSettings.HorzAlign := TTextAlign.Center;
  FAviso.TextSettings.WordWrap := True;
  FAviso.HitTest := False;

  // a licença do OSM pede o crédito visível
  LCredito := TLabel.Create(Self);
  LCredito.Parent := Self;
  LCredito.Align := TAlignLayout.Bottom;
  LCredito.Height := 16;
  LCredito.Margins.Rect := TRectF.Create(0, 0, 8, 2);
  LCredito.StyledSettings := [TStyledSetting.Family];
  LCredito.TextSettings.Font.Size := 10;
  LCredito.TextSettings.FontColor := $FF374151;
  LCredito.TextSettings.HorzAlign := TTextAlign.Trailing;
  LCredito.Text := '© OpenStreetMap';
  LCredito.HitTest := False;
end;

destructor TMapaLocal.Destroy;
begin
  (FVida as TVida).Viva := False;
  inherited;
end;

procedure TMapaLocal.Mostrar(const APosicao: TPosicao);
var
  LCentro: TPointF;
  LEsquerda, LTopo, X, Y: Integer;
  LTiles: TArray<TPoint>;
  LBytes: TArray<TBytes>;
  LVida: IInterface;
  LPedido: Integer;
begin
  Inc(FPedido);
  LPedido := FPedido;
  FImagem.Bitmap.SetSize(0, 0);
  FAviso.Text := 'carregando o mapa...';
  FAviso.Visible := True;
  LCentro := TMapa.PixelGlobal(APosicao.Latitude, APosicao.Longitude, ZOOM);
  LEsquerda := Round(LCentro.X) - LARGURA div 2;
  LTopo := Round(LCentro.Y) - ALTURA div 2;
  for Y := Floor(LTopo / TILE) to Floor((LTopo + ALTURA - 1) / TILE) do
    for X := Floor(LEsquerda / TILE) to Floor((LEsquerda + LARGURA - 1) / TILE) do
      LTiles := LTiles + [Point(X, Y)];
  SetLength(LBytes, Length(LTiles));
  LVida := FVida;

  ExecutarAsync(
    procedure
    var
      LHttp: THTTPClient;
      LStream: TBytesStream;
      LResposta: IHTTPResponse;
      I: Integer;
    begin
      LHttp := THTTPClient.Create;
      try
        LHttp.UserAgent := 'ForcaVendasApp/1.0';
        LHttp.ConnectionTimeout := 5000;
        LHttp.ResponseTimeout := 8000;
        for I := 0 to High(LTiles) do
        begin
          LStream := TBytesStream.Create;
          try
            LResposta := LHttp.Get(TMapa.UrlTile(ZOOM, LTiles[I].X, LTiles[I].Y), LStream);
            if LResposta.StatusCode <> 200 then
              raise Exception.CreateFmt('tile do mapa: HTTP %d', [LResposta.StatusCode]);
            LBytes[I] := Copy(LStream.Bytes, 0, LStream.Size);
          finally
            LStream.Free;
          end;
        end;
      finally
        LHttp.Free;
      end;
    end,
    procedure
    begin
      if (LVida as TVida).Viva and (LPedido = FPedido) then
        Compor(LTiles, LBytes, LEsquerda, LTopo);
    end,
    procedure(AErro: TErroAsync)
    begin
      if (LVida as TVida).Viva and (LPedido = FPedido) then
        FAviso.Text := 'Sem internet para o mapa agora. O local fica gravado do mesmo jeito.';
    end);
end;

procedure TMapaLocal.SemLocal(const ATexto: string);
begin
  Inc(FPedido); // um download ainda em andamento não desenha mais
  FImagem.Bitmap.SetSize(0, 0);
  FAviso.Text := ATexto;
  FAviso.Visible := True;
end;

procedure TMapaLocal.Compor(const ATiles: TArray<TPoint>; const ABytes: TArray<TBytes>; AEsquerda, ATopo: Integer);
var
  LBmp, LTile: TBitmap;
  LStream: TBytesStream;
  I: Integer;
  LDestino: TRectF;
  C: TPointF;
begin
  LBmp := TBitmap.Create(LARGURA, ALTURA);
  try
    if LBmp.Canvas.BeginScene then
    try
      LBmp.Canvas.Clear($FFE5E7EB);
      for I := 0 to High(ATiles) do
      begin
        LStream := TBytesStream.Create(ABytes[I]);
        LTile := TBitmap.Create;
        try
          LTile.LoadFromStream(LStream);
          LDestino := RectF(ATiles[I].X * TILE - AEsquerda, ATiles[I].Y * TILE - ATopo, 0, 0);
          LDestino.Width := TILE;
          LDestino.Height := TILE;
          LBmp.Canvas.DrawBitmap(LTile, RectF(0, 0, LTile.Width, LTile.Height), LDestino, 1, True);
        finally
          LTile.Free;
          LStream.Free;
        end;
      end;
      // o ponto: círculo azul com borda branca
      C := PointF(LARGURA / 2, ALTURA / 2);
      LBmp.Canvas.Fill.Kind := TBrushKind.Solid;
      LBmp.Canvas.Fill.Color := $FF2563EB;
      LBmp.Canvas.FillEllipse(RectF(C.X - 10, C.Y - 10, C.X + 10, C.Y + 10), 1);
      LBmp.Canvas.Stroke.Kind := TBrushKind.Solid;
      LBmp.Canvas.Stroke.Color := TAlphaColors.White;
      LBmp.Canvas.Stroke.Thickness := 3;
      LBmp.Canvas.DrawEllipse(RectF(C.X - 10, C.Y - 10, C.X + 10, C.Y + 10), 1);
    finally
      LBmp.Canvas.EndScene;
    end;
    FImagem.Bitmap.Assign(LBmp);
    FAviso.Visible := False;
  finally
    LBmp.Free;
  end;
end;

end.
