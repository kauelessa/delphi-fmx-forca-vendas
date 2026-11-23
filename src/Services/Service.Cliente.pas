unit Service.Cliente;

interface

uses
  System.SysUtils, System.Generics.Collections, Infra.Plataforma, Model.Cliente, Repository.Cliente;

type
  TClienteService = class
  private
    FClientes: IClienteRepository;
  public
    constructor Create(AClientes: IClienteRepository);
    /// Cliente criado no aparelho: vai para a API na próxima sincronização (com o local, se houver).
    function Novo(const ANome, ADocumento, AEmail, ATelefone: string; const APosicao: TPosicao): TCliente;
    procedure UsarMinhaLocalizacao(AIdLocal: Integer; const APosicao: TPosicao);
    /// JPEG da fachada, até 500 KB (o limite da API).
    procedure GravarFoto(AIdLocal: Integer; const AJpeg: TBytes);
    /// Com posição válida, os mais perto primeiro e os sem local no fim (por nome).
    function ListarPorDistancia(const ABusca: string; const APosicao: TPosicao): TObjectList<TCliente>;
    function Obter(AIdLocal: Integer): TCliente;
  end;

implementation

uses
  System.Generics.Defaults, Model.Sync, Model.Uuid, Model.Documento, Model.Geo, Model.Excecoes;

const
  FOTO_MAXIMA = 500 * 1024;

constructor TClienteService.Create(AClientes: IClienteRepository);
begin
  inherited Create;
  FClientes := AClientes;
end;

function TClienteService.Novo(const ANome, ADocumento, AEmail, ATelefone: string;
  const APosicao: TPosicao): TCliente;
begin
  if ANome.Trim = '' then
    raise EValidacao.Create('Informe o nome do cliente.');
  if not TDocumento.Valido(ADocumento) then
    raise EValidacao.Create('CPF/CNPJ inválido.');

  Result := TCliente.Create;
  try
    Result.Uuid := NovoUuid;
    Result.Nome := ANome.Trim;
    Result.Documento := TDocumento.SoNumeros(ADocumento);
    Result.Email := AEmail.Trim;
    Result.Telefone := ATelefone.Trim;
    Result.TemLocal := APosicao.Valida;
    Result.Latitude := APosicao.Latitude;
    Result.Longitude := APosicao.Longitude;
    Result.Situacao := TSituacaoSync.Pendente;
    FClientes.Gravar(Result);
  except
    Result.Free;
    raise;
  end;
end;

procedure TClienteService.UsarMinhaLocalizacao(AIdLocal: Integer; const APosicao: TPosicao);
var
  C: TCliente;
begin
  if not APosicao.Valida then
    raise EValidacao.Create('Não foi possível obter a sua localização. Confira o GPS e a permissão.');
  C := FClientes.ObterPorIdLocal(AIdLocal);
  try
    C.TemLocal := True;
    C.Latitude := APosicao.Latitude;
    C.Longitude := APosicao.Longitude;
    // cliente ainda não enviado leva o local no próprio cadastro
    C.LocalPendente := C.IdServidor > 0;
    FClientes.Gravar(C);
  finally
    C.Free;
  end;
end;

procedure TClienteService.GravarFoto(AIdLocal: Integer; const AJpeg: TBytes);
var
  C: TCliente;
begin
  if Length(AJpeg) > FOTO_MAXIMA then
    raise EValidacao.Create('A foto ficou maior que 500 KB.');
  C := FClientes.ObterPorIdLocal(AIdLocal);
  try
    C.Foto := AJpeg;
    C.TemFoto := True;
    C.FotoPendente := True; // a foto sobe depois que o cliente existir na API
    FClientes.Gravar(C);
  finally
    C.Free;
  end;
end;

function TClienteService.ListarPorDistancia(const ABusca: string; const APosicao: TPosicao): TObjectList<TCliente>;
var
  C: TCliente;
begin
  Result := FClientes.Listar(ABusca);
  if not APosicao.Valida then
    Exit;
  for C in Result do
    if C.TemLocal then
      C.Distancia := DistanciaKm(APosicao.Latitude, APosicao.Longitude, C.Latitude, C.Longitude)
    else
      C.Distancia := -1;
  Result.Sort(TComparer<TCliente>.Construct(
    function(const A, B: TCliente): Integer
    begin
      if (A.Distancia < 0) and (B.Distancia < 0) then
        Exit(CompareText(A.Nome, B.Nome));
      if A.Distancia < 0 then
        Exit(1);
      if B.Distancia < 0 then
        Exit(-1);
      if A.Distancia < B.Distancia then
        Result := -1
      else if A.Distancia > B.Distancia then
        Result := 1
      else
        Result := 0;
    end));
end;

function TClienteService.Obter(AIdLocal: Integer): TCliente;
begin
  Result := FClientes.ObterPorIdLocal(AIdLocal);
end;

end.
