unit View.LeitorCodigo;

{
  Leitor de código de barras / QR pela câmera traseira (só Android; no Windows o
  vendedor digita o código). Cada quadro da câmera vai para o ZXing numa thread;
  o primeiro código lido fecha a tela.
}

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, FMX.Types, FMX.Controls, FMX.Forms,
  FMX.Graphics, FMX.Objects, FMX.StdCtrls, FMX.Media, FMX.Layouts, ZXing.ScanManager, ZXing.BarcodeFormat,
  ZXing.ReadResult;

type
  TfrmLeitorCodigo = class(TForm)
  private
    FImagem: TImage;
    FAviso: TLabel;
    FCamera: TCameraComponent;
    FLeitor: TScanManager;
    FLendo: Integer;
    FTerminou: Boolean;
    FCallback: TProc<string>;
    procedure QuadroPronto(Sender: TObject; const ATime: TMediaTime);
    procedure CancelarClick(Sender: TObject);
    procedure Terminar(const ACodigo: string);
    procedure Ligar;
  public
    constructor CreateLeitor(const ACallback: TProc<string>);
    destructor Destroy; override;
    class procedure Ler(const ACallback: TProc<string>);
  end;

implementation

uses
  System.Threading, System.SyncObjs
  {$IFDEF ANDROID}, System.Permissions, Infra.Plataforma.Android{$ENDIF};

constructor TfrmLeitorCodigo.CreateLeitor(const ACallback: TProc<string>);
var
  LBotao: TButton;
begin
  inherited CreateNew(nil);
  FCallback := ACallback;
  Caption := 'Ler código';
  Fill.Color := TAlphaColors.Black;
  Fill.Kind := TBrushKind.Solid;

  FImagem := TImage.Create(Self);
  FImagem.Parent := Self;
  FImagem.Align := TAlignLayout.Client;
  FImagem.WrapMode := TImageWrapMode.Fit;

  FAviso := TLabel.Create(Self);
  FAviso.Parent := Self;
  FAviso.Align := TAlignLayout.Top;
  FAviso.Height := 48;
  FAviso.TextSettings.HorzAlign := TTextAlign.Center;
  FAviso.TextSettings.FontColor := TAlphaColors.White;
  FAviso.StyledSettings := FAviso.StyledSettings - [TStyledSetting.FontColor];
  FAviso.Text := 'Aponte para o código de barras ou QR';

  LBotao := TButton.Create(Self);
  LBotao.Parent := Self;
  LBotao.Align := TAlignLayout.Bottom;
  LBotao.Height := 56;
  LBotao.Text := 'Cancelar';
  LBotao.OnClick := CancelarClick;

  // Auto: EAN-13, EAN-8, Code128 e QR (os que o spec pede) sem precisar escolher
  FLeitor := TScanManager.Create(TBarcodeFormat.Auto, nil);
  FCamera := TCameraComponent.Create(Self);
  FCamera.Kind := TCameraKind.BackCamera;
  FCamera.Quality := TVideoCaptureQuality.MediumQuality;
  FCamera.OnSampleBufferReady := QuadroPronto;
end;

destructor TfrmLeitorCodigo.Destroy;
begin
  FCamera.Active := False;
  FLeitor.Free;
  inherited;
end;

procedure TfrmLeitorCodigo.Ligar;
begin
  try
    FCamera.Active := True;
  except
    on E: Exception do
      FAviso.Text := 'Não foi possível abrir a câmera.';
  end;
end;

class procedure TfrmLeitorCodigo.Ler(const ACallback: TProc<string>);
var
  LForm: TfrmLeitorCodigo;
begin
  LForm := TfrmLeitorCodigo.CreateLeitor(ACallback);
  LForm.Show;
{$IFDEF ANDROID}
  PermissionsService.RequestPermissions(['android.permission.CAMERA'],
    procedure(const APermissoes: TClassicStringDynArray; const AResultados: TClassicPermissionStatusDynArray)
    begin
      if (Length(AResultados) > 0) and (AResultados[0] = TPermissionStatus.Granted) then
        LForm.Ligar
      else
        LForm.FAviso.Text := 'Sem permissão para usar a câmera.';
    end);
{$ELSE}
  LForm.Ligar;
{$ENDIF}
end;

procedure TfrmLeitorCodigo.QuadroPronto(Sender: TObject; const ATime: TMediaTime);
var
  LQuadro: TBitmap;
begin
  TThread.Synchronize(nil,
    procedure
    begin
      FCamera.SampleBufferToBitmap(FImagem.Bitmap, True);
    end);
  // um quadro de cada vez: o próximo só vai para o ZXing quando este terminar
  if FTerminou or (TInterlocked.CompareExchange(FLendo, 1, 0) <> 0) then
    Exit;
  LQuadro := TBitmap.Create;
  TThread.Synchronize(nil,
    procedure
    begin
      LQuadro.Assign(FImagem.Bitmap);
    end);
  TTask.Run(
    procedure
    var
      LResultado: TReadResult;
    begin
      LResultado := nil;
      try
        try
          LResultado := FLeitor.Scan(LQuadro);
          if LResultado <> nil then
          begin
            var LTexto := LResultado.Text;
            TThread.Queue(nil,
              procedure
              begin
                Terminar(LTexto);
              end);
          end;
        except
          // quadro ruim: espera o próximo
        end;
      finally
        LResultado.Free;
        LQuadro.Free;
        TInterlocked.Exchange(FLendo, 0);
      end;
    end);
end;

procedure TfrmLeitorCodigo.Terminar(const ACodigo: string);
var
  LCallback: TProc<string>;
begin
  if FTerminou then
    Exit;
  FTerminou := True;
  FCamera.Active := False;
  LCallback := FCallback;
  FCallback := nil;
  Close;
  if Assigned(LCallback) then
    LCallback(ACodigo);
  // libera depois que a fila da câmera esvaziar
  TThread.ForceQueue(nil,
    procedure
    begin
      Free;
    end, 500);
end;

procedure TfrmLeitorCodigo.CancelarClick(Sender: TObject);
begin
  Terminar('');
end;

{$IFDEF ANDROID}
initialization
  AbrirLeitorCamera :=
    procedure(ACallback: TProc<string>)
    begin
      TfrmLeitorCodigo.Ler(ACallback);
    end;
{$ENDIF}

end.
