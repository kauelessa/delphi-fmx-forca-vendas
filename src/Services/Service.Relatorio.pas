unit Service.Relatorio;

// Os relatórios são gerados na API (Fortes Report e FastReport são VCL e rodam lá, no Windows);
// o app só pede o PDF, salva na pasta de cache e abre/compartilha.

interface

uses
  System.SysUtils, Infra.ApiCliente;

type
  {$SCOPEDENUMS ON}
  TTipoRelatorio = (Pedidos, EspelhoPedido, VendasProduto, Visitas);
  TMotorRelatorio = (Fortes, FastReport);
  {$SCOPEDENUMS OFF}

  TMotorRelatorioHelper = record helper for TMotorRelatorio
    function ToApi: string;
    function Descricao: string;
    class function DeApi(const ATexto: string): TMotorRelatorio; static;
  end;

  TRelatorioService = class
  private
    FApi: IApiCliente;
    FPasta: string;
  public
    constructor Create(AApi: IApiCliente; const APastaCache: string);
    /// Devolve o caminho do PDF salvo. Espelho usa APedidoIdServidor; os outros, o período.
    function Gerar(ATipo: TTipoRelatorio; AInicio, AFim: TDate; APedidoIdServidor: Integer;
      AMotor: TMotorRelatorio): string;
  end;

implementation

uses
  System.IOUtils, Model.Excecoes;

const
  MOTORES: array[TMotorRelatorio] of string = ('fortes', 'fastreport');

function TMotorRelatorioHelper.ToApi: string;
begin
  Result := MOTORES[Self];
end;

function TMotorRelatorioHelper.Descricao: string;
begin
  if Self = TMotorRelatorio.Fortes then
    Result := 'Fortes Report'
  else
    Result := 'FastReport';
end;

class function TMotorRelatorioHelper.DeApi(const ATexto: string): TMotorRelatorio;
begin
  if SameText(ATexto, 'fastreport') then
    Result := TMotorRelatorio.FastReport
  else
    Result := TMotorRelatorio.Fortes;
end;

constructor TRelatorioService.Create(AApi: IApiCliente; const APastaCache: string);
begin
  inherited Create;
  FApi := AApi;
  FPasta := APastaCache;
end;

function Dia(AData: TDate): string;
begin
  Result := FormatDateTime('yyyy-mm-dd', AData);
end;

function TRelatorioService.Gerar(ATipo: TTipoRelatorio; AInicio, AFim: TDate; APedidoIdServidor: Integer;
  AMotor: TMotorRelatorio): string;
const
  NOMES: array[TTipoRelatorio] of string = ('pedidos', 'espelho', 'vendas-produto', 'visitas');
var
  LRota: string;
  LPdf: TBytes;
begin
  case ATipo of
    TTipoRelatorio.EspelhoPedido:
      begin
        if APedidoIdServidor = 0 then
          raise EValidacao.Create('Sincronize o pedido antes de gerar o espelho.');
        LRota := Format('/relatorios/pedido/%d?', [APedidoIdServidor]);
      end;
    TTipoRelatorio.Pedidos:
      LRota := Format('/relatorios/pedidos?inicio=%s&fim=%s&', [Dia(AInicio), Dia(AFim)]);
    TTipoRelatorio.VendasProduto:
      LRota := Format('/relatorios/vendas-produto?inicio=%s&fim=%s&', [Dia(AInicio), Dia(AFim)]);
  else
    LRota := Format('/relatorios/visitas?inicio=%s&fim=%s&', [Dia(AInicio), Dia(AFim)]);
  end;
  LPdf := FApi.GetBytes(LRota + 'motor=' + AMotor.ToApi);

  // um proxy ou portal de Wi-Fi pode devolver HTML com 200
  if (Length(LPdf) < 4) or (TEncoding.ASCII.GetString(LPdf, 0, 4) <> '%PDF') then
    raise EValidacao.Create('A API não devolveu um PDF.');

  ForceDirectories(FPasta);
  Result := TPath.Combine(FPasta, Format('%s-%s.pdf', [NOMES[ATipo], FormatDateTime('yyyymmdd-hhnnss', Now)]));
  TFile.WriteAllBytes(Result, LPdf);
end;

end.
