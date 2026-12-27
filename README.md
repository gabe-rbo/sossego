# Sossego

Uma biblioteca de jogos leves para Mac com Apple Silicon. Nativa em SwiftUI, sem internet, sem anúncios
e sem dependências externas. "Sossego" é um nome provisório.

Requer macOS 26 ou mais novo e, para compilar, o Xcode 26 ou mais novo.

```bash
scripts/jogos run
```

- [Como adicionar um jogo](docs/COMO-ADICIONAR-UM-JOGO.md)
- [Catálogo proposto](docs/CATALOGO.md)

## Estrutura

| Pasta | Papel |
| --- | --- |
| `Sources/SuiteCore` | Contrato das regras, histórico, sorteio reproduzível, arquivos salvos |
| `Sources/CardCore` | Cartas e baralhos |
| `Sources/SuiteUI` | Moldura dos jogos, sessão, tabuleiro, cores |
| `Sources/CardUI` | Desenho das cartas e mesa |
| `Sources/GameCatalog` | Lista de jogos, gerada na compilação |
| `Sources/SuiteApp` | Janela, biblioteca e menus |
| `Games/<Nome>` | Um jogo: `Rules`, `UI` e `Tests` |
