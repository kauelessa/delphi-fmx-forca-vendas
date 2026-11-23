unit Infra.Mapa;

{
  Mapa com Leaflet + OpenStreetMap num TWebBrowser: o mesmo HTML nas duas
  plataformas (o TMapView do FMX não existe no Windows). Precisa de internet.

  Delphi → JS: o HTML já nasce com os marcadores (JSON). JS → Delphi: o toque no
  marcador navega para forcavendas://<tipo>/<id>, que a tela intercepta em
  OnShouldStartLoadWithRequest e cancela.
}

interface

uses
  Infra.Plataforma;

type
  TMarcador = record
    Tipo: string;       // cliente, pedido ou visita
    Id: Integer;        // id local
    Titulo: string;
    Detalhe: string;
    Latitude: Double;
    Longitude: Double;
    class function Criar(const ATipo: string; AId: Integer; const ATitulo, ADetalhe: string;
      ALatitude, ALongitude: Double): TMarcador; static;
  end;

  TMapa = class
  public
    class function Html(const AMarcadores: TArray<TMarcador>; const AAtual: TPosicao): string; static;
    /// 'forcavendas://cliente/12' → ('cliente', 12).
    class function IdDaUrl(const AUrl: string; out ATipo: string; out AId: Integer): Boolean; static;
  end;

const
  ESQUEMA_MAPA = 'forcavendas://';

implementation

uses
  System.SysUtils, System.JSON;

const
  MODELO =
    '<!DOCTYPE html><html><head><meta charset="utf-8">' +
    '<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">' +
    '<link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css">' +
    '<script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js"></script>' +
    '<style>html,body,#mapa{height:100%;margin:0;padding:0}</style></head><body><div id="mapa"></div><script>' +
    'var marcadores = @MARCADORES@; var atual = @ATUAL@;' +
    'var mapa = L.map("mapa", {zoomControl: true});' +
    'L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {maxZoom: 19, ' +
    '  attribution: "&copy; OpenStreetMap"}).addTo(mapa);' +
    'var cores = {cliente: "#2563eb", pedido: "#16a34a", visita: "#d97706"};' +
    'var pontos = [];' +
    'marcadores.forEach(function (m) {' +
    '  var c = L.circleMarker([m.lat, m.lon], {radius: 9, color: cores[m.tipo] || "#2563eb", fillOpacity: 0.85}).addTo(mapa);' +
    '  c.bindTooltip(m.titulo);' +
    '  c.on("click", function () { window.location.href = "' + 'forcavendas://' + '" + m.tipo + "/" + m.id; });' +
    '  pontos.push([m.lat, m.lon]);' +
    '});' +
    'if (atual) { L.circleMarker([atual.lat, atual.lon], {radius: 7, color: "#111827", fillColor: "#60a5fa", ' +
    '  fillOpacity: 1}).addTo(mapa).bindTooltip("Você está aqui"); pontos.push([atual.lat, atual.lon]); }' +
    'if (pontos.length > 1) { mapa.fitBounds(pontos, {padding: [30, 30]}); }' +
    'else if (pontos.length === 1) { mapa.setView(pontos[0], 15); }' +
    'else { mapa.setView([-23.5505, -46.6333], 11); }' +
    '</script></body></html>';

class function TMarcador.Criar(const ATipo: string; AId: Integer; const ATitulo, ADetalhe: string;
  ALatitude, ALongitude: Double): TMarcador;
begin
  Result.Tipo := ATipo;
  Result.Id := AId;
  Result.Titulo := ATitulo;
  Result.Detalhe := ADetalhe;
  Result.Latitude := ALatitude;
  Result.Longitude := ALongitude;
end;

function SemFecharScript(const AJson: string): string;
begin
  // dentro de <script>, "</" fecharia o bloco; "<\/" é o mesmo texto para o JavaScript
  Result := AJson.Replace('</', '<\/', [rfReplaceAll]);
end;

class function TMapa.Html(const AMarcadores: TArray<TMarcador>; const AAtual: TPosicao): string;
var
  LLista: TJSONArray;
  M: TMarcador;
  LAtual: string;
begin
  LLista := TJSONArray.Create;
  try
    for M in AMarcadores do
      LLista.AddElement(TJSONObject.Create
        .AddPair('tipo', M.Tipo)
        .AddPair('id', TJSONNumber.Create(M.Id))
        .AddPair('titulo', M.Titulo)
        .AddPair('detalhe', M.Detalhe)
        .AddPair('lat', TJSONNumber.Create(M.Latitude))
        .AddPair('lon', TJSONNumber.Create(M.Longitude)));
    Result := MODELO.Replace('@MARCADORES@', SemFecharScript(LLista.ToJSON));
  finally
    LLista.Free;
  end;
  if AAtual.Valida then
    LAtual := Format('{"lat":%s,"lon":%s}', [FloatToStr(AAtual.Latitude, TFormatSettings.Invariant),
      FloatToStr(AAtual.Longitude, TFormatSettings.Invariant)])
  else
    LAtual := 'null';
  Result := Result.Replace('@ATUAL@', LAtual);
end;

class function TMapa.IdDaUrl(const AUrl: string; out ATipo: string; out AId: Integer): Boolean;
var
  LResto: string;
  LPartes: TArray<string>;
begin
  ATipo := '';
  AId := 0;
  if not AUrl.StartsWith(ESQUEMA_MAPA, True) then
    Exit(False);
  LResto := AUrl.Substring(Length(ESQUEMA_MAPA)).TrimRight(['/']);
  LPartes := LResto.Split(['/']);
  Result := (Length(LPartes) = 2) and TryStrToInt(LPartes[1], AId) and (AId > 0);
  if Result then
    ATipo := LPartes[0].ToLower;
end;

end.
