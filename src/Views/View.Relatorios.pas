unit View.Relatorios;

// Relatórios em PDF gerados na API, com Fortes Report ou FastReport (o vendedor escolhe;
// o padrão vem das Configurações). O PDF fica no cache do app e abre no leitor do aparelho.

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, FMX.Types, FMX.Controls, FMX.Layouts,
  FMX.StdCtrls, FMX.Objects, FMX.Graphics, FMX.DateTimeCtrls, View.Tela, Service.Relatorio;

type
  TTelaRelatorios = class(TTela)
  private
    FTipo: TTipoRelatorio;
    FMotor: TMotorRelatorio;
    FDe, FAte: TDate;
    FPedidoId: Integer; // id do pedido na API (espelho)
    FGerando: Boolean;
    FUltimoPdf: string;
    FEdDe, FEdAte: TDateEdit;
    procedure Remontar;
    function NovaData(AParent: TFmxObject; AData: TDate): TDateEdit;
    procedure Opcao(AParent: TFmxObject; const ATexto: string; ATag: Integer; AMarcada: Boolean;
      AOnClick: TNotifyEvent);
    procedure TipoClick(Sender: TObject);
    procedure MotorClick(Sender: TObject);
    procedure PeriodoClick(Sender: TObject);
    procedure DataMudou(Sender: TObject);
    procedure PedidoClick(Sender: TObject);
    procedure GerarClick(Sender: TObject);
    procedure AbrirClick(Sender: TObject);
    procedure CompartilharClick(Sender: TObject);
  protected
    procedure Montar; override;
  public
    function Titulo: string; override;
    procedure Mostrar; override;
    procedure Atualizar; override;
  end;

implementation

uses
  System.DateUtils, System.IOUtils, System.Generics.Collections, Infra.Async, Infra.Plataforma, Model.Pedido,
  Controller.App, View.Estilo;

const
  NOMES_TIPO: array[TTipoRelatorio] of string = ('Pedidos do período', 'Espelho de um pedido',
    'Vendas por produto', 'Visitas do período');
  MAX_PEDIDOS = 20;

function TTelaRelatorios.Titulo: string;
begin
  Result := 'Relatórios';
end;

procedure TTelaRelatorios.Montar;
begin
  FDe := StartOfTheMonth(Date);
  FAte := Date;
  FMotor := App.MotorPadrao;
  Remontar;
end;

procedure TTelaRelatorios.Mostrar;
begin
  if not FGerando then
  begin
    FMotor := App.MotorPadrao; // pode ter mudado nas Configurações
    Remontar;
  end;
end;

procedure TTelaRelatorios.Atualizar;
begin
  // a lista de pedidos do espelho depende da sincronização
  if not FGerando then
    Remontar;
end;

procedure TTelaRelatorios.Opcao(AParent: TFmxObject; const ATexto: string; ATag: Integer; AMarcada: Boolean;
  AOnClick: TNotifyEvent);
var
  B: TRectangle;
begin
  B := NovoBotao(AParent, ATexto, AOnClick, TTipoBotao.Secundario);
  B.Tag := ATag;
  if AMarcada then
  begin
    B.Stroke.Kind := TBrushKind.Solid;
    B.Stroke.Color := Paleta.Primaria;
    B.Stroke.Thickness := 2;
  end;
end;

function TTelaRelatorios.NovaData(AParent: TFmxObject; AData: TDate): TDateEdit;
begin
  Result := TDateEdit.Create(AParent);
  Result.Parent := AParent;
  NoFim(Result);
  Result.Align := TAlignLayout.Top;
  Result.Height := 40;
  Result.Margins.Rect := TRectF.Create(0, 2, 0, 6);
  Result.Date := AData;
  Result.OnChange := DataMudou;
  CorDoCampo(Result);
end;

procedure TTelaRelatorios.Remontar;
var
  T: TTipoRelatorio;
  M: TMotorRelatorio;
  LFaixa: TFaixaIgual;
  LPedidos: TObjectList<TPedido>;
  P: TPedido;
  LQtd: Integer;
  LLinha: TRectangle;
  LBotao: TRectangle;
begin
  Limpar(FCorpo);
  FEdDe := nil;
  FEdAte := nil;

  NovoLabel(FCorpo, 'Relatório', 15, 0, True);
  for T := Low(TTipoRelatorio) to High(TTipoRelatorio) do
    Opcao(FCorpo, NOMES_TIPO[T], Ord(T), T = FTipo, TipoClick);

  if FTipo = TTipoRelatorio.EspelhoPedido then
  begin
    NovoLabel(FCorpo, 'Pedido', 15, 0, True).Margins.Top := 10;
    NovoLabel(FCorpo, 'Só os que já foram para a API (o espelho é gerado lá).', 12, Paleta.TextoSecundario);
    LQtd := 0;
    LPedidos := App.Pedidos.Listar;
    try
      for P in LPedidos do
      begin
        if P.IdServidor = 0 then
          Continue;
        LLinha := NovaLinha(FCorpo, P.ClienteNome, Format('nº %d · %s · %s', [P.IdServidor,
          FormatDateTime('dd/mm', P.Data), Moeda(P.ValorTotal)]), P.SituacaoTela, Paleta.TextoSecundario,
          P.IdServidor, PedidoClick);
        if P.IdServidor = FPedidoId then
        begin
          LLinha.Stroke.Color := Paleta.Primaria;
          LLinha.Stroke.Thickness := 2;
        end;
        Inc(LQtd);
        if LQtd = MAX_PEDIDOS then
          Break;
      end;
    finally
      LPedidos.Free;
    end;
    if LQtd = 0 then
      NovoLabel(FCorpo, 'Nenhum pedido enviado ainda. Sincronize primeiro.', 14, Paleta.TextoSecundario);
  end
  else
  begin
    NovoLabel(FCorpo, 'Período', 15, 0, True).Margins.Top := 10;
    LFaixa := TFaixaIgual.Create(Self);
    LFaixa.Parent := FCorpo;
    NoFim(LFaixa);
    LFaixa.Align := TAlignLayout.Top;
    LFaixa.Height := 38;
    LFaixa.Margins.Rect := TRectF.Create(0, 4, 0, 8);
    NovoBotao(LFaixa, 'Hoje', PeriodoClick, TTipoBotao.Secundario).Tag := 0;
    NovoBotao(LFaixa, '7 dias', PeriodoClick, TTipoBotao.Secundario).Tag := 6;
    NovoBotao(LFaixa, '30 dias', PeriodoClick, TTipoBotao.Secundario).Tag := 29;
    NovoBotao(LFaixa, 'Este mês', PeriodoClick, TTipoBotao.Secundario).Tag := -1;

    // De e Até empilhados, em largura total: dois TDateEdit lado a lado não se dividiam bem
    NovoLabel(FCorpo, 'De', 13, Paleta.TextoSecundario);
    FEdDe := NovaData(FCorpo, FDe);
    NovoLabel(FCorpo, 'Até', 13, Paleta.TextoSecundario);
    FEdAte := NovaData(FCorpo, FAte);
  end;

  NovoLabel(FCorpo, 'Gerar com', 15, 0, True).Margins.Top := 10;
  LFaixa := TFaixaIgual.Create(Self);
  LFaixa.Parent := FCorpo;
  NoFim(LFaixa);
  LFaixa.Align := TAlignLayout.Top;
  LFaixa.Height := 42;
  LFaixa.Margins.Top := 4;
  for M := Low(TMotorRelatorio) to High(TMotorRelatorio) do
    Opcao(LFaixa, M.Descricao, Ord(M), M = FMotor, MotorClick);
  NovoLabel(FCorpo, 'O padrão vem das Configurações. O PDF é gerado na API: precisa de conexão.', 12,
    Paleta.TextoSecundario).Margins.Top := 6;

  LBotao := NovoBotao(FCorpo, 'Gerar PDF', GerarClick);
  LBotao.Margins.Top := 10;
  if FGerando then
  begin
    HabilitarBotao(LBotao, False);
    NovoLabel(FCorpo, 'Gerando na API...', 13, Paleta.TextoSecundario);
  end
  else if FUltimoPdf <> '' then
  begin
    NovoLabel(FCorpo, 'Último PDF: ' + TPath.GetFileName(FUltimoPdf), 13, Paleta.Sucesso);
    NovoBotao(FCorpo, 'Abrir de novo', AbrirClick, TTipoBotao.Secundario);
    // no Windows "compartilhar" é mostrar o arquivo na pasta
    {$IFDEF ANDROID}
    NovoBotao(FCorpo, 'Compartilhar', CompartilharClick, TTipoBotao.Secundario);
    {$ELSE}
    NovoBotao(FCorpo, 'Mostrar na pasta', CompartilharClick, TTipoBotao.Secundario);
    {$ENDIF}
  end;
  AjustarAltura;
end;

procedure TTelaRelatorios.TipoClick(Sender: TObject);
begin
  FTipo := TTipoRelatorio((Sender as TComponent).Tag);
  Depois(Remontar);
end;

procedure TTelaRelatorios.MotorClick(Sender: TObject);
begin
  FMotor := TMotorRelatorio((Sender as TComponent).Tag);
  Depois(Remontar);
end;

procedure TTelaRelatorios.PeriodoClick(Sender: TObject);
var
  LDias: Integer;
begin
  LDias := (Sender as TComponent).Tag;
  FAte := Date;
  if LDias < 0 then
    FDe := StartOfTheMonth(Date)
  else
    FDe := Date - LDias;
  FEdDe.Date := FDe;
  FEdAte.Date := FAte;
end;

procedure TTelaRelatorios.DataMudou(Sender: TObject);
begin
  if FEdDe <> nil then
    FDe := FEdDe.Date;
  if FEdAte <> nil then
    FAte := FEdAte.Date;
end;

procedure TTelaRelatorios.PedidoClick(Sender: TObject);
begin
  FPedidoId := (Sender as TControl).Tag;
  Depois(Remontar);
end;

procedure TTelaRelatorios.GerarClick(Sender: TObject);
var
  LTipo: TTipoRelatorio;
  LMotor: TMotorRelatorio;
  LDe, LAte: TDate;
  LPedido: Integer;
  LArquivo: string;
begin
  if FGerando then
    Exit;
  if (FTipo = TTipoRelatorio.EspelhoPedido) and (FPedidoId = 0) then
  begin
    Avisar('Escolha o pedido.', True);
    Exit;
  end;
  if (FTipo <> TTipoRelatorio.EspelhoPedido) and (FDe > FAte) then
  begin
    Avisar('A data inicial é depois da final.', True);
    Exit;
  end;
  LTipo := FTipo;
  LMotor := FMotor;
  LDe := FDe;
  LAte := FAte;
  LPedido := FPedidoId;
  FGerando := True;
  Depois(Remontar);
  ExecutarAsync(
    procedure
    begin
      LArquivo := App.Relatorios.Gerar(LTipo, LDe, LAte, LPedido, LMotor);
    end,
    procedure
    begin
      FGerando := False;
      FUltimoPdf := LArquivo;
      Remontar;
      Plataforma.Arquivos.AbrirPdf(LArquivo);
    end,
    procedure(AErro: TErroAsync)
    begin
      FGerando := False;
      Remontar;
      Avisar(AErro.Mensagem, True);
    end);
end;

procedure TTelaRelatorios.AbrirClick(Sender: TObject);
begin
  Plataforma.Arquivos.AbrirPdf(FUltimoPdf);
end;

procedure TTelaRelatorios.CompartilharClick(Sender: TObject);
begin
  Plataforma.Arquivos.Compartilhar(FUltimoPdf);
end;

end.
