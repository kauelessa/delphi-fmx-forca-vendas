unit View.PedidoNovo;

{
  Pedido em 3 passos: Cliente → Itens → Conferir. Os passos são modos da mesma tela
  (o corpo é remontado, como nas outras telas) e nada vai para o banco até "Gravar pedido".
  Também reabre um pedido pendente ou recusado para alterar (mesmo UUID).
}

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, FMX.Types, FMX.Controls, FMX.Layouts,
  FMX.StdCtrls, FMX.Edit, FMX.Objects, FMX.Graphics, Infra.Plataforma, View.Tela, View.SeletorCliente,
  Service.Pedido, Comp.Assinatura, Comp.MapaLocal;

type
  TTelaPedidoNovo = class(TTela)
  private
    FMontagem: TPedidoEmMontagem;
    FPasso: Integer;
    FSeletor: TSeletorCliente;
    FBusca: TEdit;
    FResultados: TLayout;
    FItens: TLayout;
    FTotal: TLabel;
    FContinuar: TRectangle;
    FObservacao: TEdit;
    FAssinatura: TAssinatura;
    FMapa: TMapaLocal;
    FLocal: TLabel;
    FGravar: TRectangle;
    FGravando: Boolean;
    FAoSair: TProc;
    FAoNovoCliente: TProc;
    FAoGravou: TProc<Boolean>;
    procedure Passo1;
    procedure Passo2;
    procedure Passo3;
    procedure Cabecalho(APasso: Integer);
    procedure MostrarItens;
    procedure CarregarProdutos;
    procedure MostrarLocal(const APosicao: TPosicao);
    procedure Incluir(AProdutoId: Integer; const ACodigoBarras: string = '');
    procedure GuardarAssinatura;
    procedure SairClick(Sender: TObject);
    procedure VoltarClick(Sender: TObject);
    procedure NovoClienteClick(Sender: TObject);
    procedure BuscaMudou(Sender: TObject);
    procedure CameraClick(Sender: TObject);
    procedure ProdutoClick(Sender: TObject);
    procedure MenosClick(Sender: TObject);
    procedure MaisClick(Sender: TObject);
    procedure ContinuarClick(Sender: TObject);
    procedure ObservacaoMudou(Sender: TObject);
    procedure LimparAssinaturaClick(Sender: TObject);
    procedure GravarClick(Sender: TObject);
  protected
    procedure Montar; override;
  public
    destructor Destroy; override;
    function Titulo: string; override;
    /// Pedido novo, do começo.
    procedure Mostrar; override;
    /// Sincronizou no meio da digitação: só a lista de produtos (preço/estoque) é recarregada.
    procedure Atualizar; override;
    /// Vindo do detalhe do cliente: pula o passo 1.
    procedure ComCliente(const ACliente: TClienteEscolhido);
    /// Pedido pendente ou recusado reaberto para alterar.
    procedure Editar(AIdLocal: Integer);
    property AoSair: TProc read FAoSair write FAoSair;
    property AoNovoCliente: TProc read FAoNovoCliente write FAoNovoCliente;
    /// Gravou; o parâmetro diz se o pedido ficou com a localização.
    property AoGravou: TProc<Boolean> read FAoGravou write FAoGravou;
  end;

implementation

uses
  System.Generics.Collections, Model.Produto, Model.Pedido, Model.CodigoLido,
  Model.Excecoes, Controller.App, View.Estilo;

type
  // três segmentos iguais; o TGridPanelLayout não divide por igual em tempo de execução
  TBarraPassos = class(TLayout)
  protected
    procedure Resize; override;
  end;

procedure TBarraPassos.Resize;
var
  I: Integer;
  W: Single;
begin
  inherited;
  W := (Width - 8) / 3;
  for I := 0 to ControlsCount - 1 do
    Controls[I].SetBounds(I * (W + 4), 0, W, Height);
end;

const
  NOMES_PASSO: array[1..3] of string = ('Cliente', 'Itens', 'Conferir');
  MAX_PRODUTOS = 30;

function TTelaPedidoNovo.Titulo: string;
begin
  if (FMontagem <> nil) and (FMontagem.IdLocal <> 0) then
    Result := 'Alterar pedido'
  else
    Result := 'Novo pedido';
end;

procedure TTelaPedidoNovo.Montar;
begin
  FMontagem := TPedidoEmMontagem.Create;
  Passo1;
end;

destructor TTelaPedidoNovo.Destroy;
begin
  FMontagem.Free;
  inherited;
end;

procedure TTelaPedidoNovo.Mostrar;
begin
  FreeAndNil(FMontagem);
  FMontagem := TPedidoEmMontagem.Create;
  Passo1;
end;

procedure TTelaPedidoNovo.Atualizar;
begin
  if FPasso = 2 then
    CarregarProdutos;
end;

procedure TTelaPedidoNovo.ComCliente(const ACliente: TClienteEscolhido);
begin
  FMontagem.ClienteIdLocal := ACliente.IdLocal;
  FMontagem.ClienteNome := ACliente.Nome;
  Passo2;
end;

procedure TTelaPedidoNovo.Editar(AIdLocal: Integer);
var
  LMontagem: TPedidoEmMontagem;
begin
  try
    LMontagem := App.Pedidos.Reabrir(AIdLocal);
  except
    on E: EValidacao do
    begin
      Avisar(E.Message, True);
      Exit;
    end;
  end;
  FMontagem.Free;
  FMontagem := LMontagem;
  Passo2;
end;

procedure TTelaPedidoNovo.Cabecalho(APasso: Integer);
var
  LBarras: TBarraPassos;
  I: Integer;
  LBarra: TRectangle;
begin
  NovoLabel(FCorpo, Format('Passo %d de 3 · %s', [APasso, NOMES_PASSO[APasso]]), 13, Paleta.Primaria, True);
  LBarras := TBarraPassos.Create(Self);
  LBarras.Parent := FCorpo;
  NoFim(LBarras);
  LBarras.Align := TAlignLayout.Top;
  LBarras.Height := 5;
  LBarras.Margins.Rect := TRectF.Create(0, 2, 0, 12);
  for I := 1 to 3 do
  begin
    LBarra := TRectangle.Create(LBarras);
    LBarra.Parent := LBarras;
    LBarra.Stroke.Kind := TBrushKind.None;
    LBarra.XRadius := 2;
    LBarra.YRadius := 2;
    if I <= APasso then
      LBarra.Fill.Color := Paleta.Primaria
    else
      LBarra.Fill.Color := Paleta.Borda;
  end;
end;

{ Passo 1: cliente }

procedure TTelaPedidoNovo.Passo1;
begin
  FPasso := 1;
  FSeletor := nil;
  Limpar(FCorpo);
  NovoVoltar(FCorpo, SairClick, '← Pedidos');
  Cabecalho(1);
  NovoBotao(FCorpo, '+ Novo cliente', NovoClienteClick, TTipoBotao.Secundario);
  FSeletor := TSeletorCliente.Create(Self);
  FSeletor.Parent := FCorpo;
  NoFim(FSeletor);
  FSeletor.Align := TAlignLayout.Top;
  FSeletor.TagString := 'ajustar';
  FSeletor.AoEscolher :=
    procedure(ACliente: TClienteEscolhido)
    begin
      FMontagem.ClienteIdLocal := ACliente.IdLocal;
      FMontagem.ClienteNome := ACliente.Nome;
      Depois(Passo2);
    end;
  FSeletor.AoMudarAltura :=
    procedure
    begin
      AjustarAltura;
    end;
  FSeletor.Carregar;
  AjustarAltura;
  // mais perto primeiro assim que o GPS responder
  App.ObterPosicao(
    procedure(APosicao: TPosicao)
    begin
      if (FPasso = 1) and (FSeletor <> nil) and APosicao.Valida then
        FSeletor.Carregar;
    end);
end;

procedure TTelaPedidoNovo.SairClick(Sender: TObject);
begin
  if Assigned(FAoSair) then
    FAoSair();
end;

procedure TTelaPedidoNovo.NovoClienteClick(Sender: TObject);
begin
  if Assigned(FAoNovoCliente) then
    FAoNovoCliente();
end;

{ Passo 2: itens }

procedure TTelaPedidoNovo.Passo2;
var
  LCartao: TRectangle;
begin
  FPasso := 2;
  FSeletor := nil;
  Limpar(FCorpo);
  NovoVoltar(FCorpo, VoltarClick, '← Cliente');
  Cabecalho(2);
  LCartao := NovoCartao(FCorpo);
  NovoLabel(LCartao, FMontagem.ClienteNome, 17, 0, True);

  FItens := NovoEspaco(FCorpo, 10);
  FItens.TagString := 'ajustar';
  FTotal := NovoLabel(FCorpo, '', 17, 0, True);
  FTotal.Margins.Bottom := 4;
  FContinuar := NovoBotao(FCorpo, 'Conferir e assinar', ContinuarClick);

  NovoLabel(FCorpo, 'Incluir produtos', 15, 0, True).Margins.Top := 12;
  FBusca := NovaBusca(FCorpo, 'nome ou código de barras', BuscaMudou);
  if Plataforma.LeitorCodigo.Disponivel then
    NovoBotao(FCorpo, 'Ler código pela câmera', CameraClick, TTipoBotao.Secundario);
  FResultados := NovoEspaco(FCorpo, 10);
  FResultados.TagString := 'ajustar';

  MostrarItens;
  CarregarProdutos;
end;

procedure TTelaPedidoNovo.MostrarItens;
var
  I: Integer;
  LItem: TPedidoItem;
  LLinha: TRectangle;
  LQtd: TLayout;
  LTextos: TLayout;
  LBotao: TRectangle;
  LNumero: TLabel;
begin
  Limpar(FItens);
  if FMontagem.Itens.Count = 0 then
    NovoLabel(FItens, 'Nenhum item ainda. Toque num produto abaixo para incluir.', 14, Paleta.TextoSecundario);
  for I := 0 to FMontagem.Itens.Count - 1 do
  begin
    LItem := FMontagem.Itens[I];
    LLinha := NovoCartao(FItens, 68);
    LLinha.TagString := ''; // altura fixa
    LLinha.Margins.Bottom := 8;

    // − quantidade +
    LQtd := TLayout.Create(LLinha);
    LQtd.Parent := LLinha;
    LQtd.Align := TAlignLayout.Right;
    LQtd.Width := 124;
    LQtd.Margins.Rect := TRectF.Create(8, 4, 0, 4);
    LBotao := NovoBotao(LQtd, '−', MenosClick, TTipoBotao.Secundario, TAlignLayout.Left);
    LBotao.Width := 38;
    LBotao.Margins.Rect := TRectF.Create(0, 0, 0, 0);
    LBotao.Tag := I;
    LBotao := NovoBotao(LQtd, '+', MaisClick, TTipoBotao.Secundario, TAlignLayout.Right);
    LBotao.Width := 38;
    LBotao.Margins.Rect := TRectF.Create(0, 0, 0, 0);
    LBotao.Tag := I;
    LNumero := NovoLabel(LQtd, IntToStr(LItem.Quantidade), 16, 0, True, TAlignLayout.Client);
    LNumero.TextSettings.HorzAlign := TTextAlign.Center;
    LNumero.TextSettings.VertAlign := TTextAlign.Center;

    LTextos := TLayout.Create(LLinha);
    LTextos.Parent := LLinha;
    LTextos.Align := TAlignLayout.Client;
    NovoLabel(LTextos, LItem.Descricao, 15, 0, True);
    NovoLabel(LTextos, Format('%d × %s = %s', [LItem.Quantidade, Moeda(LItem.PrecoUnitario), Moeda(LItem.Total)]),
      13, Paleta.TextoSecundario);
  end;
  AjustarAoConteudo(FItens);
  if FMontagem.Itens.Count = 1 then
    FTotal.Text := 'Total: ' + Moeda(FMontagem.Total) + ' · 1 item'
  else
    FTotal.Text := Format('Total: %s · %d itens', [Moeda(FMontagem.Total), FMontagem.Itens.Count]);
  HabilitarBotao(FContinuar, FMontagem.Itens.Count > 0);
  AjustarAltura;
end;

procedure TTelaPedidoNovo.CarregarProdutos;
var
  LProdutos: TObjectList<TProduto>;
  I: Integer;
  P: TProduto;
  LDetalhe: string;
begin
  Limpar(FResultados);
  LProdutos := App.Produtos.Listar(FBusca.Text);
  try
    for I := 0 to LProdutos.Count - 1 do
    begin
      if I = MAX_PRODUTOS then
      begin
        NovoLabel(FResultados, Format('Mostrando %d de %d. Refine a busca.', [MAX_PRODUTOS, LProdutos.Count]), 13,
          Paleta.TextoSecundario);
        Break;
      end;
      P := LProdutos[I];
      LDetalhe := Format('%s · estoque %d', [Moeda(P.Preco), P.Estoque]);
      // sem estoque ainda entra: o saldo é da última sincronização e a API decide
      if P.Estoque <= 0 then
        NovaLinha(FResultados, P.Descricao, LDetalhe, 'sem estoque', Paleta.Erro, P.Id, ProdutoClick)
      else
        NovaLinha(FResultados, P.Descricao, LDetalhe, '+ incluir', Paleta.Primaria, P.Id, ProdutoClick);
    end;
    if LProdutos.Count = 0 then
      NovoLabel(FResultados, 'Nenhum produto. Sincronize para receber o catálogo.', 14, Paleta.TextoSecundario);
  finally
    LProdutos.Free;
  end;
  AjustarAoConteudo(FResultados);
  AjustarAltura;
end;

procedure TTelaPedidoNovo.Incluir(AProdutoId: Integer; const ACodigoBarras: string);
var
  P: TProduto;
begin
  if AProdutoId > 0 then
    P := App.Produtos.ObterPorId(AProdutoId)
  else
    P := App.Produtos.ObterPorCodigoBarras(ACodigoBarras);
  try
    if P = nil then
    begin
      Avisar('Produto não encontrado. Sincronize os produtos.', True);
      Exit;
    end;
    FMontagem.Adicionar(P, 1);
    Avisar(P.Descricao + ' incluído.');
  finally
    P.Free;
  end;
  MostrarItens;
end;

procedure TTelaPedidoNovo.BuscaMudou(Sender: TObject);
begin
  CarregarProdutos;
end;

procedure TTelaPedidoNovo.ProdutoClick(Sender: TObject);
begin
  Incluir((Sender as TControl).Tag);
end;

procedure TTelaPedidoNovo.CameraClick(Sender: TObject);
begin
  Plataforma.LeitorCodigo.Ler(
    procedure(ATexto: string)
    var
      LCodigo: TCodigoLido;
    begin
      if (ATexto = '') or (FPasso <> 2) then
        Exit;
      LCodigo := TCodigoLido.Interpretar(ATexto);
      if LCodigo.Valido then
        Incluir(LCodigo.ProdutoId, LCodigo.CodigoBarras)
      else
        Avisar('Código não reconhecido: ' + ATexto, True);
    end);
end;

procedure TTelaPedidoNovo.MenosClick(Sender: TObject);
var
  I: Integer;
begin
  I := (Sender as TControl).Tag;
  if FMontagem.Itens[I].Quantidade > 1 then
    FMontagem.Alterar(I, FMontagem.Itens[I].Quantidade - 1)
  else
    FMontagem.Remover(I);
  Depois(MostrarItens); // o botão clicado é recriado
end;

procedure TTelaPedidoNovo.MaisClick(Sender: TObject);
var
  I: Integer;
begin
  I := (Sender as TControl).Tag;
  FMontagem.Alterar(I, FMontagem.Itens[I].Quantidade + 1);
  Depois(MostrarItens);
end;

procedure TTelaPedidoNovo.ContinuarClick(Sender: TObject);
begin
  if FMontagem.Itens.Count = 0 then
    Avisar('Inclua ao menos um item.', True)
  else
    Depois(Passo3);
end;

{ Passo 3: conferir }

procedure TTelaPedidoNovo.Passo3;
var
  LCartao: TRectangle;
  LItem: TPedidoItem;
begin
  FPasso := 3;
  FSeletor := nil;
  Limpar(FCorpo);
  NovoVoltar(FCorpo, VoltarClick, '← Itens');
  Cabecalho(3);

  LCartao := NovoCartao(FCorpo);
  NovoLabel(LCartao, FMontagem.ClienteNome, 18, 0, True).Margins.Bottom := 4;
  for LItem in FMontagem.Itens do
    NovoLabel(LCartao, Format('%d × %s — %s', [LItem.Quantidade, LItem.Descricao, Moeda(LItem.Total)]), 14);
  NovoLabel(LCartao, 'Total ' + Moeda(FMontagem.Total), 17, 0, True).Margins.Top := 6;
  NovoLabel(LCartao, 'Preço e estoque da última sincronização; a API confirma no envio.', 12,
    Paleta.TextoSecundario);

  NovoLabel(FCorpo, 'Local', 15, 0, True).Margins.Top := 4;
  FMapa := TMapaLocal.Create(Self);
  FMapa.Parent := FCorpo;
  NoFim(FMapa);
  FMapa.Align := TAlignLayout.Top;
  FLocal := NovoLabel(FCorpo, '', 12, Paleta.TextoSecundario);
  FLocal.Margins.Bottom := 6;
  if App.UltimaPosicao.Valida then
    MostrarLocal(App.UltimaPosicao)
  else
    FMapa.SemLocal('Procurando a sua localização...');
  App.ObterPosicao(
    procedure(APosicao: TPosicao)
    begin
      if FPasso = 3 then
        MostrarLocal(APosicao);
    end);

  FObservacao := NovoCampo(FCorpo, 'Observação', 'ex.: entregar pela manhã');
  FObservacao.Text := FMontagem.Observacao;
  FObservacao.OnChangeTracking := ObservacaoMudou;

  NovoLabel(FCorpo, 'Assinatura do cliente', 15, 0, True).Margins.Top := 6;
  FAssinatura := TAssinatura.Create(Self);
  FAssinatura.Parent := FCorpo;
  NoFim(FAssinatura);
  FAssinatura.Align := TAlignLayout.Top;
  FAssinatura.Height := 160;
  FAssinatura.Margins.Bottom := 2;
  NovoVoltar(FCorpo, LimparAssinaturaClick, 'Limpar assinatura').TextSettings.Font.Size := 13;
  if Length(FMontagem.Assinatura) > 0 then
    NovoLabel(FCorpo, 'Este pedido já tem assinatura; ela fica se o cliente não assinar de novo.', 12,
      Paleta.TextoSecundario);

  FGravar := NovoBotao(FCorpo, 'Gravar pedido', GravarClick);
  NovoLabel(FCorpo, 'O pedido fica no aparelho e vai para a API na sincronização.', 12, Paleta.TextoSecundario);
  AjustarAltura;
end;

procedure TTelaPedidoNovo.MostrarLocal(const APosicao: TPosicao);
begin
  if APosicao.Valida then
  begin
    FMapa.Mostrar(APosicao);
    FLocal.Text := Format('Você está aqui (precisão de ~%d m). A posição é lida de novo ao gravar.',
      [Round(APosicao.Precisao)]);
  end
  else
  begin
    FMapa.SemLocal('Sem localização agora (GPS desligado ou sem sinal).');
    FLocal.Text := 'Se continuar assim, o pedido grava sem local.';
  end;
  AjustarAltura;
end;

procedure TTelaPedidoNovo.ObservacaoMudou(Sender: TObject);
begin
  FMontagem.Observacao := FObservacao.Text;
end;

procedure TTelaPedidoNovo.LimparAssinaturaClick(Sender: TObject);
begin
  FAssinatura.Limpar;
end;

procedure TTelaPedidoNovo.GuardarAssinatura;
begin
  // voltar para os itens remonta a tela: a assinatura feita vai junto na montagem
  if (FPasso = 3) and not FAssinatura.Vazia then
    FMontagem.Assinatura := FAssinatura.ComoPng(600, 240);
end;

procedure TTelaPedidoNovo.VoltarClick(Sender: TObject);
begin
  GuardarAssinatura;
  if FPasso = 3 then
    Depois(Passo2)
  else
    Depois(Passo1);
end;

procedure TTelaPedidoNovo.GravarClick(Sender: TObject);
begin
  if FGravando then
    Exit;
  GuardarAssinatura;
  FGravando := True;
  HabilitarBotao(FGravar, False);
  Avisar('Gravando (pegando a localização)...');
  try
    App.Pedidos.Gravar(FMontagem, FMontagem.Observacao, FMontagem.Assinatura,
      procedure(APedido: TPedido)
      var
        LComLocal: Boolean;
      begin
        FGravando := False;
        LComLocal := APedido.TemLocal;
        FreeAndNil(FMontagem);
        FMontagem := TPedidoEmMontagem.Create;
        if Assigned(FAoGravou) then
          FAoGravou(LComLocal);
      end);
  except
    on E: EValidacao do
    begin
      FGravando := False;
      HabilitarBotao(FGravar, True);
      Avisar(E.Message, True);
    end;
  end;
end;

end.
