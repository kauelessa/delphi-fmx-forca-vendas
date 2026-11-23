unit View.Pedidos;

// Pedidos do aparelho: lista com a situação de cada um e o detalhe. Pendente ou recusado
// abre para alterar e reenviar; faturado mostra a NF-e que o emissor informou à API.

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, FMX.Types, FMX.Controls, FMX.Layouts,
  FMX.StdCtrls, FMX.Objects, FMX.Graphics, View.Tela, Model.Pedido;

type
  TTelaPedidos = class(TTela)
  private
    FIdAberto: Integer;
    FAoNovo: TProc;
    FAoEditar: TProc<Integer>;
    procedure ModoLista;
    procedure ModoDetalhe(AIdLocal: Integer);
    procedure NovoClick(Sender: TObject);
    procedure LinhaClick(Sender: TObject);
    procedure VoltarClick(Sender: TObject);
    procedure EditarClick(Sender: TObject);
  protected
    procedure Montar; override;
  public
    function Titulo: string; override;
    procedure Mostrar; override;
    procedure Atualizar; override;
    /// Vindo do mapa: abre direto o detalhe.
    procedure AbrirDetalhe(AIdLocal: Integer);
    /// Chamado logo depois de gravar um pedido novo.
    procedure Gravado(AComLocal: Boolean);
    property AoNovo: TProc read FAoNovo write FAoNovo;
    property AoEditar: TProc<Integer> read FAoEditar write FAoEditar;
  end;

function CorDaSituacao(APedido: TPedido): TAlphaColor;

implementation

uses
  System.Generics.Collections, Model.Sync, Infra.Plataforma, Controller.App, View.Estilo, Comp.MapaLocal;

function CorDaSituacao(APedido: TPedido): TAlphaColor;
begin
  if APedido.Status = TStatusPedidoLocal.Cancelado then
    Result := Paleta.TextoSecundario
  else if APedido.NotaNumero > 0 then
    Result := Paleta.Sucesso
  else
    case APedido.Situacao of
      TSituacaoSync.Pendente: Result := Paleta.Alerta;
      TSituacaoSync.Recusado: Result := Paleta.Erro;
    else
      Result := Paleta.Primaria;
    end;
end;

function ChaveEmGrupos(const AChave: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(AChave) do
  begin
    Result := Result + AChave[I];
    if (I mod 4 = 0) and (I < Length(AChave)) then
      Result := Result + ' ';
  end;
end;

function TTelaPedidos.Titulo: string;
begin
  Result := 'Pedidos';
end;

procedure TTelaPedidos.Montar;
begin
  ModoLista;
end;

procedure TTelaPedidos.Mostrar;
begin
  ModoLista;
end;

procedure TTelaPedidos.Atualizar;
begin
  // a sincronização muda a situação: recarrega o que estiver aberto
  if FIdAberto = 0 then
    ModoLista
  else
    ModoDetalhe(FIdAberto);
end;

procedure TTelaPedidos.AbrirDetalhe(AIdLocal: Integer);
begin
  ModoDetalhe(AIdLocal);
end;

procedure TTelaPedidos.Gravado(AComLocal: Boolean);
begin
  if AComLocal then
    Avisar('Pedido gravado no aparelho, com a localização.')
  else
    Avisar('Pedido gravado no aparelho, sem localização (GPS não respondeu).');
end;

procedure TTelaPedidos.ModoLista;
var
  LPedidos: TObjectList<TPedido>;
  P: TPedido;
  LValor: Currency;
begin
  FIdAberto := 0;
  Limpar(FCorpo);
  NovoBotao(FCorpo, '+ Novo pedido', NovoClick);
  LPedidos := App.Pedidos.Listar;
  try
    for P in LPedidos do
    begin
      LValor := P.ValorTotal;
      if P.ValorConfirmado <> 0 then
        LValor := P.ValorConfirmado;
      NovaLinha(FCorpo, P.ClienteNome, FormatDateTime('dd/mm hh:nn', P.Data) + ' · ' + Moeda(LValor),
        P.SituacaoTela, CorDaSituacao(P), P.IdLocal, LinhaClick);
    end;
    if LPedidos.Count = 0 then
      NovoLabel(FCorpo, 'Nenhum pedido ainda. Toque em "+ Novo pedido" ou abra um cliente.', 14,
        Paleta.TextoSecundario);
  finally
    LPedidos.Free;
  end;
  AjustarAltura;
end;

procedure TTelaPedidos.ModoDetalhe(AIdLocal: Integer);
var
  P: TPedido;
  LCartao, LMoldura: TRectangle;
  LItem: TPedidoItem;
  LMapa: TMapaLocal;
  LImagem: TImage;
  LStream: TBytesStream;
  LBotao: TRectangle;
begin
  P := App.Pedidos.Obter(AIdLocal);
  if P = nil then
  begin
    ModoLista;
    Exit;
  end;
  FIdAberto := AIdLocal;
  Limpar(FCorpo);
  try
    NovoVoltar(FCorpo, VoltarClick);

    LCartao := NovoCartao(FCorpo);
    NovoLabel(LCartao, P.ClienteNome, 18, 0, True);
    NovoLabel(LCartao, FormatDateTime('dd/mm/yyyy hh:nn', P.Data), 13, Paleta.TextoSecundario);
    NovoLabel(LCartao, P.SituacaoTela, 15, CorDaSituacao(P), True).Margins.Top := 4;
    if (P.Situacao = TSituacaoSync.Recusado) and (P.MotivoRecusa <> '') then
      NovoLabel(LCartao, 'Motivo: ' + P.MotivoRecusa, 13, Paleta.Erro);
    if P.Situacao = TSituacaoSync.Pendente then
      NovoLabel(LCartao, 'Ainda não foi para a API. Vai na próxima sincronização.', 13, Paleta.TextoSecundario);
    if P.NotaNumero > 0 then
    begin
      NovoLabel(LCartao, Format('NF-e %d, série %d', [P.NotaNumero, P.NotaSerie]), 14);
      NovoLabel(LCartao, ChaveEmGrupos(P.NotaChave), 12, Paleta.TextoSecundario);
    end;

    LCartao := NovoCartao(FCorpo);
    NovoLabel(LCartao, 'Itens', 15, 0, True).Margins.Bottom := 2;
    for LItem in P.Itens do
      NovoLabel(LCartao, Format('%d × %s — %s', [LItem.Quantidade, LItem.Descricao, Moeda(LItem.Total)]), 14);
    NovoLabel(LCartao, 'Total ' + Moeda(P.ValorTotal), 17, 0, True).Margins.Top := 6;
    if (P.ValorConfirmado <> 0) and (P.ValorConfirmado <> P.ValorTotal) then
      NovoLabel(LCartao, 'Preço confirmado pela API: ' + Moeda(P.ValorConfirmado), 14, Paleta.Alerta, True);
    if P.Observacao <> '' then
      NovoLabel(LCartao, 'Obs.: ' + P.Observacao, 13, Paleta.TextoSecundario).Margins.Top := 4;

    if P.TemLocal then
    begin
      NovoLabel(FCorpo, 'Onde o pedido foi feito', 15, 0, True);
      LMapa := TMapaLocal.Create(Self);
      LMapa.Parent := FCorpo;
      NoFim(LMapa);
      LMapa.Align := TAlignLayout.Top;
      LMapa.Mostrar(TPosicao.Em(P.Latitude, P.Longitude, P.Precisao));
    end
    else
      NovoLabel(FCorpo, 'Pedido gravado sem localização.', 13, Paleta.TextoSecundario).Margins.Bottom := 8;

    if Length(P.Assinatura) > 0 then
    begin
      NovoLabel(FCorpo, 'Assinatura do cliente', 15, 0, True);
      LMoldura := NovoCartao(FCorpo, 130);
      LMoldura.TagString := '';
      LMoldura.Fill.Color := TAlphaColors.White;
      LImagem := TImage.Create(LMoldura);
      LImagem.Parent := LMoldura;
      LImagem.Align := TAlignLayout.Client;
      LImagem.WrapMode := TImageWrapMode.Fit;
      LStream := TBytesStream.Create(P.Assinatura);
      try
        LImagem.Bitmap.LoadFromStream(LStream);
      finally
        LStream.Free;
      end;
    end;

    if (P.Status <> TStatusPedidoLocal.Cancelado) and
      (P.Situacao in [TSituacaoSync.Pendente, TSituacaoSync.Recusado]) then
    begin
      LBotao := NovoBotao(FCorpo, 'Alterar pedido', EditarClick, TTipoBotao.Secundario);
      LBotao.Tag := P.IdLocal;
    end;
  finally
    P.Free;
  end;
  AjustarAltura;
end;

procedure TTelaPedidos.NovoClick(Sender: TObject);
begin
  if Assigned(FAoNovo) then
    FAoNovo();
end;

procedure TTelaPedidos.LinhaClick(Sender: TObject);
var
  LId: Integer;
begin
  LId := (Sender as TControl).Tag;
  Depois(procedure begin ModoDetalhe(LId); end);
end;

procedure TTelaPedidos.VoltarClick(Sender: TObject);
begin
  Depois(ModoLista);
end;

procedure TTelaPedidos.EditarClick(Sender: TObject);
var
  LId: Integer;
begin
  LId := (Sender as TControl).Tag;
  if Assigned(FAoEditar) then
    FAoEditar(LId);
end;

end.
