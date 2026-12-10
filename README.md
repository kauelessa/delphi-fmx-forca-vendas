# delphi-fmx-forca-vendas

App **FireMonkey** de força de vendas para o vendedor externo, rodando no **Windows e no Android** com a mesma base de código. Trabalha **offline** com SQLite, sincroniza com a [delphi-horse-api](https://github.com/kauelessa/delphi-horse-api) e usa GPS, câmera (código de barras e QR), biometria, mapa interativo, assinatura do cliente e relatórios em PDF gerados pela API (Fortes Report ou FastReport, à escolha do vendedor).

> Faz parte do meu portfólio. Os dados dos exemplos são fictícios.

## 🔗 Ecossistema

Quatro projetos conversam entre si pela API. O pedido nasce no app (na rua, até sem internet), é acompanhado no desktop, vira NF-e no emissor e o app mostra a nota de volta.

```mermaid
flowchart LR
    APP["📱 delphi-fmx-forca-vendas<br/>(este app · Windows e Android)"]
    API["🌐 delphi-horse-api<br/>(REST + Firebird)"]
    VCL["🖥️ delphi-vcl-client<br/>(gestão no desktop)"]
    NFE["🧾 delphi-emissor-nfe<br/>(NF-e / NFC-e · ACBr)"]

    APP -- "pedidos, clientes e visitas<br/>(offline → sincroniza)" --> API
    API -- "produtos, clientes e<br/>situação dos pedidos" --> APP
    VCL <-- "cadastros e pedidos" --> API
    NFE -- "lê o pedido e informa a<br/>NF-e autorizada / cancelada" --> API
```

Ciclo completo: o vendedor grava o pedido no app → a sincronização envia para a API → o [delphi-vcl-client](https://github.com/kauelessa/delphi-vcl-client) mostra o pedido (origem **App**, vendedor e assinatura) → o [delphi-emissor-nfe](https://github.com/kauelessa/delphi-emissor-nfe) fatura e avisa a API → na próxima sincronização o app exibe **"Faturado (NF-e 123)"**.

## ✨ Funcionalidades

| Área | O que faz |
|---|---|
| **Login** | Senha na primeira vez; depois, **biometria** (Android). Funciona **offline** com os dados do último acesso. |
| **Início** | Vendas de hoje, gráfico dos últimos 7 dias (TeeChart) e avisos (pendentes, recusados, faturados). |
| **Clientes** | Lista dos **mais próximos primeiro** (GPS), cadastro, foto da fachada (câmera), "usar minha localização", check-in e rota. |
| **Produtos** | Busca por nome ou **código de barras**; leitor de **EAN-13/EAN-8/UPC-A** e **QR** (`produto:<id>`) pela câmera. |
| **Pedido em 3 passos** | Cliente → Itens (−/+ e total ao vivo) → Conferir (mapinha do local, observação e **assinatura** com o dedo). |
| **Pedidos** | Situação de cada um (Pendente de envio, Enviado, Recusado, Faturado com a NF-e, Cancelado). Pendente e recusado podem ser alterados e reenviados. |
| **Mapa** | Leaflet + OpenStreetMap: clientes, pedidos ou visitas; tocar no marcador abre o cartão (distância, **Novo pedido**, **Rota** no app de mapas). |
| **Visitas** | Check-in de visita sem venda (motivo, observação e local gravado sozinho). |
| **Relatórios** | Pedidos do período, espelho de um pedido, vendas por produto e visitas, em **PDF** gerado na API (precisa de conexão). Abrir e compartilhar. |
| **Sincronizar** | Envia o que está pendente, recebe o que mudou na API e mostra o motivo dos recusados. |
| **Configurações** | Servidor, motor de relatório padrão, tema (sistema, claro ou escuro) e biometria. |

## 📸 Telas

### Android (Redmi, Android 15)

| Login | Menu | Início |
|:-:|:-:|:-:|
| <img src="docs/screenshots/android-login.png" width="240"> | <img src="docs/screenshots/android-menu.png" width="240"> | <img src="docs/screenshots/android-inicio-escuro.png" width="240"> |

| Pedido (conferir, com GPS) | Pedidos (um pendente de envio) | Mapa |
|:-:|:-:|:-:|
| <img src="docs/screenshots/android-pedido-conferir.png" width="240"> | <img src="docs/screenshots/android-pedidos-pendente.png" width="240"> | <img src="docs/screenshots/android-mapa.png" width="240"> |

| Relatórios | PDF gerado | Início (tema claro) |
|:-:|:-:|:-:|
| <img src="docs/screenshots/android-relatorios.png" width="240"> | <img src="docs/screenshots/android-relatorio-pdf.png" width="240"> | <img src="docs/screenshots/android-inicio-claro.png" width="240"> |

| Configurações (tema claro) |
|:-:|
| <img src="docs/screenshots/android-configuracoes-claro.png" width="240"> |

No print do pedido, o mapa do local foi desfocado por privacidade.

Os esboços aprovados das telas estão em [`docs/esbocos`](docs/esbocos).

## 🧱 Tecnologias

| Item | Versão / Ferramenta |
|---|---|
| Linguagem | Delphi 13 (Object Pascal) — FireMonkey (só o form principal tem `.fmx`: as telas são montadas em código sobre uma base `TTela`) |
| Plataformas | Windows (Win64) e Android (Android64, a partir do Android 9 — `minSdk 28`) |
| Banco local | SQLite via FireDAC |
| API | [delphi-horse-api](https://github.com/kauelessa/delphi-horse-api) (REST, JWT com refresh) |
| Relatórios | PDF gerado na API com Fortes Report ou FastReport (o FastReport é opcional na compilação da API) |
| Gráfico | TeeChart (FMXTee) |
| Código de barras / QR | [ZXing.Delphi](https://github.com/Spelt/ZXing.Delphi) (em `lib/ZXing.Delphi`) |
| Mapa | Leaflet 1.9.4 + OpenStreetMap num `TWebBrowser` |
| Testes | DUnitX (Win64, console) |

## ▶️ Como executar

### 1. A API

Suba a [delphi-horse-api](https://github.com/kauelessa/delphi-horse-api) (porta `9000` por padrão) com os dados de exemplo (`ExecutarSeeds=1` no `config.ini` dela). O seed cria a vendedora **`ana` / `ana123`**, produtos com código de barras e clientes com coordenadas.

### 2. No Windows

1. Abra `ForcaVendas.dproj` no RAD Studio 13, escolha **Windows 64-bit** e rode (F9).
2. Na tela de login, o servidor padrão é `http://localhost:9000` (mude pelo link "Servidor" se for outro).
3. O banco SQLite é criado sozinho na primeira abertura e atualizado nas seguintes.
4. *(Opcional)* Para o mapa usar o motor do Edge, deixe o `WebView2Loader.dll` ao lado do executável. Sem ele, o mapa usa o motor do Internet Explorer.

### 3. No Android

1. No **SDK Manager** do RAD Studio, aponte o `keytool.exe` e o `jarsigner.exe` para um JDK instalado (a aba Java do SDK Android).
2. No celular, ative a **depuração USB** e conecte o cabo.
3. Escolha **Android 64-bit**, configuração **Debug**, selecione o aparelho e rode (Shift+Ctrl+F9). O projeto já tem o **Secure File Sharing** (PDF e câmera) e as permissões de localização, câmera, internet e biometria.
4. O celular precisa alcançar a API. Duas formas:
   - **Pelo cabo, sem mexer no firewall**: `adb reverse tcp:9000 tcp:9000` e use `http://localhost:9000` no app.
   - **Pela rede Wi-Fi**: use `http://<IP do computador>:9000` e libere a porta 9000 no firewall.
5. O app aceita HTTP puro (`usesCleartextTraffic` no `AndroidManifest.template.xml`) **só para desenvolvimento**. Em produção, use HTTPS e remova isso.

> O Android64 por linha de comando (`msbuild`) precisa de `/p:DelphiLibraryPath=...\lib\android64\release`, porque a *Search Path* global da IDE estoura o limite de 32 mil caracteres do compilador. A IDE não tem esse problema.

## 🏗️ Arquitetura

```
src/
  Models/        entidades e regras puras (Pedido, Cliente, CodigoLido, Geo, Documento…)
  Infra/         conexão SQLite, migração, HTTP, cliente da API, plataforma (Windows/Android),
                 localização, mapa (Leaflet), tema e execução assíncrona
  Repositories/  único lugar com SQL (sempre parametrizado)
  Services/      regras do app: autenticação, pedido, cliente, visita, sincronização, relatório
  Controllers/   Controller.App: composição das peças (banco, API e serviços)
  Views/         telas em código (View.*) e componentes (Comp.Assinatura, Comp.MapaLocal)
database/        script de estrutura (embutido no executável como recurso)
tests/           suíte DUnitX
lib/ZXing.Delphi leitor de código de barras e QR
```

- **Uma interface por recurso do aparelho** (`Infra.Plataforma`): localização, leitor de código, biometria, cofre de segredos e abertura de arquivos. O Windows e o Android têm cada um a sua implementação, e os testes usam *fakes*.
- As **Views** não têm SQL nem chamam a API: pedem aos serviços. Os **Services** não conhecem VCL/FMX.
- As telas são montadas em código sobre `TTela`, com medição determinística do texto (`TTextLayout`) para a altura dos cartões ficar certa em qualquer largura.

### Sincronização (offline-first)

- Todo registro criado no aparelho nasce com um **UUID** e fica `PENDENTE`; a API usa o UUID para não duplicar um reenvio.
- Situações: pedidos e visitas vão de `PENDENTE` para `ENVIADO`; clientes, de `PENDENTE` para `SINCRONIZADO` (a mesma situação dos cadastros que vêm da API). O que a API não aceita fica `RECUSADO`, e o app mostra o motivo.
- Recebimento incremental (`?desde=`): a marca só é gravada depois que **todas** as páginas chegam.
- **Servidor vence** nos cadastros; um pedido local pendente ou recusado **nunca** é sobrescrito.
- Renovação do token automática (uma vez por chamada que dá 401) e a renovação feita na sincronização é guardada na thread da tela.
- A sincronização roda numa thread com **conexão SQLite própria** (uma conexão FireDAC não vale para duas threads).

## 🔐 Segurança

- **Senha offline**: PBKDF2-HMAC-SHA256, 100 mil iterações e sal de 16 bytes. A senha **não fica na memória** depois do login.
- **Refresh token** guardado cifrado: **DPAPI** no Windows e **RSA no Android Keystore** (OAEP/SHA-256) no Android. A chave nunca sai do aparelho; o banco só tem o texto cifrado.
- **Biometria** (Android): o `TBiometricAuth` do FMX pede digital forte antes de decifrar. Só quem tem a digital cadastrada no aparelho entra sem senha.
  - *Limitação conhecida*: o componente do FMX autentica **sem `CryptoObject`**, então a chave do Keystore não exige a digital por si mesma (a digital é a porta do app). Amarrar a chave à digital pede o `BiometricPrompt` com `CryptoObject` por JNI — está no roadmap.
- Todo SQL é **parametrizado**. Nenhuma credencial no código ou no repositório.
- O leitor só aceita **EAN/UPC com dígito verificador correto**; leitura ruim da câmera é descartada.

## 🗄️ Banco e migrações

O banco é criado e atualizado pelo próprio app (`Infra.Migracao`): os scripts de `database/` são embutidos como recurso (`ForcaVendasBanco.rc`), rodam em ordem e cada um aplicado é gravado em `SCHEMA_VERSAO`, para nunca rodar de novo. **Nunca se altera um script já publicado**: mudança nova vai em um script novo.

| Script | O que faz |
|---|---|
| `001_estrutura.sql` | Tabelas `CLIENTE`, `PRODUTO`, `PEDIDO`, `PEDIDO_ITEM`, `VISITA`, `SESSAO_LOCAL`, `SYNC_MARCA` e `CONFIG` |

## 🧪 Testes

Suíte **DUnitX** (116 testes) em `tests/`, rodando em Win64 (console): migração, repositórios, cliente da API (renovação, erros), senha (PBKDF2), autenticação (biometria e offline), pedido (totais, gravação, reabertura), sincronização, relatório, mapa (HTML e conta dos tiles), assinatura (PNG), código lido (dígito verificador) e posição guardada.

```
tests\ForcaVendasTests.dproj   →   compile em Win64 e execute o .exe
```

## 📦 Componentes de terceiros

| Componente | Uso | Licença |
|---|---|---|
| [ZXing.Delphi](https://github.com/Spelt/ZXing.Delphi) | Leitura de código de barras e QR | Apache 2.0 — fontes e `LICENSE` em `lib/ZXing.Delphi`, commit `f9cf6d8e3ba97bee027a607b75995a54d904e60c` (ver `ORIGEM.txt`) |
| [Leaflet](https://leafletjs.com) 1.9.4 | Mapa interativo (carregado do `unpkg`) | BSD-2-Clause |
| [OpenStreetMap](https://www.openstreetmap.org/copyright) | Tiles do mapa e do mapinha do pedido (com a atribuição visível) | ODbL — o servidor público de tiles é para uso leve; em produção use um provedor próprio |
| TeeChart (FMXTee) | Gráfico do Início | Já vem com o Delphi |

## ⚠️ Particularidades do Android

- O mapa e o mapinha do pedido **precisam de internet** (sem ela, mostram um aviso). O pedido grava normalmente, com ou sem o mapa.
- **GPS**: dentro de casa e sem Wi-Fi pode não haver posição; o app aceita a última posição dos últimos 2 minutos e, sem nenhuma, grava o pedido sem local e avisa.
- Em aparelhos **Xiaomi (MIUI)**, o log mostra um `NullPointerException` do gancho da câmera deles (`SimpleHookEventHandler.onSetParameters`) ao ligar a câmera. É do aparelho e a câmera funciona; o leitor tem um vigia que reinicia a câmera se ela ficar muda.

## 🗺️ Roadmap

- [x] Banco local, migrações e sincronização offline-first
- [x] Login (senha, biometria e offline) e telas principais
- [x] Pedido em 3 passos com assinatura, GPS e mapinha
- [x] Leitor de código de barras e QR
- [x] Mapa interativo, rota e relatórios em PDF (Fortes e FastReport)
- [x] Validação no celular (Android 15)
- [ ] `BiometricPrompt` com `CryptoObject` (chave do Keystore amarrada à digital)
- [ ] Prints do Windows em `docs/screenshots`
- [ ] Empacotar para publicação (assinatura de release)
- [ ] Modo paisagem otimizado no celular
- iOS está **fora do escopo**.

## 👤 Autor

**Kauê Lessa** — Desenvolvedor Delphi Sênior
[GitHub](https://github.com/kauelessa)
