unit View.Produtos;

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, FMX.Types, FMX.Controls, FMX.Layouts,
  FMX.StdCtrls, FMX.Edit, FMX.Objects, View.Tela;

type
  TTelaProdutos = class(TTela)
  private
    FBusca: TEdit;
    FLista: TLayout;
    procedure BuscaMudou(Sender: TObject);
    procedure CameraClick(Sender: TObject);
    procedure Carregar;
  protected
    procedure Montar; override;
  public
    function Titulo: string; override;
    procedure Mostrar; override;
  end;

implementation

uses
  System.Generics.Collections, Infra.Plataforma, Model.Produto, Model.CodigoLido, Controller.App, View.Estilo;

function TTelaProdutos.Titulo: string;
begin
  Result := 'Produtos';
end;

procedure TTelaProdutos.Montar;
begin
  FBusca := NovaBusca(FCorpo, 'nome ou código de barras', BuscaMudou);
  // câmera só onde existe; no Windows o código é digitado na busca
  if Plataforma.LeitorCodigo.Disponivel then
    NovoBotao(FCorpo, 'Ler código pela câmera', CameraClick, TTipoBotao.Secundario);
  NovoLabel(FCorpo, 'Preço e estoque da última sincronização; a API confirma no envio do pedido.', 12,
    Paleta.TextoSecundario).Margins.Bottom := 8;
  FLista := NovoEspaco(FCorpo, 10);
  FLista.TagString := 'ajustar';
end;

procedure TTelaProdutos.Mostrar;
begin
  Carregar;
end;

procedure TTelaProdutos.BuscaMudou(Sender: TObject);
begin
  Carregar;
end;

procedure TTelaProdutos.CameraClick(Sender: TObject);
begin
  Plataforma.LeitorCodigo.Ler(
    procedure(ATexto: string)
    var
      LCodigo: TCodigoLido;
      P: TProduto;
    begin
      if ATexto = '' then
        Exit;
      LCodigo := TCodigoLido.Interpretar(ATexto);
      if not LCodigo.Valido then
      begin
        Avisar('Código não reconhecido: ' + ATexto, True);
        Exit;
      end;
      if LCodigo.ProdutoId > 0 then
      begin
        P := App.Produtos.ObterPorId(LCodigo.ProdutoId);
        try
          if P <> nil then
            FBusca.Text := P.Descricao
          else
            Avisar('Produto não encontrado. Sincronize os produtos.', True);
        finally
          P.Free;
        end;
      end
      else
        FBusca.Text := LCodigo.CodigoBarras;
      Carregar;
    end);
end;

procedure TTelaProdutos.Carregar;
var
  LProdutos: TObjectList<TProduto>;
  P: TProduto;
  LDetalhe: string;
begin
  Limpar(FLista);
  LProdutos := App.Produtos.Listar(FBusca.Text);
  try
    for P in LProdutos do
    begin
      LDetalhe := Format('%s · estoque %d', [Moeda(P.Preco), P.Estoque]);
      if P.CodigoBarras <> '' then
        LDetalhe := LDetalhe + ' · ' + P.CodigoBarras;
      if P.Estoque <= 0 then
        NovaLinha(FLista, P.Descricao, LDetalhe, 'sem estoque', Paleta.Erro, P.Id, nil)
      else
        NovaLinha(FLista, P.Descricao, LDetalhe, '', 0, P.Id, nil);
    end;
    if LProdutos.Count = 0 then
      NovoLabel(FLista, 'Nenhum produto. Sincronize para receber o catálogo.', 14, Paleta.TextoSecundario);
  finally
    LProdutos.Free;
  end;
  AjustarAoConteudo(FLista);
  AjustarAltura;
end;

end.
