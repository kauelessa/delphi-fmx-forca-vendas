unit View.Configuracoes;

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, FMX.Types, FMX.Controls, FMX.Layouts,
  FMX.StdCtrls, FMX.Edit, FMX.Objects, FMX.Graphics, View.Tela, Infra.Tema, Service.Relatorio;

type
  TTelaConfiguracoes = class(TTela)
  private
    FUrl: TEdit;
    FMotores: array[TMotorRelatorio] of TRectangle;
    FTemas: array[TTema] of TRectangle;
    FBiometria: TSwitch;
    FAoSair: TProc;
    FAoMudarTema: TProc;
    procedure SalvarUrlClick(Sender: TObject);
    procedure MotorClick(Sender: TObject);
    procedure TemaClick(Sender: TObject);
    procedure BiometriaMudou(Sender: TObject);
    procedure SairClick(Sender: TObject);
    procedure MarcarEscolhas;
  protected
    procedure Montar; override;
  public
    function Titulo: string; override;
    procedure Mostrar; override;
    property AoSair: TProc read FAoSair write FAoSair;
    property AoMudarTema: TProc read FAoMudarTema write FAoMudarTema;
  end;

implementation

uses
  Infra.Async, Infra.Plataforma, Controller.App, View.Estilo;

const
  NOMES_TEMA: array[TTema] of string = ('Sistema', 'Claro', 'Escuro');

function TTelaConfiguracoes.Titulo: string;
begin
  Result := 'Configurações';
end;

function NovaFila(AParent: TFmxObject): TGridPanelLayout;
begin
  Result := TGridPanelLayout.Create(AParent);
  Result.Parent := AParent;
  NoFim(Result);
  Result.Align := TAlignLayout.Top;
  Result.Height := 52;
  // uma linha só: por padrão a grade vem com duas e os botões ficariam pela metade
  Result.RowCollection.BeginUpdate;
  Result.RowCollection.Clear;
  Result.RowCollection.Add.Value := 100;
  Result.RowCollection.EndUpdate;
end;

procedure TTelaConfiguracoes.Montar;
var
  LCartao: TRectangle;
  LFila: TGridPanelLayout;
  M: TMotorRelatorio;
  T: TTema;
  LLinha: TLayout;
begin
  LCartao := NovoCartao(FCorpo);
  NovoLabel(LCartao, 'Servidor', 16, 0, True);
  FUrl := NovoCampo(LCartao, 'Endereço da API', 'http://192.168.0.10:9000');
  FUrl.KeyboardType := TVirtualKeyboardType.URL;
  NovoBotao(LCartao, 'Salvar endereço', SalvarUrlClick, TTipoBotao.Secundario);
  AjustarAoConteudo(LCartao);

  LCartao := NovoCartao(FCorpo);
  NovoLabel(LCartao, 'Relatórios', 16, 0, True);
  NovoLabel(LCartao, 'Motor padrão (dá para trocar em cada relatório)', 13, Paleta.TextoSecundario);
  LFila := NovaFila(LCartao);
  LFila.ColumnCollection.BeginUpdate;
  LFila.ColumnCollection.Clear;
  for M := Low(TMotorRelatorio) to High(TMotorRelatorio) do
    LFila.ColumnCollection.Add.Value := 50;
  LFila.ColumnCollection.EndUpdate;
  for M := Low(TMotorRelatorio) to High(TMotorRelatorio) do
  begin
    FMotores[M] := NovoBotao(LFila, M.Descricao, MotorClick, TTipoBotao.Secundario, TAlignLayout.Client);
    FMotores[M].Tag := Ord(M);
    FMotores[M].Margins.Rect := TRectF.Create(2, 4, 2, 4);
  end;
  AjustarAoConteudo(LCartao);

  LCartao := NovoCartao(FCorpo);
  NovoLabel(LCartao, 'Tema', 16, 0, True);
  LFila := NovaFila(LCartao);
  LFila.ColumnCollection.BeginUpdate;
  LFila.ColumnCollection.Clear;
  for T := Low(TTema) to High(TTema) do
    LFila.ColumnCollection.Add.Value := 33.3;
  LFila.ColumnCollection.EndUpdate;
  for T := Low(TTema) to High(TTema) do
  begin
    FTemas[T] := NovoBotao(LFila, NOMES_TEMA[T], TemaClick, TTipoBotao.Secundario, TAlignLayout.Client);
    FTemas[T].Tag := Ord(T);
    FTemas[T].Margins.Rect := TRectF.Create(2, 4, 2, 4);
  end;
  AjustarAoConteudo(LCartao);

  FBiometria := nil;
  if Plataforma.Biometria.Disponivel then
  begin
    LCartao := NovoCartao(FCorpo);
    LLinha := NovoEspaco(LCartao, 40);
    FBiometria := TSwitch.Create(LLinha);
    FBiometria.Parent := LLinha;
    FBiometria.Align := TAlignLayout.Right;
    NovoLabel(LLinha, 'Entrar com biometria', 15, 0, False, TAlignLayout.Client).TextSettings.VertAlign :=
      TTextAlign.Center;
    AjustarAoConteudo(LCartao);
  end;

  NovoEspaco(FCorpo, 8);
  NovoBotao(FCorpo, 'Sair', SairClick, TTipoBotao.Perigo);
  NovoLabel(FCorpo, 'Sair encerra a sessão e apaga os dados do vendedor neste aparelho.', 12,
    Paleta.TextoSecundario).TextSettings.HorzAlign := TTextAlign.Center;
end;

procedure TTelaConfiguracoes.MarcarEscolhas;
var
  M: TMotorRelatorio;
  T: TTema;
begin
  for M := Low(TMotorRelatorio) to High(TMotorRelatorio) do
    FMotores[M].Stroke.Kind := TBrushKind.None;
  FMotores[App.MotorPadrao].Stroke.Kind := TBrushKind.Solid;
  FMotores[App.MotorPadrao].Stroke.Color := Paleta.Primaria;
  FMotores[App.MotorPadrao].Stroke.Thickness := 2;
  for T := Low(TTema) to High(TTema) do
    FTemas[T].Stroke.Kind := TBrushKind.None;
  FTemas[App.Tema].Stroke.Kind := TBrushKind.Solid;
  FTemas[App.Tema].Stroke.Color := Paleta.Primaria;
  FTemas[App.Tema].Stroke.Thickness := 2;
end;

procedure TTelaConfiguracoes.Mostrar;
begin
  FUrl.Text := App.UrlApi;
  if FBiometria <> nil then
  begin
    FBiometria.OnSwitch := nil;
    FBiometria.IsChecked := App.Auth.BiometriaLigada;
    FBiometria.OnSwitch := BiometriaMudou;
  end;
  MarcarEscolhas;
end;

procedure TTelaConfiguracoes.SalvarUrlClick(Sender: TObject);
begin
  try
    App.DefinirUrlApi(FUrl.Text);
    Avisar('Endereço salvo.');
  except
    on E: Exception do
      Avisar(E.Message, True);
  end;
end;

procedure TTelaConfiguracoes.MotorClick(Sender: TObject);
begin
  App.DefinirMotorPadrao(TMotorRelatorio((Sender as TComponent).Tag));
  MarcarEscolhas;
end;

procedure TTelaConfiguracoes.TemaClick(Sender: TObject);
begin
  App.DefinirTema(TTema((Sender as TComponent).Tag));
  if Assigned(FAoMudarTema) then
    FAoMudarTema(); // o principal remonta as telas com a paleta nova
end;

procedure TTelaConfiguracoes.BiometriaMudou(Sender: TObject);
begin
  try
    App.Auth.LigarBiometria(FBiometria.IsChecked);
  except
    on E: Exception do
    begin
      FBiometria.OnSwitch := nil;
      FBiometria.IsChecked := False;
      FBiometria.OnSwitch := BiometriaMudou;
      Avisar(E.Message, True);
    end;
  end;
end;

procedure TTelaConfiguracoes.SairClick(Sender: TObject);
var
  LPendentes: Integer;
  LPergunta: string;
begin
  LPendentes := App.Pendentes.Total;
  if LPendentes > 0 then
    LPergunta := Format('Há %d registro(s) não enviado(s). Sair apaga esses dados do aparelho. Sair mesmo assim?',
      [LPendentes])
  else
    LPergunta := 'Sair da conta neste aparelho?';
  Confirmar(LPergunta,
    procedure
    begin
      ExecutarAsync(
        procedure
        begin
          App.Auth.Sair;
        end,
        procedure
        begin
          if Assigned(FAoSair) then
            FAoSair();
        end,
        MostrarErro);
    end);
end;

end.
