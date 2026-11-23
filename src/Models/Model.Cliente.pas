unit Model.Cliente;

interface

uses
  System.SysUtils, Model.Sync;

type
  TCliente = class
  public
    IdLocal: Integer;
    IdServidor: Integer;   // 0 até a API confirmar
    Uuid: string;          // só nos criados no app
    Nome: string;
    Documento: string;     // só números
    Email: string;
    Telefone: string;
    TemLocal: Boolean;
    Latitude: Double;
    Longitude: Double;
    Foto: TBytes;          // JPEG da fachada; carregada só no detalhe
    TemFoto: Boolean;
    Ativo: Boolean;
    AtualizadoEm: string;
    Situacao: TSituacaoSync;
    MotivoRecusa: string;
    LocalPendente: Boolean;
    FotoPendente: Boolean;
    Distancia: Double;     // km até a posição atual; -1 = sem posição
    constructor Create;
  end;

implementation

constructor TCliente.Create;
begin
  inherited;
  Ativo := True;
  Distancia := -1;
  Situacao := TSituacaoSync.Sincronizado;
end;

end.
