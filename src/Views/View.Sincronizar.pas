unit View.Sincronizar;

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, FMX.Types, FMX.Controls, FMX.Layouts,
  FMX.StdCtrls, FMX.Objects, View.Tela, Service.Sincronizacao;

type
  TTelaSincronizar = class(TTela)
  private
    FEnviar: TLabel;
    FProgresso: TLabel;
    FUltima: TLabel;
    FBotao: TRectangle;
    FRecusados: TRectangle;
    procedure SincronizarClick(Sender: TObject);
    procedure AtualizarResumo;
  protected
    procedure Montar; override;
  public
    function Titulo: string; override;
    procedure Mostrar; override;
    /// Para os outros disparos (ao entrar, ao gravar pedido): atualiza a tela se ela estiver aberta.
    procedure Sincronizou(const AResultado: TResultadoSync);
  end;

implementation

uses
  Controller.App, View.Estilo;

function TTelaSincronizar.Titulo: string;
begin
  Result := 'Sincronizar';
end;

procedure TTelaSincronizar.Montar;
var
  LCartao: TRectangle;
begin
  LCartao := NovoCartao(FCorpo);
  NovoLabel(LCartao, 'Enviar', 16, 0, True);
  FEnviar := NovoLabel(LCartao, '', 14, Paleta.TextoSecundario);
  NovoEspaco(LCartao, 6);
  NovoLabel(LCartao, 'Receber', 16, 0, True);
  NovoLabel(LCartao, 'clientes, produtos, situação dos pedidos (NF-e) e visitas', 14, Paleta.TextoSecundario);
  AjustarAoConteudo(LCartao);

  FBotao := NovoBotao(FCorpo, 'Sincronizar agora', SincronizarClick);
  FProgresso := NovoLabel(FCorpo, '', 13, Paleta.TextoSecundario);
  FUltima := NovoLabel(FCorpo, '', 13, Paleta.TextoSecundario);
  NovoEspaco(FCorpo, 8);
  FRecusados := NovoCartao(FCorpo);
end;

procedure TTelaSincronizar.AtualizarResumo;
var
  LPendentes: TContagemPendentes;
  LRecusados: TArray<string>;
  LLinha: string;
begin
  LPendentes := App.Pendentes;
  if LPendentes.Total = 0 then
    FEnviar.Text := 'Nada pendente no aparelho.'
  else
    FEnviar.Text := Format('%d pedido(s) · %d cliente(s) novo(s) · %d visita(s)',
      [LPendentes.Pedidos, LPendentes.Clientes, LPendentes.Visitas]);
  if App.UltimaSincronizacao = '' then
    FUltima.Text := 'Ainda não sincronizado neste aparelho.'
  else
    FUltima.Text := 'Última: ' + App.UltimaSincronizacao;

  Limpar(FRecusados);
  LRecusados := App.Recusados;
  FRecusados.Visible := Length(LRecusados) > 0;
  if FRecusados.Visible then
  begin
    FRecusados.Fill.Color := Paleta.AlertaClaro;
    NovoLabel(FRecusados, 'Recusados pela API', 15, Paleta.Alerta, True);
    for LLinha in LRecusados do
      NovoLabel(FRecusados, LLinha, 13);
    NovoLabel(FRecusados, 'Pedido recusado pode ser corrigido em Pedidos e enviado de novo.', 12,
      Paleta.TextoSecundario).Margins.Top := 6;
    AjustarAoConteudo(FRecusados);
  end;
  AjustarAltura;
end;

procedure TTelaSincronizar.Mostrar;
begin
  AtualizarResumo;
end;

procedure TTelaSincronizar.Sincronizou(const AResultado: TResultadoSync);
begin
  HabilitarBotao(FBotao, True);
  if AResultado.Erro <> '' then
  begin
    FProgresso.TextSettings.FontColor := Paleta.Erro;
    FProgresso.Text := AResultado.Erro;
  end
  else
  begin
    FProgresso.TextSettings.FontColor := Paleta.Sucesso;
    FProgresso.Text := Format('Pronto: %d enviados, %d recusados, %d recebidos.',
      [AResultado.Enviados, AResultado.Recusados, AResultado.Recebidos]);
  end;
  AtualizarResumo;
end;

procedure TTelaSincronizar.SincronizarClick(Sender: TObject);
begin
  HabilitarBotao(FBotao, False);
  FProgresso.TextSettings.FontColor := Paleta.TextoSecundario;
  FProgresso.Text := 'Começando...';
  AjustarAltura;
  App.SincronizarEmSegundoPlano(
    procedure(ATexto: string)
    begin
      FProgresso.Text := ATexto;
      AjustarAltura;
    end,
    procedure(AResultado: TResultadoSync)
    begin
      Sincronizou(AResultado);
    end);
end;

end.
