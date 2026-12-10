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
  ZXing.ReadResult, ZXing.DecodeHintType;

type
  TfrmLeitorCodigo = class(TForm)
  private
    FImagem: TImage;
    FAviso: TLabel;
    FCamera: TCameraComponent;
    FLeitor: TScanManager;
    FLendo: Integer;
    FQuadros: Integer; // quadros recebidos desde que a câmera foi ligada (0 = câmera muda)
    FTerminou: Boolean;
    FCodigoFinal: string; // o que o Terminar quer devolver; vazio quando o form é fechado de outro jeito
    FTentativa: Integer;
    // TTimer em vez de TThread.ForceQueue com atraso: o ForceQueue só roda quando alguma coisa
    // acorda a thread principal, e com a câmera muda (tela parada) isso nunca acontecia
    FTmVerificar: TTimer;
    FTmReligar: TTimer;
    FTmParar: TTimer;
    FCallback: TProc<string>;
    procedure QuadroPronto(Sender: TObject; const ATime: TMediaTime);
    procedure CancelarClick(Sender: TObject);
    procedure Terminar(const ACodigo: string);
    procedure Encerrar(const ACodigo: string);
    procedure Ligar;
    procedure VerificarTimer(Sender: TObject);
    procedure ReligarTimer(Sender: TObject);
    procedure PararTimer(Sender: TObject);
    function NovoTimer(AIntervaloMs: Integer; AEvento: TNotifyEvent): TTimer;
    procedure FecharForm(Sender: TObject; var Action: TCloseAction);
    /// Reaproveita o form e a câmera: criar e liberar a câmera a cada leitura deixava a
    /// segunda abertura com a imagem preta (o Android ainda não tinha soltado a câmera).
    procedure Abrir(const ACallback: TProc<string>);
  public
    constructor CreateLeitor(const ACallback: TProc<string>);
    destructor Destroy; override;
    class procedure Ler(const ACallback: TProc<string>);
  end;

implementation

uses
  System.Threading, System.SyncObjs, System.Generics.Collections, Model.CodigoLido
  {$IFDEF ANDROID}, System.Permissions, FMX.DialogService, Infra.Plataforma.Android{$ENDIF};

constructor TfrmLeitorCodigo.CreateLeitor(const ACallback: TProc<string>);
var
  LBotao: TButton;
  LFormatos: TList<TBarcodeFormat>;
  LDicas: TDictionary<TDecodeHintType, TObject>;
begin
  inherited CreateNew(nil);
  OnClose := FecharForm;
  FTmVerificar := NovoTimer(1500, VerificarTimer);
  FTmReligar := NovoTimer(400, ReligarTimer);
  FTmParar := NovoTimer(300, PararTimer);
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

  // só o que o catálogo usa: com todos os formatos (Auto), uma EAN desfocada era lida
  // como outro formato 1D e voltava um número errado
  LFormatos := TList<TBarcodeFormat>.Create;
  LFormatos.Add(TBarcodeFormat.EAN_13);
  LFormatos.Add(TBarcodeFormat.EAN_8);
  LFormatos.Add(TBarcodeFormat.UPC_A);
  LFormatos.Add(TBarcodeFormat.QR_CODE);
  LDicas := TDictionary<TDecodeHintType, TObject>.Create;
  LDicas.Add(TDecodeHintType.POSSIBLE_FORMATS, LFormatos); // o ScanManager libera
  FLeitor := TScanManager.Create(TBarcodeFormat.EAN_13, LDicas);
  FCamera := TCameraComponent.Create(Self);
  FCamera.Kind := TCameraKind.BackCamera;
  // a qualidade média (a padrão) deixava o código de barras pequeno demais para o ZXing
  FCamera.Quality := TVideoCaptureQuality.HighQuality;
  FCamera.FocusMode := TFocusMode.ContinuousAutoFocus;
  FCamera.OnSampleBufferReady := QuadroPronto;
end;

destructor TfrmLeitorCodigo.Destroy;
begin
  FCamera.Active := False;
  FLeitor.Free;
  inherited;
end;

var
  GLeitor: TfrmLeitorCodigo;

procedure TfrmLeitorCodigo.FecharForm(Sender: TObject; var Action: TCloseAction);
begin
  Action := TCloseAction.caHide; // o form fica para a próxima leitura
  // vale para todo jeito de fechar, inclusive o botão Voltar do Android (que antes deixava a
  // câmera ligada em segundo plano e o pedido de leitura sem resposta)
  Encerrar(FCodigoFinal);
end;

function TfrmLeitorCodigo.NovoTimer(AIntervaloMs: Integer; AEvento: TNotifyEvent): TTimer;
begin
  Result := TTimer.Create(Self);
  Result.Enabled := False;
  Result.Interval := AIntervaloMs;
  Result.OnTimer := AEvento;
end;

procedure TfrmLeitorCodigo.Abrir(const ACallback: TProc<string>);
begin
  FCallback := ACallback;
  FTerminou := False;
  FCodigoFinal := '';
  FTentativa := 0;
  FTmParar.Enabled := False; // uma parada pendente da leitura anterior não pode desligar esta
  FAviso.Text := 'Aponte para o código de barras ou QR';
  FImagem.Bitmap.SetSize(0, 0); // não mostra o último quadro da leitura anterior
  Show;
  Ligar; // direto: a primeira abertura com atraso ficava preta
end;

procedure TfrmLeitorCodigo.Ligar;
begin
  TInterlocked.Exchange(FQuadros, 0);
  try
    FCamera.Active := True;
  except
    on E: Exception do
      FAviso.Text := 'Não foi possível abrir a câmera.';
  end;
  // se em 1,5 s nenhum quadro chegar, VerificarTimer reinicia a câmera
  FTmVerificar.Enabled := False;
  FTmVerificar.Enabled := True;
end;

procedure TfrmLeitorCodigo.VerificarTimer(Sender: TObject);
begin
  FTmVerificar.Enabled := False;
  if FTerminou or (TInterlocked.CompareExchange(FQuadros, 0, 0) > 0) then
    Exit;
  // câmera ligada que não entrega imagem (abertura preta ou congelada no último quadro):
  // desliga e liga de novo. Sem quadros em andamento, parar a câmera é seguro.
  if FTentativa >= 2 then
  begin
    FAviso.Text := 'A câmera não respondeu. Toque em Cancelar e abra de novo.';
    Exit;
  end;
  Inc(FTentativa);
  try
    FCamera.Active := False;
  except
    // já estava parada
  end;
  FTmReligar.Enabled := True;
end;

procedure TfrmLeitorCodigo.ReligarTimer(Sender: TObject);
begin
  FTmReligar.Enabled := False;
  if not FTerminou then
    Ligar;
end;

procedure TfrmLeitorCodigo.PararTimer(Sender: TObject);
begin
  FTmParar.Enabled := False;
  // só desliga se ninguém reabriu o leitor nesse meio tempo
  if FTerminou then
    FCamera.Active := False;
end;

class procedure TfrmLeitorCodigo.Ler(const ACallback: TProc<string>);
{$IFDEF ANDROID}
begin
  // a permissão vem ANTES de criar o form e o TCameraComponent: o FMX levanta
  // EPermissionException se a câmera for tocada sem ela
  PermissionsService.RequestPermissions(['android.permission.CAMERA'],
    procedure(const APermissoes: TClassicStringDynArray; const AResultados: TClassicPermissionStatusDynArray)
    begin
      if (Length(AResultados) > 0) and (AResultados[0] = TPermissionStatus.Granted) then
      begin
        if GLeitor = nil then
          GLeitor := TfrmLeitorCodigo.CreateLeitor(nil);
        GLeitor.Abrir(ACallback);
      end
      else
      begin
        TDialogService.ShowMessage('Sem permissão para usar a câmera. Libere em Configurações do Android > Apps.');
        ACallback('');
      end;
    end);
end;
{$ELSE}
begin
  if GLeitor = nil then
    GLeitor := TfrmLeitorCodigo.CreateLeitor(nil);
  GLeitor.Abrir(ACallback);
end;
{$ENDIF}

procedure TfrmLeitorCodigo.QuadroPronto(Sender: TObject; const ATime: TMediaTime);
var
  LQuadro: TBitmap;
begin
  // depois do fim da leitura nenhum quadro pode esperar a thread principal: ela está
  // desligando a câmera e esperar um pelo outro travava a câmera por ~8 s
  if FTerminou then
    Exit;
  TInterlocked.Increment(FQuadros);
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
          // só vale o que o app entende (EAN com dígito verificador certo ou QR "produto:N");
          // o resto é leitura ruim: o leitor continua com o próximo quadro
          if (LResultado <> nil) and TCodigoLido.Interpretar(LResultado.Text).Valido then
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
begin
  if FTerminou then
    Exit;
  FCodigoFinal := ACodigo;
  Close; // FecharForm faz o resto
end;

procedure TfrmLeitorCodigo.Encerrar(const ACodigo: string);
var
  LCallback: TProc<string>;
begin
  if FTerminou then
    Exit;
  FTerminou := True;
  LCallback := FCallback;
  FCallback := nil;
  // a câmera é desligada depois: um quadro que já estava esperando a thread principal
  // termina agora que ela ficou livre
  FTmVerificar.Enabled := False;
  FTmParar.Enabled := True;
  if Assigned(LCallback) then
    LCallback(ACodigo);
end;

procedure TfrmLeitorCodigo.CancelarClick(Sender: TObject);
begin
  Terminar('');
end;

initialization
  {$IFDEF ANDROID}
  AbrirLeitorCamera :=
    procedure(ACallback: TProc<string>)
    begin
      TfrmLeitorCodigo.Ler(ACallback);
    end;
  {$ENDIF}

finalization
  GLeitor.Free;

end.
