unit View.Mapa;

{
  Mapa com Leaflet num TWebBrowser: clientes, pedidos ou visitas com localização.
  O toque num marcador navega para forcavendas://<tipo>/<id>; a navegação é cancelada
  aqui e vira o cartão de baixo (distância, "Novo pedido", "Rota", "Abrir pedido").

  O navegador é uma janela nativa: fica fora da rolagem, ocupando a tela, e some
  enquanto a gaveta do menu está aberta (senão ficaria por cima dela no Android).
}

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, FMX.Types, FMX.Controls, FMX.Layouts,
  FMX.StdCtrls, FMX.Objects, FMX.Graphics, FMX.WebBrowser, View.Tela, View.SeletorCliente;

type
  {$SCOPEDENUMS ON}
  TCamadaMapa = (Clientes, Pedidos, Visitas);
  {$SCOPEDENUMS OFF}

  TTelaMapa = class(TTela)
  private
    FBrowser: TWebBrowser;
    FFiltros: array[TCamadaMapa] of TRectangle;
    FResumo: TLabel;
    FCartao: TRectangle;
    FCamada: TCamadaMapa;
    FCliente: TClienteEscolhido;
    FLatitude, FLongitude: Double;
    FPedidoId: Integer;
    FAoNovoPedido: TProc<TClienteEscolhido>;
    FAoAbrirPedido: TProc<Integer>;
    procedure Carregar;
    procedure MarcarFiltro;
    procedure MostrarCartao(const ATipo: string; AId: Integer);
    procedure FecharCartao;
    procedure DeveCarregar(Sender: TObject; const AURL: string; var ACancel: Boolean);
    procedure FiltroClick(Sender: TObject);
    procedure FecharClick(Sender: TObject);
    procedure NovoPedidoClick(Sender: TObject);
    procedure RotaClick(Sender: TObject);
    procedure AbrirPedidoClick(Sender: TObject);
  protected
    procedure Montar; override;
  public
    function Titulo: string; override;
    procedure Mostrar; override;
    procedure Atualizar; override;
    /// A gaveta do menu abriu/fechou: o navegador nativo some para não ficar por cima.
    procedure Encobrir(AEncoberto: Boolean);
    property AoNovoPedido: TProc<TClienteEscolhido> read FAoNovoPedido write FAoNovoPedido;
    property AoAbrirPedido: TProc<Integer> read FAoAbrirPedido write FAoAbrirPedido;
  end;

implementation

uses
  System.Generics.Collections, Infra.Plataforma, Infra.Mapa, Model.Cliente, Model.Pedido, Model.Visita,
  Model.Geo, Controller.App, View.Estilo;

const
  NOMES_CAMADA: array[TCamadaMapa] of string = ('Clientes', 'Pedidos', 'Visitas');

function TTelaMapa.Titulo: string;
begin
  Result := 'Mapa';
end;

procedure TTelaMapa.Montar;
var
  LTopo: TLayout;
  LFaixa: TFaixaIgual;
  C: TCamadaMapa;
begin
  FConteudo.Visible := False; // o mapa ocupa a tela; não há rolagem aqui

  LTopo := TLayout.Create(Self);
  LTopo.Parent := Self;
  LTopo.Align := TAlignLayout.Top;
  LTopo.Height := 76;
  LTopo.Padding.Rect := TRectF.Create(16, 10, 16, 0);
  LFaixa := TFaixaIgual.Create(LTopo);
  LFaixa.Parent := LTopo;
  LFaixa.Align := TAlignLayout.Top;
  LFaixa.Height := 38;
  for C := Low(TCamadaMapa) to High(TCamadaMapa) do
  begin
    FFiltros[C] := NovoBotao(LFaixa, NOMES_CAMADA[C], FiltroClick, TTipoBotao.Secundario);
    FFiltros[C].Tag := Ord(C);
  end;
  FResumo := NovoLabel(LTopo, '', 12, Paleta.TextoSecundario);
  FResumo.Margins.Top := 6;

  FCartao := NovoCartao(Self, 0, TAlignLayout.Bottom);
  FCartao.Margins.Rect := TRectF.Create(16, 8, 16, 12);
  FCartao.TagString := '';
  FCartao.Visible := False;

  FBrowser := TWebBrowser.Create(Self);
  FBrowser.Parent := Self;
  FBrowser.Align := TAlignLayout.Client;
  FBrowser.Margins.Rect := TRectF.Create(0, 4, 0, 0);
  // Edge (WebView2) quando o WebView2Loader.dll está junto do exe; senão o motor do IE
  FBrowser.WindowsEngine := TWindowsEngine.EdgeIfAvailable;
  FBrowser.OnShouldLoadURL := DeveCarregar;
  MarcarFiltro;
end;

procedure TTelaMapa.Mostrar;
begin
  FecharCartao;
  Carregar;
  // com a posição, o "você está aqui" entra no mapa
  App.ObterPosicao(
    procedure(APosicao: TPosicao)
    begin
      if APosicao.Valida and Visible then
        Carregar;
    end);
end;

procedure TTelaMapa.Atualizar;
begin
  Carregar;
end;

procedure TTelaMapa.Encobrir(AEncoberto: Boolean);
begin
  FBrowser.Visible := not AEncoberto;
end;

procedure TTelaMapa.MarcarFiltro;
var
  C: TCamadaMapa;
begin
  for C := Low(TCamadaMapa) to High(TCamadaMapa) do
  begin
    FFiltros[C].Stroke.Kind := TBrushKind.None;
    if C = FCamada then
    begin
      FFiltros[C].Stroke.Kind := TBrushKind.Solid;
      FFiltros[C].Stroke.Color := Paleta.Primaria;
      FFiltros[C].Stroke.Thickness := 2;
    end;
  end;
end;

procedure TTelaMapa.Carregar;
var
  LMarcadores: TList<TMarcador>;
  LClientes: TObjectList<TCliente>;
  LPedidos: TObjectList<TPedido>;
  LVisitas: TObjectList<TVisita>;
  C: TCliente;
  P: TPedido;
  V: TVisita;
  LTotal: Integer;
begin
  LMarcadores := TList<TMarcador>.Create;
  try
    case FCamada of
      TCamadaMapa.Clientes:
        begin
          LClientes := App.Clientes.ListarPorDistancia('', App.UltimaPosicao);
          try
            LTotal := LClientes.Count;
            for C in LClientes do
              if C.TemLocal then
                LMarcadores.Add(TMarcador.Criar('cliente', C.IdLocal, C.Nome,
                  DetalheCliente(C.Documento, C.Distancia), C.Latitude, C.Longitude));
          finally
            LClientes.Free;
          end;
        end;
      TCamadaMapa.Pedidos:
        begin
          LPedidos := App.Pedidos.Listar;
          try
            LTotal := LPedidos.Count;
            for P in LPedidos do
              if P.TemLocal then
                LMarcadores.Add(TMarcador.Criar('pedido', P.IdLocal, P.ClienteNome,
                  P.SituacaoTela + ' · ' + Moeda(P.ValorTotal), P.Latitude, P.Longitude));
          finally
            LPedidos.Free;
          end;
        end;
    else
      LVisitas := App.Visitas.Listar;
      try
        LTotal := LVisitas.Count;
        for V in LVisitas do
          if V.TemLocal then
            LMarcadores.Add(TMarcador.Criar('visita', V.IdLocal, V.ClienteNome, V.Motivo.Descricao, V.Latitude,
              V.Longitude));
      finally
        LVisitas.Free;
      end;
    end;
    FResumo.Text := Format('%d de %d %s com localização. Toque num ponto para ver.',
      [LMarcadores.Count, LTotal, NOMES_CAMADA[FCamada].ToLower]);
    FBrowser.LoadFromStrings(TMapa.Html(LMarcadores.ToArray, App.UltimaPosicao), TEncoding.UTF8, 'about:blank');
  finally
    LMarcadores.Free;
  end;
end;

procedure TTelaMapa.DeveCarregar(Sender: TObject; const AURL: string; var ACancel: Boolean);
var
  LTipo: string;
  LId: Integer;
begin
  if TMapa.IdDaUrl(AURL, LTipo, LId) then
  begin
    ACancel := True;
    // no Android isto chega pela thread de interface do Java: o cartão é montado na do FMX
    Depois(
      procedure
      begin
        MostrarCartao(LTipo, LId);
      end);
  end
  else if AURL.StartsWith('http', True) then
    ACancel := True; // link do crédito do mapa etc.: o mapa não sai da tela
end;

procedure TTelaMapa.FecharCartao;
begin
  Limpar(FCartao);
  FCartao.Visible := False;
end;

procedure TTelaMapa.MostrarCartao(const ATipo: string; AId: Integer);
var
  LTitulo: TLayout;
  LFechar: TLabel;
  LBotoes: TFaixaIgual;
  C: TCliente;
  P: TPedido;
  LVisitas: TObjectList<TVisita>;
  V, LAchada: TVisita;
  LDistancia: Double;
  LTextoTitulo, LLinha1, LLinha2: string;
begin
  Limpar(FCartao);
  LBotoes := nil;
  FPedidoId := 0;
  FCliente := Default(TClienteEscolhido);

  if ATipo = 'cliente' then
  begin
    C := App.Clientes.Obter(AId);
    if C = nil then
      Exit;
    try
      FCliente.IdLocal := C.IdLocal;
      FCliente.Nome := C.Nome;
      FLatitude := C.Latitude;
      FLongitude := C.Longitude;
      LTextoTitulo := C.Nome;
      LDistancia := -1;
      if App.UltimaPosicao.Valida then
        LDistancia := DistanciaKm(App.UltimaPosicao.Latitude, App.UltimaPosicao.Longitude, C.Latitude, C.Longitude);
      LLinha1 := DetalheCliente(C.Documento, LDistancia);
      LLinha2 := C.Telefone;
    finally
      C.Free;
    end;
  end
  else if ATipo = 'pedido' then
  begin
    P := App.Pedidos.Obter(AId);
    if P = nil then
      Exit;
    try
      FPedidoId := P.IdLocal;
      LTextoTitulo := P.ClienteNome;
      LLinha1 := FormatDateTime('dd/mm hh:nn', P.Data) + ' · ' + Moeda(P.ValorTotal);
      LLinha2 := P.SituacaoTela;
    finally
      P.Free;
    end;
  end
  else
  begin
    LVisitas := App.Visitas.Listar;
    try
      LAchada := nil;
      for V in LVisitas do
        if V.IdLocal = AId then
          LAchada := V;
      if LAchada = nil then
        Exit;
      LTextoTitulo := LAchada.ClienteNome;
      LLinha1 := FormatDateTime('dd/mm hh:nn', LAchada.Data) + ' · visita sem venda: ' + LAchada.Motivo.Descricao;
      LLinha2 := LAchada.Observacao;
    finally
      LVisitas.Free;
    end;
  end;

  LTitulo := TLayout.Create(FCartao);
  LTitulo.Parent := FCartao;
  NoFim(LTitulo);
  LTitulo.Align := TAlignLayout.Top;
  LTitulo.Height := 26;
  LFechar := NovoLabel(LTitulo, '✕', 18, Paleta.TextoSecundario, False, TAlignLayout.Right);
  LFechar.Width := 32;
  LFechar.TextSettings.HorzAlign := TTextAlign.Trailing;
  LFechar.HitTest := True;
  LFechar.Cursor := crHandPoint;
  LFechar.OnClick := FecharClick;
  NovoLabel(LTitulo, LTextoTitulo, 17, 0, True, TAlignLayout.Client);
  NovoLabel(FCartao, LLinha1, 13, Paleta.TextoSecundario);
  if LLinha2 <> '' then
    NovoLabel(FCartao, LLinha2, 13, Paleta.TextoSecundario);

  if (FCliente.IdLocal <> 0) or (FPedidoId <> 0) then
  begin
    LBotoes := TFaixaIgual.Create(FCartao);
    LBotoes.Parent := FCartao;
    NoFim(LBotoes);
    LBotoes.Align := TAlignLayout.Top;
    LBotoes.Height := 42;
    LBotoes.Margins.Top := 8;
  end;
  if FCliente.IdLocal <> 0 then
  begin
    NovoBotao(LBotoes, 'Novo pedido', NovoPedidoClick);
    NovoBotao(LBotoes, 'Rota', RotaClick, TTipoBotao.Secundario);
  end
  else if FPedidoId <> 0 then
    NovoBotao(LBotoes, 'Abrir pedido', AbrirPedidoClick, TTipoBotao.Secundario);

  FCartao.Visible := True;
  AjustarAoConteudo(FCartao);
end;

procedure TTelaMapa.FiltroClick(Sender: TObject);
begin
  FCamada := TCamadaMapa((Sender as TComponent).Tag);
  MarcarFiltro;
  FecharCartao;
  Carregar;
end;

procedure TTelaMapa.FecharClick(Sender: TObject);
begin
  Depois(FecharCartao);
end;

procedure TTelaMapa.NovoPedidoClick(Sender: TObject);
begin
  if Assigned(FAoNovoPedido) then
    FAoNovoPedido(FCliente);
end;

procedure TTelaMapa.RotaClick(Sender: TObject);
begin
  Plataforma.Arquivos.AbrirRota(FLatitude, FLongitude);
end;

procedure TTelaMapa.AbrirPedidoClick(Sender: TObject);
begin
  if Assigned(FAoAbrirPedido) then
    FAoAbrirPedido(FPedidoId);
end;

end.
