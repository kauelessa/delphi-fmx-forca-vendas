unit View.Clientes;

{
  Clientes: lista (mais perto primeiro quando há posição), detalhe e cliente novo.
  Do detalhe saem "Novo pedido", "Check-in" e "Rota"; a foto da fachada e o leitor
  da câmera só aparecem onde há câmera (Android).
}

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, FMX.Types, FMX.Controls, FMX.Layouts,
  FMX.StdCtrls, FMX.Edit, FMX.Objects, FMX.Graphics, FMX.ActnList, FMX.MediaLibrary.Actions, View.Tela,
  View.SeletorCliente;

type
  TTelaClientes = class(TTela)
  private
    FSeletor: TSeletorCliente;
    FIdLocal: Integer;
    FNome, FDocumento, FEmail, FTelefone: TEdit;
    FUsarLocal: TSwitch;
    FFoto: TTakePhotoFromCameraAction;
    FAoNovoPedido: TProc<TClienteEscolhido>;
    FAoCheckIn: TProc<TClienteEscolhido>;
    procedure ModoLista;
    procedure ModoDetalhe(AIdLocal: Integer);
    procedure ModoNovo;
    procedure Escolheu(ACliente: TClienteEscolhido);
    procedure VoltarClick(Sender: TObject);
    procedure NovoClick(Sender: TObject);
    procedure SalvarNovoClick(Sender: TObject);
    procedure UsarLocalClick(Sender: TObject);
    procedure RotaClick(Sender: TObject);
    procedure FotoClick(Sender: TObject);
    procedure FotoTirada(AImagem: TBitmap);
    procedure NovoPedidoClick(Sender: TObject);
    procedure CheckInClick(Sender: TObject);
    function Escolhido: TClienteEscolhido;
  protected
    procedure Montar; override;
  public
    function Titulo: string; override;
    procedure Mostrar; override;
    procedure Atualizar; override;
    property AoNovoPedido: TProc<TClienteEscolhido> read FAoNovoPedido write FAoNovoPedido;
    property AoCheckIn: TProc<TClienteEscolhido> read FAoCheckIn write FAoCheckIn;
  end;

implementation

uses
  System.Math, FMX.Surfaces, Infra.Async, Infra.Plataforma, Model.Cliente, Model.Documento, Model.Sync,
  Controller.App, View.Estilo
  {$IFDEF ANDROID}, System.Permissions{$ENDIF};

function TTelaClientes.Titulo: string;
begin
  Result := 'Clientes';
end;

procedure TTelaClientes.Montar;
begin
  ModoLista;
end;

procedure TTelaClientes.Atualizar;
begin
  if FSeletor <> nil then
    FSeletor.Carregar; // detalhe ou cadastro aberto: fica como está
end;

procedure TTelaClientes.Mostrar;
begin
  if FSeletor = nil then
    ModoLista;
  begin
    FSeletor.Carregar;
    // a posição chega depois: a lista é reordenada por distância
    App.ObterPosicao(
      procedure(APosicao: TPosicao)
      begin
        if (FSeletor <> nil) and APosicao.Valida then
          FSeletor.Carregar;
      end);
  end;
end;

function NovoVoltar(AParent: TFmxObject; AOnClick: TNotifyEvent): TLabel;
begin
  Result := NovoLabel(AParent, '← Voltar', 15, Paleta.Primaria, True);
  Result.HitTest := True;
  Result.Cursor := crHandPoint;
  Result.OnClick := AOnClick;
  Result.Margins.Bottom := 8;
end;

procedure TTelaClientes.ModoLista;
begin
  Limpar(FCorpo);
  NovoBotao(FCorpo, '+ Novo cliente', NovoClick, TTipoBotao.Secundario);
  FSeletor := TSeletorCliente.Create(Self);
  FSeletor.Parent := FCorpo;
  NoFim(FSeletor);
  FSeletor.Align := TAlignLayout.Top;
  FSeletor.TagString := 'ajustar';
  FSeletor.AoEscolher := Escolheu;
  FSeletor.AoMudarAltura :=
    procedure
    begin
      AjustarAltura;
    end;
  FSeletor.Carregar;
  AjustarAltura;
end;

procedure TTelaClientes.Escolheu(ACliente: TClienteEscolhido);
begin
  Depois(procedure begin ModoDetalhe(ACliente.IdLocal); end);
end;

function TTelaClientes.Escolhido: TClienteEscolhido;
var
  C: TCliente;
begin
  C := App.Clientes.Obter(FIdLocal);
  try
    Result.IdLocal := FIdLocal;
    Result.Nome := C.Nome;
  finally
    C.Free;
  end;
end;

procedure TTelaClientes.ModoDetalhe(AIdLocal: Integer);
var
  C: TCliente;
  LCartao: TRectangle;
  LImagem: TImage;
  LStream: TBytesStream;
begin
  FIdLocal := AIdLocal;
  FSeletor := nil;
  Limpar(FCorpo);
  NovoVoltar(FCorpo, VoltarClick);
  C := App.Clientes.Obter(AIdLocal);
  try
    LCartao := NovoCartao(FCorpo);
    NovoLabel(LCartao, C.Nome, 20, 0, True);
    NovoLabel(LCartao, TDocumento.Formatar(C.Documento), 14, Paleta.TextoSecundario);
    if C.Email <> '' then
      NovoLabel(LCartao, C.Email, 14);
    if C.Telefone <> '' then
      NovoLabel(LCartao, C.Telefone, 14);
    if C.TemLocal then
      NovoLabel(LCartao, Format('Local: %.5f, %.5f', [C.Latitude, C.Longitude], TFormatSettings.Invariant), 13,
        Paleta.TextoSecundario)
    else
      NovoLabel(LCartao, 'Sem localização: use "Usar minha localização" quando estiver no cliente.', 13,
        Paleta.Alerta);
    if C.Situacao = TSituacaoSync.Pendente then
      NovoLabel(LCartao, 'Cadastro ainda não enviado à API.', 13, Paleta.Alerta)
    else if C.Situacao = TSituacaoSync.Recusado then
      NovoLabel(LCartao, 'Recusado pela API: ' + C.MotivoRecusa, 13, Paleta.Erro);

    if Length(C.Foto) > 0 then
    begin
      LImagem := TImage.Create(LCartao);
      LImagem.Parent := LCartao;
      NoFim(LImagem);
      LImagem.Align := TAlignLayout.Top;
      LImagem.Height := 180;
      LImagem.Margins.Top := 8;
      LImagem.WrapMode := TImageWrapMode.Fit;
      LStream := TBytesStream.Create(C.Foto);
      try
        LImagem.Bitmap.LoadFromStream(LStream);
      finally
        LStream.Free;
      end;
    end;

    NovoBotao(FCorpo, 'Novo pedido', NovoPedidoClick);
    NovoBotao(FCorpo, 'Check-in (visita sem venda)', CheckInClick, TTipoBotao.Secundario);
    NovoBotao(FCorpo, 'Usar minha localização', UsarLocalClick, TTipoBotao.Secundario);
    if C.TemLocal then
      NovoBotao(FCorpo, 'Rota até o cliente', RotaClick, TTipoBotao.Secundario);
    if Plataforma.Arquivos.TemCamera then
      NovoBotao(FCorpo, 'Foto da fachada', FotoClick, TTipoBotao.Secundario);
  finally
    C.Free;
  end;
  AjustarAltura;
end;

procedure TTelaClientes.ModoNovo;
var
  LCartao: TRectangle;
  LLinha: TLayout;
begin
  FSeletor := nil;
  Limpar(FCorpo);
  NovoVoltar(FCorpo, VoltarClick);
  LCartao := NovoCartao(FCorpo);
  NovoLabel(LCartao, 'Novo cliente', 18, 0, True);
  FNome := NovoCampo(LCartao, 'Nome');
  FDocumento := NovoCampo(LCartao, 'CPF/CNPJ', 'só números ou com máscara');
  FDocumento.KeyboardType := TVirtualKeyboardType.NumberPad;
  FEmail := NovoCampo(LCartao, 'E-mail');
  FEmail.KeyboardType := TVirtualKeyboardType.EmailAddress;
  FTelefone := NovoCampo(LCartao, 'Telefone');
  FTelefone.KeyboardType := TVirtualKeyboardType.PhonePad;
  LLinha := NovoEspaco(LCartao, 40);
  FUsarLocal := TSwitch.Create(LLinha);
  FUsarLocal.Parent := LLinha;
  FUsarLocal.Align := TAlignLayout.Right;
  FUsarLocal.IsChecked := True;
  NovoLabel(LLinha, 'Estou no cliente: gravar a minha localização', 14, 0, False, TAlignLayout.Client)
    .TextSettings.VertAlign := TTextAlign.Center;
  NovoBotao(FCorpo, 'Salvar cliente', SalvarNovoClick);
  NovoLabel(FCorpo, 'O cadastro vai para a API na próxima sincronização.', 12, Paleta.TextoSecundario);
  AjustarAltura;
end;

procedure TTelaClientes.VoltarClick(Sender: TObject);
begin
  Depois(procedure begin ModoLista; Mostrar; end);
end;

procedure TTelaClientes.NovoClick(Sender: TObject);
begin
  Depois(ModoNovo);
end;

procedure TTelaClientes.SalvarNovoClick(Sender: TObject);
var
  LNome, LDocumento, LEmail, LTelefone: string;
  LGravar: TProc<TPosicao>;
begin
  LGravar :=
    procedure(APosicao: TPosicao)
    var
      C: TCliente;
    begin
      try
        C := App.Clientes.Novo(LNome, LDocumento, LEmail, LTelefone, APosicao);
        try
          FIdLocal := C.IdLocal;
        finally
          C.Free;
        end;
        Depois(procedure begin ModoDetalhe(FIdLocal); end);
        Avisar('Cliente gravado no aparelho.');
      except
        on E: Exception do
          Avisar(E.Message, True);
      end;
    end;

  LNome := FNome.Text;
  LDocumento := FDocumento.Text;
  LEmail := FEmail.Text;
  LTelefone := FTelefone.Text;
  if not TDocumento.Valido(LDocumento) then
  begin
    Avisar('CPF/CNPJ inválido.', True); // antes de esperar o GPS
    Exit;
  end;
  if FUsarLocal.IsChecked then
    App.ObterPosicao(LGravar)
  else
    LGravar(TPosicao.Invalida);
end;

procedure TTelaClientes.UsarLocalClick(Sender: TObject);
begin
  Avisar('Pegando a localização...');
  App.ObterPosicao(
    procedure(APosicao: TPosicao)
    begin
      try
        App.Clientes.UsarMinhaLocalizacao(FIdLocal, APosicao);
        Depois(procedure begin ModoDetalhe(FIdLocal); end);
        Avisar('Localização gravada; vai para a API na próxima sincronização.');
      except
        on E: Exception do
          Avisar(E.Message, True);
      end;
    end);
end;

procedure TTelaClientes.RotaClick(Sender: TObject);
var
  C: TCliente;
begin
  C := App.Clientes.Obter(FIdLocal);
  try
    Plataforma.Arquivos.AbrirRota(C.Latitude, C.Longitude);
  finally
    C.Free;
  end;
end;

procedure TTelaClientes.FotoClick(Sender: TObject);
begin
  if FFoto = nil then
  begin
    FFoto := TTakePhotoFromCameraAction.Create(Self);
    FFoto.Editable := False;
    FFoto.MaxWidth := 1280;
    FFoto.MaxHeight := 1280;
    FFoto.OnDidFinishTaking := FotoTirada;
  end;
{$IFDEF ANDROID}
  PermissionsService.RequestPermissions(['android.permission.CAMERA'],
    procedure(const APermissoes: TClassicStringDynArray; const AResultados: TClassicPermissionStatusDynArray)
    begin
      if (Length(AResultados) > 0) and (AResultados[0] = TPermissionStatus.Granted) then
        FFoto.ExecuteTarget(nil)
      else
        Avisar('Sem permissão para usar a câmera.', True);
    end);
{$ELSE}
  FFoto.ExecuteTarget(nil);
{$ENDIF}
end;

procedure TTelaClientes.FotoTirada(AImagem: TBitmap);
var
  LStream: TBytesStream;
  LSuperficie: TBitmapSurface;
  LParametros: TBitmapCodecSaveParams;
begin
  // JPEG qualidade 80 com no máximo 1280 px: fica bem abaixo dos 500 KB que a API aceita
  LStream := TBytesStream.Create;
  LSuperficie := TBitmapSurface.Create;
  try
    try
      LSuperficie.Assign(AImagem);
      LParametros.Quality := 80;
      if not TBitmapCodecManager.SaveToStream(LStream, LSuperficie, '.jpg', @LParametros) then
        raise Exception.Create('Não foi possível gerar a foto.');
      App.Clientes.GravarFoto(FIdLocal, Copy(LStream.Bytes, 0, LStream.Size));
      Depois(procedure begin ModoDetalhe(FIdLocal); end);
      Avisar('Foto gravada; vai para a API na próxima sincronização.');
    except
      on E: Exception do
        Avisar(E.Message, True);
    end;
  finally
    LSuperficie.Free;
    LStream.Free;
  end;
end;

procedure TTelaClientes.NovoPedidoClick(Sender: TObject);
begin
  if Assigned(FAoNovoPedido) then
    FAoNovoPedido(Escolhido);
end;

procedure TTelaClientes.CheckInClick(Sender: TObject);
begin
  if Assigned(FAoCheckIn) then
    FAoCheckIn(Escolhido);
end;

end.
