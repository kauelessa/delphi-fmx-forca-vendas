# CLAUDE.md

Instruções para o Claude Code neste repositório.

## Sobre o projeto

App **FireMonkey** de força de vendas para o vendedor externo, rodando no **Windows e no Android** (sem iOS). Trabalha offline com SQLite e sincroniza com a [`delphi-horse-api`](https://github.com/kauelessa/delphi-horse-api). Fecha o ecossistema do portfólio de Kauê Lessa (Desenvolvedor Delphi Sênior): pedido nasce no app → é gerido no [cliente VCL](https://github.com/kauelessa/delphi-vcl-client) → vira NF-e no [emissor](https://github.com/kauelessa/delphi-emissor-nfe) → o app mostra "Faturado na NF-e 123". O código deve ser limpo e servir de vitrine de boas práticas.

## Ambiente

- Delphi / RAD Studio 13 (Enterprise para compilar Android), FMX, alvos **Win64** e **Android64** (Android 9+, `minSdkVersion` 28). O Claude Code edita `.pas`, `.dpr`, `.dproj`, `.fmx`, `.res`, scripts SQL e documentação pelo VS Code.
- Unit nova entra no `uses` do `.dpr` **e** no `.dproj` (app e testes).
- Codificação: `.pas`/`.dpr` com caractere não ASCII em **UTF-8 com BOM** e CRLF. Nos `.fmx`, acentos como `#nnn`. Scripts SQL em UTF-8 sem BOM, CRLF.
- Para usar online, a API precisa estar no ar (padrão `http://localhost:9000`; no celular, o IP do PC na rede local).

## Interface (UI)

- Componentes FMX padrão, TeeChart (FMXTee) e ZXing.Delphi (`lib/`). Nada de DevExpress (é VCL).
- Navegação por `TMultiView` (gaveta no Android, painel fixo no Windows); temas claro e escuro pela paleta própria de `View.Estilo`.
- Recurso só do Android (biometria, câmera) some da tela no Windows, sempre com caminho equivalente (senha, digitar o código).
- Nenhuma chamada à API na thread da tela: `ExecutarAsync` (`Infra.Async`).
- Esboços aprovados em `docs/esbocos/`.

## Segurança (obrigatório)

- **Nunca** guardar a senha no aparelho: só hash PBKDF2-HMAC-SHA256 (sal de 16 bytes, 100 000 iterações) para o login offline.
- Refresh token só cifrado: Android Keystore (par RSA; o app pede biometria forte antes de decifrar, mas a chave em si não exige a digital), Windows DPAPI.
- Nunca versionar credenciais, chaves, CNPJ/IE ou dados reais. Dados de exemplo sempre fictícios.
- Todo registro criado no app tem `UUID`: reenvio nunca duplica, e nada sai do SQLite antes de a API confirmar.

## Banco local e migrações

- SQLite via FireDAC, criado e atualizado pelo próprio app (`Infra.Migracao`): os scripts de `database/` vão embutidos como recurso (`database/ForcaVendasBanco.rc`) e cada script aplicado fica em `SCHEMA_VERSAO`.
- **Nunca altere um script já versionado**: mudança vai num script novo com o próximo número, registrado no `.rc` e na constante `SCRIPTS`.
- Ao adicionar um script, atualize a tabela de Migrações do `README.md`.

## Arquitetura

Camadas, em `src/`:

- `Views/` — telas montadas em código sobre `TTela` (só `View.Principal` tem `.fmx`). Apenas interface: sem SQL e sem HTTP.
- `Controllers/` — `Controller.App`: ponto único que monta banco, API e serviços; as telas usam os Services por ele.
- `Services/` — regras do app: pedido, sincronização, autenticação, relatórios.
- `Repositories/` — único lugar com SQL/FireDAC. Sempre parâmetros.
- `Models/` — entidades e DTOs.
- `Infra/` — conexão SQLite, migração, cliente da API (`IHttpTransporte`), plataforma (`Infra.Plataforma`: GPS, câmera, biometria, cofre, abrir arquivo), configuração.

Interfaces nas fronteiras para testar com DUnitX.

## Padrões de código

- Units `<Camada>.<Entidade>.pas`; classes `T`, interfaces `I`, campos `F`, parâmetros `A`, locais `L`.
- Domínio em português; termos técnicos podem ficar em inglês.
- Liberar objetos com `try..finally` ou interfaces com contagem de referência.
- Valores monetários com `Currency`; JSON sempre com ponto decimal.

## Testes

- DUnitX em `tests/` (Win64), com SQLite em memória, `THttpFake` e fakes de plataforma. Regras de pedido, sincronização e autenticação sempre com teste.

## Git

- Commits pequenos, em português, no imperativo: `Adiciona tela de pedidos`, `Corrige envio de visitas`.
- Ao concluir uma funcionalidade, marcar o item no roadmap do `README.md` e adicionar prints em `docs/screenshots/`.
