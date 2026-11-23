unit View.Visitas;

// Check-in de visita sem venda (cliente, motivo, observação, local automático) e a lista das visitas.

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, FMX.Types, FMX.Controls, FMX.Layouts,
  FMX.StdCtrls, FMX.Edit, FMX.Objects, FMX.Graphics, View.Tela, View.SeletorCliente, Model.Visita;

type
  TTelaVisitas = class(TTela)
  private
    FCliente: TClienteEscolhido;
    FMotivo: TMotivoVisita;
    FMotivos: array[TMotivoVisita] of TRectangle;
    FObservacao: TEdit;
    FSeletor: TSeletorCliente;
    FGravando: Boolean;
    procedure ModoLista;
    procedure ModoCheckIn;
    procedure NovoClick(Sender: TObject);
    procedure VoltarClick(Sender: TObject);
    procedure MotivoClick(Sender: TObject);
    procedure TrocarClienteClick(Sender: TObject);
    procedure RegistrarClick(Sender: TObject);
    procedure MarcarMotivo;
  protected
    procedure Montar; override;
  public
    function Titulo: string; override;
    procedure Mostrar; override;
    procedure Atualizar; override;
    /// Vindo do detalhe do cliente: abre o check-in já com ele escolhido.
    procedure IniciarCheckIn(const ACliente: TClienteEscolhido);
  end;

implementation

uses
  System.Generics.Collections, Model.Sync, Controller.App, View.Estilo;

function TTelaVisitas.Titulo: string;
begin
  Result := 'Visitas';
end;

procedure TTelaVisitas.Montar;
begin
  ModoLista;
end;

procedure TTelaVisitas.Mostrar;
begin
  ModoLista;
end;

procedure TTelaVisitas.Atualizar;
begin
  // no meio de um check-in a tela fica como está
  if (FSeletor = nil) and (FCliente.IdLocal = 0) then
    ModoLista;
end;

procedure TTelaVisitas.ModoLista;
var
  LVisitas: TObjectList<TVisita>;
  V: TVisita;
  LSelo: string;
  LCor: TAlphaColor;
begin
  FSeletor := nil;
  Limpar(FCorpo);
  NovoBotao(FCorpo, '+ Check-in de visita', NovoClick);
  LVisitas := App.Visitas.Listar;
  try
    for V in LVisitas do
    begin
      case V.Situacao of
        TSituacaoSync.Pendente: begin LSelo := 'não enviada'; LCor := Paleta.Alerta; end;
        TSituacaoSync.Recusado: begin LSelo := 'recusada'; LCor := Paleta.Erro; end;
      else
        LSelo := 'enviada';
        LCor := Paleta.Sucesso;
      end;
      NovaLinha(FCorpo, V.ClienteNome, FormatDateTime('dd/mm hh:nn', V.Data) + ' · ' + V.Motivo.Descricao,
        LSelo, LCor, V.IdLocal, nil);
    end;
    if LVisitas.Count = 0 then
      NovoLabel(FCorpo, 'Nenhuma visita registrada. Use o check-in quando visitar um cliente sem vender.', 14,
        Paleta.TextoSecundario);
  finally
    LVisitas.Free;
  end;
  AjustarAltura;
end;

procedure TTelaVisitas.IniciarCheckIn(const ACliente: TClienteEscolhido);
begin
  FCliente := ACliente;
  Depois(ModoCheckIn);
end;

procedure TTelaVisitas.ModoCheckIn;
var
  LCartao: TRectangle;
  M: TMotivoVisita;
  LLink: TLabel;
begin
  Limpar(FCorpo);
  FSeletor := nil;
  LLink := NovoLabel(FCorpo, '← Voltar', 15, Paleta.Primaria, True);
  LLink.HitTest := True;
  LLink.OnClick := VoltarClick;
  LLink.Margins.Bottom := 8;

  if FCliente.IdLocal = 0 then
  begin
    NovoLabel(FCorpo, 'Qual cliente você visitou?', 16, 0, True).Margins.Bottom := 6;
    FSeletor := TSeletorCliente.Create(Self);
    FSeletor.Parent := FCorpo;
    NoFim(FSeletor);
    FSeletor.Align := TAlignLayout.Top;
    FSeletor.TagString := 'ajustar';
    FSeletor.AoEscolher :=
      procedure(ACliente: TClienteEscolhido)
      begin
        FCliente := ACliente;
        Depois(ModoCheckIn);
      end;
    FSeletor.AoMudarAltura :=
      procedure
      begin
        AjustarAltura;
      end;
    FSeletor.Carregar;
    AjustarAltura;
    Exit;
  end;

  LCartao := NovoCartao(FCorpo);
  NovoLabel(LCartao, FCliente.Nome, 18, 0, True);
  LLink := NovoLabel(LCartao, 'trocar cliente', 13, Paleta.Primaria);
  LLink.HitTest := True;
  LLink.OnClick := TrocarClienteClick;
  NovoLabel(FCorpo, 'Motivo', 15, 0, True).Margins.Top := 4;
  for M := Low(TMotivoVisita) to High(TMotivoVisita) do
  begin
    FMotivos[M] := NovoBotao(FCorpo, M.Descricao, MotivoClick, TTipoBotao.Secundario);
    FMotivos[M].Tag := Ord(M);
  end;
  FObservacao := NovoCampo(FCorpo, 'Observação', 'ex.: volta na sexta');
  NovoBotao(FCorpo, 'Registrar visita', RegistrarClick);
  NovoLabel(FCorpo, 'A localização é gravada sozinha; sem GPS a visita grava sem local.', 12,
    Paleta.TextoSecundario);
  MarcarMotivo;
  AjustarAltura;
end;

procedure TTelaVisitas.MarcarMotivo;
var
  M: TMotivoVisita;
begin
  for M := Low(TMotivoVisita) to High(TMotivoVisita) do
  begin
    FMotivos[M].Stroke.Kind := TBrushKind.None;
    if M = FMotivo then
    begin
      FMotivos[M].Stroke.Kind := TBrushKind.Solid;
      FMotivos[M].Stroke.Color := Paleta.Primaria;
      FMotivos[M].Stroke.Thickness := 2;
    end;
  end;
end;

procedure TTelaVisitas.NovoClick(Sender: TObject);
begin
  FCliente := Default(TClienteEscolhido);
  FMotivo := TMotivoVisita.Ausente;
  Depois(ModoCheckIn);
end;

procedure TTelaVisitas.VoltarClick(Sender: TObject);
begin
  Depois(ModoLista);
end;

procedure TTelaVisitas.MotivoClick(Sender: TObject);
begin
  FMotivo := TMotivoVisita((Sender as TComponent).Tag);
  MarcarMotivo;
end;

procedure TTelaVisitas.TrocarClienteClick(Sender: TObject);
begin
  FCliente := Default(TClienteEscolhido);
  Depois(ModoCheckIn);
end;

procedure TTelaVisitas.RegistrarClick(Sender: TObject);
begin
  if FGravando then
    Exit;
  FGravando := True;
  Avisar('Registrando (pegando a localização)...');
  App.Visitas.CheckIn(FCliente.IdLocal, FMotivo, FObservacao.Text,
    procedure(AVisita: TVisita)
    begin
      FGravando := False;
      FCliente := Default(TClienteEscolhido);
      if AVisita.TemLocal then
        Avisar('Visita registrada com a localização.')
      else
        Avisar('Visita registrada sem localização (GPS não respondeu).');
      Depois(ModoLista);
    end);
end;

end.
