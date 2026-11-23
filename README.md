# delphi-fmx-forca-vendas

App **FireMonkey** de força de vendas para o vendedor externo, rodando no **Windows e no Android**: trabalha offline com SQLite, sincroniza com a [delphi-horse-api](https://github.com/kauelessa/delphi-horse-api) e usa GPS, câmera, biometria, mapa, assinatura do cliente e relatórios em PDF.

> 🚧 Em construção. O plano de implementação está em [`docs/superpowers/plans`](docs/superpowers/plans) e os esboços aprovados das telas em [`docs/esbocos`](docs/esbocos).

## 🔗 Ecossistema

Pedido nasce no app (na rua, até sem internet) → é gerido no [delphi-vcl-client](https://github.com/kauelessa/delphi-vcl-client) → vira NF-e no [delphi-emissor-nfe](https://github.com/kauelessa/delphi-emissor-nfe) → o app mostra "Faturado na NF-e 123".

## 🧱 Tecnologias

| Item | Versão / Ferramenta |
|---|---|
| Linguagem | Delphi 13 (Object Pascal) — FireMonkey |
| Plataformas | Windows (Win64) e Android (Android64, 9+) |
| Banco local | SQLite via FireDAC |
| Testes | DUnitX |

## 👤 Autor

**Kauê Lessa** — Desenvolvedor Delphi Sênior
