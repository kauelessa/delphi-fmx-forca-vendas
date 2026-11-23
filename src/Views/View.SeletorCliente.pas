unit View.SeletorCliente;

// Busca + lista de clientes (mais perto primeiro quando há posição). Usado no check-in de visita
// e no passo 1 do pedido. Quem usa recebe o cliente escolhido em AoEscolher.

interface

uses
  System.SysUtils, System.Classes, System.Types, System.UITypes, FMX.Types, FMX.Controls, FMX.Layouts,
  FMX.Edit, FMX.Objects;

type
  TClienteEscolhido = record
    IdLocal: Integer;
    Nome: string;
  end;

  TSeletorCliente = class(TLayout)
  private
    FBusca: TEdit;
    FLista: TLayout;
    FAoEscolher: TProc<TClienteEscolhido>;
    FAoMudarAltura: TProc;
    procedure BuscaMudou(Sender: TObject);
    procedure LinhaClick(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
    procedure Carregar;
    property AoEscolher: TProc<TClienteEscolhido> read FAoEscolher write FAoEscolher;
    /// A lista muda de tamanho com a busca: a tela que contém o seletor remede.
    property AoMudarAltura: TProc read FAoMudarAltura write FAoMudarAltura;
  end;

/// "1,2 km · 529.982.247-25" (o que houver).
function DetalheCliente(const ADocumento: string; ADistancia: Double): string;

implementation

uses
  System.Generics.Collections, Model.Cliente, Model.Documento, Model.Geo, Model.Sync, Controller.App, View.Estilo;

function DetalheCliente(const ADocumento: string; ADistancia: Double): string;
begin
  Result := TDocumento.Formatar(ADocumento);
  if ADistancia >= 0 then
    if Result = '' then
      Result := DistanciaTexto(ADistancia)
    else
      Result := DistanciaTexto(ADistancia) + ' · ' + Result;
end;

constructor TSeletorCliente.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FBusca := NovaBusca(Self, 'nome ou CPF/CNPJ', BuscaMudou);
  FLista := NovoEspaco(Self, 10);
  FLista.TagString := 'ajustar';
end;

procedure TSeletorCliente.BuscaMudou(Sender: TObject);
begin
  Carregar;
end;

procedure TSeletorCliente.Carregar;
var
  LClientes: TObjectList<TCliente>;
  C: TCliente;
  LSelo: string;
  LCor: TAlphaColor;
  I: Integer;
begin
  for I := FLista.ChildrenCount - 1 downto 0 do
    FLista.Children[I].Free;
  LClientes := App.Clientes.ListarPorDistancia(FBusca.Text, App.UltimaPosicao);
  try
    for C in LClientes do
    begin
      LSelo := '';
      LCor := Paleta.TextoSecundario;
      if C.Situacao = TSituacaoSync.Pendente then
      begin
        LSelo := 'não enviado';
        LCor := Paleta.Alerta;
      end
      else if C.Situacao = TSituacaoSync.Recusado then
      begin
        LSelo := 'recusado';
        LCor := Paleta.Erro;
      end;
      NovaLinha(FLista, C.Nome, DetalheCliente(C.Documento, C.Distancia), LSelo, LCor, C.IdLocal, LinhaClick)
        .TagString := C.Nome; // o nome vai junto para quem escolheu
    end;
    if LClientes.Count = 0 then
      NovoLabel(FLista, 'Nenhum cliente encontrado. Sincronize ou cadastre um novo.', 14, Paleta.TextoSecundario);
  finally
    LClientes.Free;
  end;
  AjustarAoConteudo(FLista);
  AjustarAoConteudo(Self);
  if Assigned(FAoMudarAltura) then
    FAoMudarAltura();
end;

procedure TSeletorCliente.LinhaClick(Sender: TObject);
var
  LEscolhido: TClienteEscolhido;
begin
  LEscolhido.IdLocal := (Sender as TControl).Tag;
  LEscolhido.Nome := (Sender as TControl).TagString;
  if Assigned(FAoEscolher) then
    FAoEscolher(LEscolhido);
end;

end.
