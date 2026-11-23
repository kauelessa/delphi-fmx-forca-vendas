unit Model.Produto;

interface

type
  TProduto = class
  public
    Id: Integer;           // o mesmo da API: produto só nasce no servidor
    Descricao: string;
    Preco: Currency;       // da última sincronização; a API reprecifica no envio
    Estoque: Integer;
    CodigoBarras: string;
    Ativo: Boolean;
    AtualizadoEm: string;
  end;

implementation

end.
