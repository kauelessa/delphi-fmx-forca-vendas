unit View.Inicio;

// Início: vendas de hoje, gráfico dos últimos 7 dias (TeeChart) e os avisos que pedem ação.

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, FMX.Types, FMX.Controls, FMX.Layouts,
  FMX.StdCtrls, FMX.Objects, FMX.Graphics, FMXTee.Engine, FMXTee.Procs, FMXTee.Chart, FMXTee.Series, View.Tela;

type
  TTelaInicio = class(TTela)
  private
    FAoNovoPedido: TProc;
    FAoSincronizar: TProc;
    procedure Carregar;
    procedure NovoPedidoClick(Sender: TObject);
    procedure SincronizarClick(Sender: TObject);
    function NovoGrafico(AParent: TFmxObject): TChart;
  protected
    procedure Montar; override;
  public
    function Titulo: string; override;
    procedure Mostrar; override;
    property AoNovoPedido: TProc read FAoNovoPedido write FAoNovoPedido;
    /// Abre a tela Sincronizar e já sincroniza (pendentes e recusados são resolvidos lá).
    property AoSincronizar: TProc read FAoSincronizar write FAoSincronizar;
  end;

implementation

uses
  Model.Pedido, Service.Inicio, Controller.App, View.Estilo;

var
  GFormatoBr: TFormatSettings;

function TTelaInicio.Titulo: string;
begin
  Result := 'Início';
end;

procedure TTelaInicio.Montar;
begin
  Carregar;
end;

procedure TTelaInicio.Mostrar;
begin
  Carregar;
end;

function TTelaInicio.NovoGrafico(AParent: TFmxObject): TChart;
begin
  Result := TChart.Create(Self);
  Result.Parent := AParent;
  NoFim(Result);
  Result.Align := TAlignLayout.Top;
  Result.Height := 200;
  Result.HitTest := False; // dentro da rolagem: o dedo rola a tela, não o gráfico
  Result.View3D := False;
  Result.Legend.Visible := False;
  Result.Title.Visible := False;
  Result.Color := Paleta.Cartao;
  Result.Gradient.Visible := False;
  Result.Border.Visible := False;
  Result.Walls.Back.Visible := False;
  Result.Walls.Back.Transparent := True;
  Result.BevelOuter := TPanelBevel.bvNone;
  Result.LeftAxis.LabelsFont.Color := Paleta.TextoSecundario;
  Result.LeftAxis.Grid.Color := Paleta.Borda;
  Result.LeftAxis.Axis.Visible := False;
  Result.LeftAxis.AxisValuesFormat := '#,##0';
  Result.LeftAxis.Ticks.Visible := False;
  Result.LeftAxis.MinorTicks.Visible := False;
  Result.BottomAxis.MinorTicks.Visible := False;
  Result.BottomAxis.LabelsFont.Color := Paleta.TextoSecundario;
  Result.BottomAxis.Grid.Visible := False;
  Result.BottomAxis.Axis.Color := Paleta.Borda;
end;

procedure TTelaInicio.Carregar;
var
  R: TResumoInicio;
  LCartao: TRectangle;
  LGrafico: TChart;
  LBarras: TBarSeries;
  LDia: TVendaDia;
  LSemana: Currency;
  LNome: string;
begin
  R := App.Inicio.Resumo;
  Limpar(FCorpo);

  LNome := '';
  if App.Auth.Usuario <> nil then
    LNome := App.Auth.Usuario.Nome.Split([' '])[0];
  NovoLabel(FCorpo, 'Olá, ' + LNome, 22, 0, True);
  NovoLabel(FCorpo, FormatDateTime('dddd, d "de" mmmm', Date, GFormatoBr), 13, Paleta.TextoSecundario)
    .Margins.Bottom := 10;
  NovoBotao(FCorpo, '+ Novo pedido', NovoPedidoClick);

  LCartao := NovoCartao(FCorpo);
  NovoLabel(LCartao, 'Vendas de hoje', 13, Paleta.TextoSecundario);
  NovoLabel(LCartao, Moeda(R.ValorHoje), 26, 0, True);
  if R.QuantidadeHoje = 1 then
    NovoLabel(LCartao, '1 pedido', 13, Paleta.TextoSecundario)
  else
    NovoLabel(LCartao, Format('%d pedidos', [R.QuantidadeHoje]), 13, Paleta.TextoSecundario);

  LCartao := NovoCartao(FCorpo);
  LSemana := 0;
  for LDia in R.UltimosDias do
    LSemana := LSemana + LDia.Valor;
  NovoLabel(LCartao, 'Últimos 7 dias', 13, Paleta.TextoSecundario);
  NovoLabel(LCartao, Moeda(LSemana), 18, 0, True).Margins.Bottom := 4;
  LGrafico := NovoGrafico(LCartao);
  LBarras := TBarSeries.Create(LGrafico);
  LBarras.ParentChart := LGrafico;
  LBarras.Marks.Visible := False;
  LBarras.Color := Paleta.Primaria;
  LBarras.BarPen.Visible := False;
  LBarras.BarWidthPercent := 60;
  for LDia in R.UltimosDias do
    LBarras.Add(LDia.Valor, FormatDateTime('dd/mm', LDia.Dia));

  LCartao := NovoCartao(FCorpo);
  NovoLabel(LCartao, 'Avisos', 15, 0, True).Margins.Bottom := 4;
  if not App.Auth.Online then
    NovoLabel(LCartao, 'Você está offline: os pedidos ficam no aparelho até sincronizar.', 14, Paleta.Alerta);
  if R.Pendentes > 0 then
    NovoLabel(LCartao, Format('%d registro(s) esperando envio para a API.', [R.Pendentes]), 14, Paleta.Alerta);
  if R.Recusados > 0 then
    NovoLabel(LCartao, Format('%d pedido(s) recusado(s) pela API. O motivo está em Sincronizar.', [R.Recusados]),
      14, Paleta.Erro);
  if R.Faturados > 0 then
    NovoLabel(LCartao, Format('%d pedido(s) faturado(s) nos últimos 7 dias.', [R.Faturados]), 14, Paleta.Sucesso);
  if (R.Pendentes = 0) and (R.Recusados = 0) and (R.Faturados = 0) and App.Auth.Online then
    NovoLabel(LCartao, 'Tudo em dia.', 14, Paleta.TextoSecundario);
  if (R.Pendentes > 0) or (R.Recusados > 0) then
    NovoBotao(FCorpo, 'Sincronizar agora', SincronizarClick, TTipoBotao.Secundario);

  AjustarAltura;
end;

procedure TTelaInicio.NovoPedidoClick(Sender: TObject);
begin
  if Assigned(FAoNovoPedido) then
    FAoNovoPedido();
end;

procedure TTelaInicio.SincronizarClick(Sender: TObject);
begin
  if Assigned(FAoSincronizar) then
    FAoSincronizar();
end;

initialization
  GFormatoBr := TFormatSettings.Create('pt-BR');

end.
