# Força de Vendas — app FireMonkey (frente 3) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** App FireMonkey de força de vendas (Windows e Android) que trabalha offline com SQLite, sincroniza com a delphi-horse-api e usa GPS, câmera, biometria, mapa, assinatura e relatórios em PDF.

**Architecture:** Camadas como nos outros repositórios (`Views/Controllers/Services/Repositories/Models/Infra`). O SQLite é a base de trabalho; um serviço de sincronização envia a fila (UUID gerado no aparelho) e recebe por `?desde=`. Tudo que é do aparelho (GPS, câmera, biometria, cofre, abrir arquivo/rota) fica atrás de interfaces em `Infra.Plataforma`, com implementação Windows, Android e fakes nos testes.

**Tech Stack:** Delphi 13 (BDS 37.0) FMX, alvos Win64 e Android64 (Android 9+), FireDAC SQLite, `System.Net.HttpClient`, `FMX.BiometricAuth`, JNI (Android Keystore), `TLocationSensor`, `TCameraComponent` + ZXing.Delphi, `TWebBrowser` + Leaflet/OSM, TeeChart (FMXTee), DUnitX (Win64).

**Spec:** `C:\Projetos\Portifolio\GitHub\delphi-horse-api\delphi-horse-api\docs\superpowers\specs\2026-11-22-forca-vendas-design.md` — seção "3. O app", objetivos, antiobjetivos, restrições e decisões. Esboços aprovados: `scratchpad/mobile/.superpowers/brainstorm/355-1795370331/content/{navegacao,login-pedido,telas-extras}.html` (copiados para `docs/esbocos/` na Task 1).

## Global Constraints

- Repositório novo `C:\Projetos\Portifolio\GitHub\delphi-fmx-forca-vendas`, branch `main` (repo vazio: começar na `main` é o único caminho). Remoto no GitHub só quando o Kauê pedir.
- Alvos **Win64** e **Android64**, Android 9+ (`minSdkVersion` 28). Sem iOS/macOS.
- "Senha guardada no aparelho, em texto ou reversível" é antiobjetivo: só hash **PBKDF2-HMAC-SHA256**, sal aleatório de 16 bytes, **100 000 iterações**.
- "Pedido duplicado na API" e "pedido perdido" são antiobjetivos: todo registro criado no app tem `UUID` e fica no SQLite até a API confirmar.
- "Funcionalidade só do Android sem caminho no Windows" é antiobjetivo: no Windows, biometria e câmera somem da tela, e o caminho é senha e digitação do código.
- Nada de credencial, chave, CNPJ ou dado real no repositório; `config` só com valores de exemplo; dados de exemplo fictícios.
- SQL só em `Repositories`, sempre com parâmetros. Views sem SQL e sem HTTP.
- Componentes: FMX padrão, FMXTee, ZXing.Delphi (Apache 2.0, em `lib/ZXing.Delphi` com `LICENSE`, commit fixado anotado no README). Nada de DevExpress.
- Migrações SQLite em `database/NNN_*.sql`, embutidas como recurso (`database/ForcaVendasBanco.rc`), aplicadas por `Infra.Migracao` com `SCHEMA_VERSAO`; nunca editar um script já commitado.
- Unit nova vai no `.dpr` **e** no `.dproj` (app e testes).
- Encoding: `.pas` com acento em UTF-8 com BOM, CRLF; `.fmx` com acento como `#nnn`; SQL UTF-8 sem BOM, CRLF.
- Estilo do CLAUDE.local.md (mistura IA + humano). CLAUDE.local.md vai em `.git/info/exclude`, nunca no `.gitignore`.
- Commits pequenos, em português, no imperativo.
- Testes: `ForcaVendasTests` (console Win64, DUnitX) com SQLite em memória, fakes de HTTP e de plataforma.
- Biometria: **par RSA no Android Keystore** (ver Task 9). O refresh é cifrado com a chave pública a qualquer momento; decifrar exige a chave privada, liberada por biometria forte nos 10 s seguintes. Isso substitui o `CryptoObject` do spec (ver "Decisão a confirmar" no fim).

## Review Focus

1. **Pedido gravado offline e app fechado antes de sincronizar** — ao reabrir continua "Pendente de envio" e é enviado na próxima sincronização. Teste: `Pendentes_SobrevivemAReabrirOBanco` (Task 3).
2. **Access token expira no meio de uma sincronização longa** — renova uma vez e segue; se a renovação for recusada (sessão revogada), para, marca "faça login" e não perde nada. Testes: `Sincronizar_TokenExpiraNoMeio_RenovaESegue`, `Sincronizar_RenovacaoRecusada_ParaSemPerderPendentes` (Task 7).
3. **Duas sincronizações disparadas juntas** (botão + gravar pedido) — só uma roda; a segunda devolve "já em andamento". Teste: `Sincronizar_DuasVezesAoMesmoTempo_SoUmaRoda` (Task 7).
4. **GPS que nunca responde ou permissão negada** — o pedido grava sem local depois do tempo limite, com aviso. Teste: `Gravar_SemPosicaoNoTempoLimite_GravaSemLocal` (Task 6).
5. **Digital nova cadastrada no aparelho** — a chave do Keystore é invalidada; o app volta para a senha e pede para reativar, sem travar. Teste: `EntrarComBiometria_ChaveInvalidada_VoltaParaSenha` (Task 5).

---

### Task 1: Repositório, projetos e linha de base

**Files:**
- Create: `ForcaVendas.dpr`, `ForcaVendas.dproj`, `AndroidManifest.template.xml`, `tests/ForcaVendasTests.dpr`, `tests/ForcaVendasTests.dproj`
- Create: `CLAUDE.md`, `CLAUDE.local.md` (em `.git/info/exclude`), `.gitignore`, `README.md` (esqueleto), `config.example.ini` não se aplica (configuração fica no SQLite)
- Create: `docs/superpowers/specs/2026-11-22-forca-vendas-design.md` (cópia), `docs/superpowers/plans/2026-11-22-forca-vendas-app.md` (este plano), `docs/esbocos/*.html`
- Create: `src/Models/Model.Documento.pas`, `tests/Test.Documento.pas`

**Interfaces:**
- Produces: `TDocumento.Valido(const ADocumento: string): Boolean` (CPF 11 ou CNPJ 14 dígitos, com dígitos verificadores; aceita máscara) e `TDocumento.SoNumeros(const ATexto: string): string`.

- [ ] **Step 1:** `git init` em `C:\Projetos\Portifolio\GitHub\delphi-fmx-forca-vendas`; CLAUDE.md adaptado do cliente VCL (FMX no lugar de DevExpress; regras de segurança, SQLite, migrações embutidas, plataformas); CLAUDE.local.md copiado do cliente VCL e listado em `.git/info/exclude`; `.gitignore` de Delphi (`__history`, `*.dcu`, `Win64/`, `Android64/`, `*.local`, `*.identcache`, `*.apk`, `*.so`).
- [ ] **Step 2: Testes que falham** — `Test.Documento`: `Valido_CpfComMascara` (`'529.982.247-25'` → True), `Valido_CnpjValido` (`'11222333000181'` → True), `Valido_DigitoErrado` (`'52998224724'` → False), `Valido_TodosIguais` (`'11111111111'` → False), `Valido_TamanhoErrado` (`'123'` → False).
- [ ] **Step 3: Ver falhar** — compilar `tests/ForcaVendasTests.dpr` (Win64). Expected: `Undeclared identifier: 'TDocumento'` ou unit não encontrada.
- [ ] **Step 4: Implementar** `Model.Documento`; projeto FMX vazio (`ForcaVendas.dpr` com um form principal em branco) com `.dproj` para Win64 e Android64 (FrameworkType FMX; `minSdkVersion` 28 no manifesto; `usesCleartextTraffic="true"` no `<application>` do `AndroidManifest.template.xml`).
- [ ] **Step 5: Verificar** — testes verdes; `msbuild ForcaVendas.dproj /p:Config=Debug /p:Platform=Win64` sem erro; `msbuild ... /p:Platform=Android64 /t:Build;Deploy` gera o APK. Se o `.dproj` escrito à mão não empacotar o APK (seção de deploy que a IDE gera), **parar e pedir ao Kauê** para abrir o projeto na IDE, ativar Android64 e salvar; depois seguir.
- [ ] **Step 6: Commit** — `Cria o projeto do app Força de Vendas`

---

### Task 2: Banco local e migrações

**Files:**
- Create: `src/Infra/Infra.Conexao.pas`, `src/Infra/Infra.Migracao.pas`, `database/001_estrutura.sql`, `database/ForcaVendasBanco.rc`
- Test: `tests/Test.Migracao.pas`

**Interfaces:**
- Produces:
  - `IConexao` com `Connection: TFDConnection` e `NovaQuery: TFDQuery`; `TConexaoSQLite.Create(const AArquivo: string)` (`':memory:'` nos testes); `Conexao: IConexao` global apontando para `TPath.Combine(TPath.GetDocumentsPath, 'forcavendas.db')`.
  - `TMigrador.Create(AConexao: IConexao; const AScripts: TArray<TScriptMigracao>)` e `Aplicar: TArray<string>` (nomes aplicados); `TScriptMigracao = record Nome, Sql: string end`; `ScriptsEmbutidos: TArray<TScriptMigracao>` lê os recursos `RCDATA` listados numa constante `SCRIPTS` (mesma ordem do `.rc`).
- `001_estrutura.sql` (SQLite): `CLIENTE(ID_LOCAL INTEGER PK, ID_SERVIDOR INTEGER UNIQUE, UUID TEXT UNIQUE, NOME, DOCUMENTO, EMAIL, TELEFONE, LATITUDE REAL, LONGITUDE REAL, FOTO BLOB, TEM_FOTO INTEGER, ATIVO INTEGER, ATUALIZADO_EM TEXT, SITUACAO_SYNC TEXT, MOTIVO_RECUSA TEXT, LOCAL_PENDENTE INTEGER, FOTO_PENDENTE INTEGER)`; `PRODUTO(ID_SERVIDOR PK, DESCRICAO, PRECO REAL, ESTOQUE INTEGER, CODIGO_BARRAS TEXT, ATIVO, ATUALIZADO_EM)`; `PEDIDO(ID_LOCAL PK, ID_SERVIDOR UNIQUE, UUID UNIQUE NOT NULL, CLIENTE_ID_LOCAL, DATA_PEDIDO TEXT, STATUS TEXT, VALOR_TOTAL REAL, VALOR_CONFIRMADO REAL, LATITUDE, LONGITUDE, PRECISAO_M, OBSERVACAO, ASSINATURA BLOB, NOTA_NUMERO, NOTA_SERIE, NOTA_CHAVE, SITUACAO_SYNC, MOTIVO_RECUSA, ATUALIZADO_EM)`; `PEDIDO_ITEM(ID_LOCAL PK, PEDIDO_ID_LOCAL FK ON DELETE CASCADE, PRODUTO_ID, DESCRICAO, QUANTIDADE, PRECO_UNITARIO REAL)`; `VISITA(ID_LOCAL PK, ID_SERVIDOR UNIQUE, UUID UNIQUE, CLIENTE_ID_LOCAL, DATA_VISITA, MOTIVO, OBSERVACAO, LATITUDE, LONGITUDE, PRECISAO_M, SITUACAO_SYNC, MOTIVO_RECUSA)`; `SESSAO_LOCAL(ID=1 PK, USUARIO_ID, LOGIN, NOME, HASH_SENHA, SAL, ITERACOES, REFRESH_CIFRADO BLOB, BIOMETRIA INTEGER)`; `SYNC_MARCA(ENTIDADE PK, SERVIDOR_EM TEXT)`; `CONFIG(CHAVE PK, VALOR)`. Datas em ISO 8601 texto.

- [ ] **Step 1: Testes que falham** — `Aplicar_BancoVazio_CriaTabelasERegistraVersao` (depois de aplicar, `SCHEMA_VERSAO` tem `001_estrutura.sql` e as 8 tabelas existem em `sqlite_master`); `Aplicar_DuasVezes_NaoReaplica` (segunda chamada devolve vazio); `Aplicar_ScriptComErro_NaoRegistra` (script com SQL inválido levanta e não grava em `SCHEMA_VERSAO`); `ScriptsEmbutidos_TemOsArquivosDoRc` (nomes = constante `SCRIPTS`, SQL não vazio).
- [ ] **Step 2: Ver falhar.**
- [ ] **Step 3: Implementar.** Cada script numa transação; `PRAGMA foreign_keys = ON` na conexão. Recurso: `001_ESTRUTURA RCDATA "001_estrutura.sql"`, ligado pelo `{$R 'database\ForcaVendasBanco.res' 'database\ForcaVendasBanco.rc'}` no `.dpr` do app e dos testes.
- [ ] **Step 4: Rodar** — Expected: verde.
- [ ] **Step 5: Commit** — `Adiciona banco local SQLite com migrações`

---

### Task 3: Modelos e repositórios

**Files:**
- Create: `src/Models/Model.{Cliente,Produto,Pedido,Visita,Sessao,Sync}.pas`, `src/Repositories/Repository.{Cliente,Produto,Pedido,Visita,Sessao,Config}.pas`
- Test: `tests/Test.Repositorios.pas`

**Interfaces:**
- Produces:
  - `TSituacaoSync = (Pendente, Enviado, Recusado, Sincronizado)` com `ToString`/`DeTexto` (`'PENDENTE'`…).
  - `TStatusPedidoLocal = (Aberto, Cancelado)`; `TPedido` (IdLocal, IdServidor, Uuid, ClienteIdLocal, ClienteNome, Data, Status, ValorTotal, ValorConfirmado, Latitude, Longitude, Precisao, TemLocal, Observacao, Assinatura: TBytes, NotaNumero, NotaSerie, NotaChave, Situacao, MotivoRecusa, Itens: TObjectList<TPedidoItem>) e `function SituacaoTela: string` → `'Pendente de envio'`, `'Enviado'`, `'Recusado'`, `'Faturado (NF-e 123)'`, `'Cancelado'`.
  - `IClienteRepository`: `Listar(const ABusca: string): TObjectList<TCliente>`, `ObterPorIdLocal`, `ObterPorIdServidor`, `Gravar(ACliente)` (insere/atualiza por IdLocal), `GravarDoServidor(ACliente)` (upsert por ID_SERVIDOR; "servidor vence" nos cadastros), `ListarPendentes`, `MarcarEnviado(AIdLocal, AIdServidor)`, `MarcarRecusado(AIdLocal, const AMotivo)`.
  - `IProdutoRepository`: `Listar(const ABusca)`, `ObterPorId`, `ObterPorCodigoBarras(const ACodigo)`, `GravarDoServidor`.
  - `IPedidoRepository`: `Gravar(APedido)` (com itens, numa transação), `Obter(AIdLocal)`, `Listar(AFiltroSituacao)`, `ListarPendentes` (PENDENTE, em ordem de ID_LOCAL), `MarcarEnviado(AIdLocal, AIdServidor, AValorConfirmado)`, `MarcarRecusado`, `AtualizarDoServidor(const AUuid; AStatus; AValorConfirmado; ANotaNumero, ANotaSerie; const ANotaChave)` — **não mexe em pedido local PENDENTE/RECUSADO**; `VendasPorDia(ADesde: TDate): TArray<TVendaDia>`.
  - `IVisitaRepository`: `Gravar`, `Listar`, `ListarPendentes`, `MarcarEnviado`, `MarcarRecusado`, `GravarDoServidor`.
  - `ISessaoRepository`: `Obter: TSessaoLocal` (nil se não houver), `Gravar(ASessao)`, `Apagar`, `MarcaSync(const AEntidade): string`, `GravarMarcaSync(const AEntidade, AServidorEm: string)`.
  - `IConfigRepository`: `Ler(const AChave, APadrao: string): string`, `Gravar(const AChave, AValor: string)`.

- [ ] **Step 1: Testes que falham** (SQLite `:memory:` migrado no Setup):
  - `Pedido_GravaELeComItensEAssinatura` (2 itens, PNG de 8 bytes; tudo volta igual);
  - `Pendentes_SobrevivemAReabrirOBanco` (arquivo temporário: grava pendente, fecha a conexão, abre outra, `ListarPendentes.Count = 1`);
  - `AtualizarDoServidor_NaoMexeEmPedidoPendente` (pedido local PENDENTE com o mesmo UUID continua PENDENTE e com o valor local);
  - `AtualizarDoServidor_Faturado_GuardaNota` (`SituacaoTela = 'Faturado (NF-e 1287)'`);
  - `ClienteDoServidor_ServidorVence` (cliente sincronizado com nome "A" recebe "B" do servidor → "B");
  - `Produto_PorCodigoBarras` (acha `'7891000000014'`; inexistente → nil);
  - `Config_LerPadraoEGravar`;
  - `VendasPorDia_SomaSoPedidosNaoCancelados` (3 pedidos em 2 dias, 1 cancelado).
- [ ] **Step 2: Ver falhar.** **Step 3: Implementar.** **Step 4: Rodar** — verde.
- [ ] **Step 5: Commit** — `Adiciona modelos e repositórios locais`

---

### Task 4: Cliente HTTP da API

**Files:**
- Create: `src/Infra/Infra.Http.pas`, `src/Infra/Infra.Json.pas`, `src/Infra/Infra.ApiCliente.pas`, `tests/Test.Fakes.pas`
- Test: `tests/Test.ApiCliente.pas`

**Interfaces:**
- Produces:
  - `THttpResposta = record Status: Integer; Corpo: string; Bytes: TBytes; TipoConteudo: string end` (corpo de texto só quando JSON/texto — mesma lição do cliente VCL: PNG/PDF não passam por UTF-8).
  - `IHttpTransporte.Executar(const AMetodo, AUrl: string; const ACorpo: TBytes; const ATipo, AToken: string): THttpResposta`; `TNetHttpTransporte.Create(ATimeoutMs: Integer)`. Falha de rede → `EApiIndisponivel`.
  - Exceções: `EApi` (base, `Status`), `EApiIndisponivel` (rede, 5xx), `EApiRecusa` (400/404/409/422, mensagem = `erro` do corpo), `EApiNaoAutorizado` (401 depois da renovação).
  - `TApiCliente.Create(ATransporte; const AUrlBase: string)`; `Entrar(const ALogin, ASenha, ADispositivo: string): TTokens`; `Renovar(const ARefresh: string): TTokens`; `Sair(const ARefresh: string)`; `GetJson/PostJson/PutJson(const ARota: string; ...): TJSONValue`; `PutBytes(const ARota: string; const ABytes: TBytes; const ATipo: string)`; `GetBytes(const ARota: string): TBytes`; `property AoRenovar: TProc<TTokens>` (o serviço grava o refresh novo); `TokenAcesso`, `TokenRenovacao` em memória.
  - 401 numa chamada autenticada → `Renovar` com o refresh atual **uma vez**, chama `AoRenovar`, repete; segundo 401 ou renovação recusada → `EApiNaoAutorizado`.
  - `THttpFake` em `Test.Fakes` (fila de respostas, grava chamadas; resposta status 0 = rede fora).

- [ ] **Step 1: Testes que falham:** `Entrar_LeTokens` (token, refreshToken, expiraEm); `Get_401_RenovaUmaVezERepete` (3 chamadas: GET 401, POST `/auth/renovar` com o refresh antigo, GET com o token novo; `AoRenovar` recebeu o refresh novo); `Get_401DepoisDeRenovar_NaoAutorizado`; `Renovacao401_NaoAutorizadoSemLaco`; `Post_422_RecusaComMensagemDaApi`; `Post_409_Recusa`; `Rede_Indisponivel`; `GetBytes_DevolvePdfSemConverterTexto` (bytes `%PDF-1.4` + `0xE2 0xFF` voltam iguais).
- [ ] **Step 2–4:** ver falhar, implementar, verde.
- [ ] **Step 5: Commit** — `Adiciona cliente HTTP da API com renovação de token`

---

### Task 5: Autenticação, senha local e cofre

**Files:**
- Create: `src/Infra/Infra.Senha.pas`, `src/Infra/Infra.Plataforma.pas` (só as interfaces), `src/Services/Service.Auth.pas`
- Test: `tests/Test.Senha.pas`, `tests/Test.Auth.pas`

**Interfaces:**
- Produces:
  - `Pbkdf2Sha256(const ASenha: string; const ASal: TBytes; AIteracoes, ATamanho: Integer): TBytes` (HMAC via `THashSHA2.GetHMACAsBytes`); `GerarSal: TBytes` (16 bytes; `BCryptGenRandom` no Windows, `/dev/urandom` no Android); `HashSenha`/`ConfereSenha(const ASenha: string; ASessao: TSessaoLocal): Boolean` (comparação em tempo constante).
  - `Infra.Plataforma`: `ILocalizacao.Obter(ATimeoutMs: Integer; const ACallback: TProc<TPosicao>)` (`TPosicao.Valida = False` quando não veio); `ILeitorCodigo.Disponivel: Boolean` + `Ler(const ACallback: TProc<string>)`; `IBiometria.Disponivel: Boolean`; `ICofreSegredos.Disponivel`, `Guardar(const ASegredo: string): TBytes` (cifra, **sem** pedir biometria), `Abrir(const ACifrado: TBytes; const ASucesso: TProc<string>; const AFalha: TProc<TFalhaCofre>)` (no Android pede a biometria), `Esquecer`; `TFalhaCofre = (Cancelado, ChaveInvalidada, Erro)`; `IAbrirArquivo.AbrirPdf(const AArquivo: string)`, `Compartilhar(const AArquivo: string)`, `AbrirRota(ALat, ALon: Double)`; `function Plataforma: TPlataforma` (registro com as 5 interfaces, montado no `.dpr`).
  - `TAuthService.Create(AApi: TApiCliente; ASessoes: ISessaoRepository; ACofre: ICofreSegredos; AIteracoes: Integer = 100000)`: `EntrarOnline(const ALogin, ASenha: string; AUsarBiometria: Boolean)`, `EntrarOffline(const ALogin, ASenha: string)`, `EntrarComBiometria(const AResultado: TProc<TResultadoEntrada>)` (`TResultadoEntrada = (Online, Offline, VoltarParaSenha, Cancelado)`), `Sair`, `property Usuario: TSessaoLocal`, `Online: Boolean`.
  - Regras: login online grava `LOGIN`, `NOME`, hash/sal/iterações e o refresh cifrado (`ACofre.Guardar`); toda renovação regrava o refresh cifrado (`AoRenovar`); `EntrarComBiometria` abre o cofre → com o refresh tenta `Renovar` → sem rede entra offline; `ChaveInvalidada` → `ACofre.Esquecer`, `BIOMETRIA = 0`, resultado `VoltarParaSenha`; `Sair` chama `/auth/sair` (ignora rede fora) e apaga `SESSAO_LOCAL`.

- [ ] **Step 1: Testes que falham** — `Test.Senha`: vetores PBKDF2-HMAC-SHA256 (`'password'`/`'salt'`, 1 iteração, 32 bytes → `120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b`; 2 iterações → `ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43`); `ConfereSenha_Certa`/`_Errada`; `GerarSal_16BytesDiferentes`. `Test.Auth` (iterações = 10 nos testes; fakes de cofre e HTTP): `EntrarOnline_GravaHashENaoASenha` (nenhuma coluna contém a senha em texto); `EntrarOnline_GuardaRefreshCifrado`; `Renovacao_RegravaRefreshRotacionado`; `EntrarOffline_SenhaCerta`/`_SenhaErrada_Recusa`; `EntrarComBiometria_Online_Renova`; `EntrarComBiometria_SemRede_EntraOffline`; `EntrarComBiometria_ChaveInvalidada_VoltaParaSenha` (cofre fake falha com `ChaveInvalidada` → resultado `VoltarParaSenha`, `BIOMETRIA = 0`, `Esquecer` chamado); `Sair_ApagaSessaoMesmoSemRede`.
- [ ] **Step 2–4.** **Step 5: Commit** — `Adiciona login online, offline e por biometria`

---

### Task 6: Pedido, cliente e visita no aparelho

**Files:**
- Create: `src/Models/Model.Geo.pas`, `src/Models/Model.CodigoLido.pas`, `src/Services/Service.Pedido.pas`, `src/Services/Service.Cliente.pas`, `src/Services/Service.Visita.pas`
- Test: `tests/Test.Pedido.pas`, `tests/Test.Geo.pas`

**Interfaces:**
- Produces:
  - `DistanciaKm(ALat1, ALon1, ALat2, ALon2: Double): Double` (haversine, raio 6371); `TCodigoLido.Interpretar(const ATexto: string): TCodigoLido` (`'produto:12'` → `ProdutoId = 12`; dígitos → `CodigoBarras`; resto → inválido).
  - `TPedidoEmMontagem` (cliente, itens, total) com `Adicionar(AProduto; AQtd)` (repetido soma; qtd ≤ 0 → `EValidacao`), `Alterar(AIndice, AQtd)`, `Remover`, `Total: Currency`.
  - `TPedidoService.Gravar(APedido: TPedidoEmMontagem; const AObservacao: string; const AAssinatura: TBytes; const APronto: TProc<TPedido>)`: pede a posição (`ILocalizacao`, **15 s**), grava `PENDENTE` com UUID novo e local (ou sem local) e chama `APronto`; `Reabrir(AIdLocal): TPedidoEmMontagem` só para Pendente/Recusado (volta a Pendente ao regravar, **mesmo UUID**).
  - `TClienteService.Novo(...)` (documento validado, UUID, PENDENTE), `UsarMinhaLocalizacao(AIdLocal)` (marca `LOCAL_PENDENTE`), `GravarFoto(AIdLocal, AJpeg)` (`FOTO_PENDENTE`), `ListarPorDistancia(const ABusca: string; APosicao: TPosicao)`.
  - `TVisitaService.CheckIn(AClienteIdLocal; AMotivo: TMotivoVisita; const AObservacao)` (motivos `AUSENTE, SEM_NECESSIDADE, SEM_ESTOQUE, PRECO, OUTRO`).

- [ ] **Step 1: Testes que falham:** `Montagem_ItemRepetidoSoma`, `Montagem_QuantidadeZero_Recusa`, `Montagem_TotalComCentavos` (3 × 19,90 + 1 × 0,05 = 59,75); `Gravar_ComPosicao_GuardaLocal`; `Gravar_SemPosicaoNoTempoLimite_GravaSemLocal` (fake que nunca chama o callback e timeout de teste 50 ms → pedido gravado com `TemLocal = False`); `Reabrir_Enviado_Recusa`; `Reabrir_Recusado_MantemUuid`; `Distancia_SaoPauloRio` (−23,5505/−46,6333 a −22,9068/−43,1729 ≈ 357 km ± 3); `CodigoLido_QrDeProduto`/`_Ean`/`_Lixo`; `ClienteNovo_DocumentoInvalido_Recusa`; `ListarPorDistancia_MaisPertoPrimeiro_SemLocalNoFim`.
- [ ] **Step 2–4.** **Step 5: Commit** — `Adiciona pedido, cliente e visita offline`

---

### Task 7: Sincronização

**Files:**
- Create: `src/Services/Service.Sincronizacao.pas`
- Test: `tests/Test.Sincronizacao.pas`

**Interfaces:**
- Consumes: Tasks 3–6.
- Produces: `TSincronizacaoService.Create(AApi; ARepos...; AAuth)`; `Sincronizar(const AProgresso: TProc<string>): TResultadoSync` (`Enviados`, `Recusados`, `Recebidos`, `Erro: string`, `PrecisaLogin: Boolean`); `EmAndamento: Boolean` (guarda com `TInterlocked`; segunda chamada devolve `Erro = 'Sincronização já em andamento.'`).
- Ordem de envio: clientes novos (`POST /clientes` com uuid) → localização (`PUT /clientes/:id/localizacao`) e foto (`PUT /clientes/:id/foto`) → pedidos (`POST /pedidos`; pedido de cliente sem `ID_SERVIDOR` espera a próxima rodada) → visitas. 200 ou 201 → `MarcarEnviado` com o id e o `valorTotal` devolvidos; `EApiRecusa` → `MarcarRecusado(motivo)` e segue; `EApiIndisponivel` → para tudo, mantém pendentes; `EApiNaoAutorizado` → para, `PrecisaLogin = True`.
- Recebimento: `GET /clientes?desde=`, `/produtos?desde=`, `/pedidos?vendedor=eu&desde=`, `/visitas?vendedor=eu&desde=`, paginando com `limite=100`, gravando `servidorEm` da **primeira** página em `SYNC_MARCA` só depois de receber tudo daquela entidade. Sem marca → carga completa.

- [ ] **Step 1: Testes que falham** (fake HTTP roteado por método+rota): `Enviar_ClienteNovoAntesDoPedido` (ordem das chamadas); `Enviar_PedidoDeClienteSemIdServidor_Espera`; `Enviar_RecusaNaoParaAFila` (pedido 1 → 422, pedido 2 → 201; 1 Recusado com a mensagem, 2 Enviado); `Enviar_RedeCaiNoMeio_MantemPendentes`; `Enviar_ReenvioComMesmoUuid_200_NaoDuplica` (200 com o existente → Enviado, 1 registro); `Receber_UsaMarcaDoServidor` (a URL da segunda sincronização leva o `servidorEm` da primeira); `Receber_Paginado_GravaMarcaSoNoFim`; `Receber_PedidoFaturado_AtualizaNota`; `Receber_NaoSobrescrevePedidoPendente`; `Sincronizar_TokenExpiraNoMeio_RenovaESegue`; `Sincronizar_RenovacaoRecusada_ParaSemPerderPendentes` (`PrecisaLogin = True`, pendentes intactos); `Sincronizar_DuasVezesAoMesmoTempo_SoUmaRoda` (fake que segura a primeira numa `TEvent`).
- [ ] **Step 2–4.** **Step 5: Commit** — `Adiciona sincronização com a API`

---

### Task 8: Relatórios, início e mapa (serviços)

**Files:**
- Create: `src/Services/Service.Relatorio.pas`, `src/Services/Service.Inicio.pas`, `src/Infra/Infra.Mapa.pas`, `src/Infra/mapa.html` (recurso)
- Test: `tests/Test.Relatorio.pas`, `tests/Test.Mapa.pas`

**Interfaces:**
- Produces:
  - `TMotorRelatorio = (Fortes, FastReport)` (`'fortes'`, `'fastreport'`); `TRelatorioService.Gerar(ATipo: TTipoRelatorio; AInicio, AFim: TDate; APedidoIdServidor: Integer; AMotor): string` → grava em `TPath.GetCachePath` e devolve o caminho; resposta que não começa com `%PDF` → `EValidacao('A API não devolveu um PDF.')`.
  - `TInicioService.Resumo: TResumoInicio` (vendas de hoje qtd/valor, últimos 7 dias, pendentes, recusados, faturados desde a última sincronização).
  - `TMapa.Html(const AMarcadores: TArray<TMarcador>; AAtual: TPosicao): string` (Leaflet 1.9.4 de `unpkg.com`, marcadores em JSON escapado; clique navega para `forcavendas://cliente/<idLocal>`); `TMapa.IdDaUrl(const AUrl: string; out ATipo: string; out AId: Integer): Boolean`.

- [ ] **Step 1: Testes que falham:** `Gerar_PedidosFortes_UrlEArquivo` (rota `/relatorios/pedidos?inicio=2026-11-01&fim=2026-11-30&motor=fortes`, arquivo começa com `%PDF`); `Gerar_FastReport501_MensagemDaApi`; `Gerar_RespostaNaoPdf_Recusa`; `Resumo_ContaHojeEPendentes`; `Html_EscapaNomeDoCliente` (nome `Bar "do Zé" </script>` não quebra o script); `IdDaUrl_Cliente` / `_Lixo`.
- [ ] **Step 2–4.** **Step 5: Commit** — `Adiciona relatórios, resumo do início e mapa`

---

### Task 9: Plataforma — Windows e Android

**Files:**
- Create: `src/Infra/Infra.Plataforma.Windows.pas`, `src/Infra/Infra.Plataforma.Android.pas`, `src/Infra/Infra.Android.Keystore.pas` (importações JNI que o Delphi não traz), `lib/ZXing.Delphi/` (fonte + `LICENSE`)
- Test: `tests/Test.PlataformaWindows.pas`

**Interfaces:**
- Consumes: interfaces da Task 5.
- Windows: `ICofreSegredos` com **DPAPI** (`CryptProtectData`, escopo do usuário; `Abrir` chama `ASucesso` na hora); `IBiometria.Disponivel = False`; `ILeitorCodigo.Disponivel = False`; `ILocalizacao` com `TLocationSensor` (serviço de localização do Windows; sem permissão → posição inválida); `IAbrirArquivo` com `ShellExecute` (rota = `https://www.openstreetmap.org/directions?route=;<lat>,<lon>`).
- Android:
  - Cofre: par **RSA 2048** no `AndroidKeyStore` (alias `forcavendas_refresh`), `PURPOSE_DECRYPT`, `ENCRYPTION_PADDING_RSA_OAEP`, digest SHA-256, `setUserAuthenticationRequired(True)`, validade de **10 s** (`setUserAuthenticationParameters(10, AUTH_BIOMETRIC_STRONG)` no API ≥ 30; `setUserAuthenticationValidityDurationSeconds(10)` abaixo), `setInvalidatedByBiometricEnrollment(True)`. `Guardar` cifra com a chave **pública** (`OAEPParameterSpec('SHA-256', 'MGF1', MGF1ParameterSpec.SHA1, PSource.PSpecified.DEFAULT)`), sem biometria; `Abrir` mostra o `TBiometricAuth` (`BiometricStrengths = [Strong]`) e, no sucesso, decifra com a privada; `KeyPermanentlyInvalidatedException` → `ChaveInvalidada`.
  - Localização: `TLocationSensor` + permissões `ACCESS_FINE_LOCATION`/`ACCESS_COARSE_LOCATION` pedidas em tempo de uso.
  - Leitor: `TCameraComponent` (traseira) + `TScanManager` do ZXing (EAN-13, EAN-8, Code128, QR), quadro a quadro numa thread, permissão `CAMERA`; para no primeiro resultado.
  - Abrir/compartilhar PDF: `Intent ACTION_VIEW`/`ACTION_SEND` com `FileProvider` (opção *Secure File Sharing* ligada no projeto); rota: `google.navigation:q=<lat>,<lon>`, com `geo:<lat>,<lon>?q=<lat>,<lon>` se não houver app.

- [ ] **Step 1: Teste que falha** (Windows): `Dpapi_GuardaEAbreOMesmoSegredo`; `Dpapi_CifradoNaoContemOTexto`.
- [ ] **Step 2–3:** ver falhar; implementar Windows; baixar ZXing.Delphi do GitHub (`Spelt/ZXing.Delphi`) numa pasta nova, conferir a licença Apache 2.0, copiar só `Lib/` + `LICENSE` para `lib/ZXing.Delphi` e anotar o commit no README; implementar Android.
- [ ] **Step 4: Verificar** — testes verdes; app compila Win64 e **Android64** sem erro.
- [ ] **Step 5: Commit** — `Adiciona recursos de aparelho no Windows e no Android` (ZXing num commit próprio antes: `Adiciona ZXing.Delphi em lib`).

---

### Task 10: Telas — estrutura, login, configurações e sincronizar

**Files:**
- Create: `src/Views/View.Principal.{pas,fmx}` (`TMultiView` com cabeçalho do vendedor; itens Início, Clientes, Produtos, Pedidos, Mapa, Visitas, Relatórios, Sincronizar, Configurações; gaveta no Android, painel fixo no Windows — `Mode = Drawer`/`Panel` por plataforma), `View.Login`, `View.Configuracoes`, `View.Sincronizar`, `src/Views/Estilos/{Claro,Escuro}.style`, `src/Controllers/Controller.{Auth,Sincronizacao,Config}.pas`, `src/Infra/Infra.Tema.pas`, `src/Infra/Infra.Async.pas`
- Test: `tests/Test.Tema.pas`

**Interfaces:** `TTema = (Sistema, Claro, Escuro)` gravado em `CONFIG`; `TemaEfetivo(ATema; ASistemaEscuro: Boolean): TTema` (testado). `ExecutarAsync(AAcao, ASucesso, AErro)` (TTask + `TThread.Queue`, como no cliente VCL).

- Login conforme o esboço: usuário, senha, chave "Entrar com biometria nas próximas vezes" (só onde `IBiometria.Disponivel`), link do servidor (URL editável, gravada em `CONFIG`); próximos acessos com biometria: "Entrar com biometria", "Usar senha", "Trocar de usuário"; sem API: "Entrar offline" / "Tentar de novo".
- Sincronizar: contagem por tipo pendente, "Sincronizar agora" (assíncrono, progresso), resultado da última, lista de recusados com motivo. Disparos automáticos: ao entrar online e ao gravar pedido com conexão.
- Configurações: URL da API, motor padrão de relatório, tema, biometria liga/desliga, Sair (confirma se houver pendências: "Há N registros não enviados. Sair apaga esses dados do aparelho.").

- [ ] **Step 1:** teste `TemaEfetivo_*` (3 casos) falhando → implementar → verde.
- [ ] **Step 2: Prova na tela (Windows)** — robô de prints no scratchpad (como o `PrintsFV` do cliente VCL, com `MakeScreenshot` do FMX) contra a API real: login, login offline (API parada), principal com o menu, sincronizar com resultado, configurações em tema claro e escuro. Expected: telas como os esboços, sem texto cortado.
- [ ] **Step 3: Commit** — `Adiciona login, menu, sincronização e configurações`

---

### Task 11: Telas — clientes, produtos e visitas

**Files:** `View.Clientes`, `View.ClienteDetalhe`, `View.ClienteNovo`, `View.Produtos`, `View.LeitorCodigo` (frame da câmera, só Android), `View.Visitas`, `Controller.{Cliente,Produto,Visita}.pas`

- Clientes: lista com busca (nome, CPF/CNPJ), por distância quando há posição (mostra "1,2 km"); detalhe com dados, foto da fachada (botão só no Android, com a ação padrão `TTakePhotoFromCameraAction`; a foto é reduzida para no máximo 1280 px e gravada em JPEG qualidade 80, abaixo dos 500 KB que a API aceita), "Usar minha localização", "Novo pedido", "Check-in", "Rota"; novo cliente com documento validado na hora.
- Produtos: busca por nome ou código, botão câmera só no Android; preço e estoque com "atualizado em".
- Visitas: check-in (cliente, motivo em lista com os 5 textos do spec: comprador ausente, sem necessidade, sem estoque, preço, outro; observação; local automático) e lista.

- [ ] **Step 1: Prova na tela (Windows)** com o robô: as três listas com dados sincronizados, detalhe de cliente, novo cliente com documento inválido mostrando o erro, check-in gravado e listado. Expected: sem erro; o check-in aparece como pendente e vai na próxima sincronização.
- [ ] **Step 2: Commit** — `Adiciona telas de clientes, produtos e visitas`

---

### Task 12: Telas — pedido em 3 passos, assinatura e lista de pedidos

**Files:** `src/Views/Componentes/Comp.Assinatura.pas` (componente sobre `TPaintBox` com `TPathData`; `Limpar`, `Vazia: Boolean`, `ComoPng(ALargura, AAltura: Integer): TBytes`), `View.PedidoNovo` (`TTabControl` com 3 abas: Cliente → Itens → Conferir), `View.Pedidos`, `View.PedidoDetalhe`, `Controller.Pedido.pas`
- Test: `tests/Test.Assinatura.pas`

- Passo 1: busca, mais próximos primeiro, "+ Novo cliente". Passo 2: busca/código/câmera, −/+, total ao vivo. Passo 3: resumo, mapinha do local (Leaflet com 1 marcador), observação, assinatura, "Gravar pedido".
- Pedidos: lista com a situação (`SituacaoTela`); Pendente/Recusado abre para editar e reenviar; detalhe mostra "Preço confirmado pela API: R$ …" quando `ValorConfirmado` ≠ `ValorTotal`.

- [ ] **Step 1: Testes que falham:** `Assinatura_Vazia_SemTracos`; `Assinatura_ComPng_GeraPngValido` (2 traços → bytes começam com `89 50 4E 47`, decodifica com `TBitmap.LoadFromStream` no tamanho pedido).
- [ ] **Step 2–3:** implementar; verde.
- [ ] **Step 3: Prova na tela (Windows)** com o robô: pedido completo (cliente, 2 itens, assinatura desenhada pelo robô, gravar), lista com "Pendente de envio", sincronizar, lista com "Enviado", faturar pela API (Python) e sincronizar → "Faturado (NF-e …)". Expected: o pedido aparece no cliente VCL com Origem "App", vendedor e assinatura.
- [ ] **Step 4: Commit** — `Adiciona pedido em 3 passos com assinatura`

---

### Task 13: Telas — início, mapa e relatórios

**Files:** `View.Inicio` (TeeChart: barras dos últimos 7 dias; cartões de vendas de hoje e avisos), `View.Mapa` (`TWebBrowser`; alterna Clientes/Pedidos/Visitas; cartão com distância, "Novo pedido", "Rota"; sem internet: "O mapa precisa de internet."), `View.Relatorios` (4 relatórios, período, seletor Fortes/FastReport com o padrão das Configurações, "Gerar PDF" → abre; no Android também "Compartilhar"), `Controller.{Inicio,Mapa,Relatorio}.pas`

- [ ] **Step 1: Prova na tela (Windows)** com o robô e a API real: início com dados de 7 dias, mapa com marcadores (esperar o Leaflet carregar) e clique num marcador abrindo o cartão, os 4 relatórios nos dois motores gerando PDF (conferir `%PDF` no arquivo). Expected: tudo sem erro.
- [ ] **Step 2: Commit** — `Adiciona início, mapa e relatórios`

---

### Task 14: Android no celular

- [ ] **Step 1:** **Pedir ao Kauê** para ligar o celular por USB com a depuração ativada e liberar a porta 9000 no firewall; conferir com `adb devices`. Configurar no app a URL `http://<IP do PC>:9000`.
- [ ] **Step 2:** build `Android64` + deploy (`msbuild /t:Build;Deploy`), `adb install -r`, `adb logcat` filtrado no app.
- [ ] **Step 3: Roteiro no aparelho** (o Kauê toca na tela onde o robô não alcança — biometria e câmera exigem pessoa): login com senha + ligar biometria; fechar e entrar por biometria; modo avião → entrar por biometria offline, gravar pedido com GPS e assinatura; voltar a rede → sincronizar; câmera lendo o EAN `7891000000014` e um QR `produto:2`; mapa com posição atual; rota abrindo o Maps; relatório em PDF aberto e compartilhado; tema escuro. Expected: cada passo funciona; falhas viram correção com teste antes de seguir.
- [ ] **Step 4: Prints do Android** — `adb exec-out screencap -p > docs/screenshots/android-<tela>.png` (login, menu, pedido conferir, mapa, leitor, relatórios).
- [ ] **Step 5: Commit** — `Valida o app no Android` (com as correções que surgirem em commits próprios).

---

### Task 15: Documentação e ecossistema

**Files:** `README.md` do app; READMEs da API, do emissor e do cliente VCL (seção de ecossistema com o ciclo pedido → NF-e); `docs/screenshots/*`

- [ ] **Step 1:** README do app no padrão dos outros: ecossistema com diagrama (Mermaid) app → API → cliente VCL → emissor → API → app; funcionalidades; prints Windows e Android; como executar (API, URL, Android: cleartext e IP da rede, firewall); arquitetura; segurança (PBKDF2, Keystore com RSA e biometria, DPAPI, UUID); migrações; testes; ZXing (licença e commit); roadmap.
- [ ] **Step 2:** os outros três READMEs passam a citar o app com link para `delphi-fmx-forca-vendas` (troca o "em construção").
- [ ] **Step 3: Suíte** verde; app Win64 e Android64 compilando.
- [ ] **Step 4: Commits** — `Documenta o app Força de Vendas` (no app) e `Atualiza o ecossistema com o app Força de Vendas` (em cada um dos outros três, branch próprio).

---

## Decisão a confirmar antes de executar

O spec pede **BiometricPrompt com `CryptoObject`**. O componente de biometria do Delphi 13 (`TBiometricAuth`) não aceita `CryptoObject`, e há um problema de fundo: o refresh token **muda a cada renovação**. Com uma chave que exige biometria para cifrar, cada renovação no meio do uso deixaria guardado um token já revogado, e o próximo login por digital faria a API derrubar a sessão (proteção contra reuso).

O plano usa um **par RSA no Keystore**: a chave pública cifra o token novo a qualquer momento (sem digital), e só a chave privada — que decifra — exige biometria forte, válida por 10 s depois da digital e invalidada se uma digital nova for cadastrada. O token continua ilegível sem a digital do dono, e a rotação funciona.
