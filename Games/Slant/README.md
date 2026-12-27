# Diagonais

_Trace uma diagonal em cada casa sem fechar nenhum laço._

Preencha cada casa com uma diagonal, seguindo os números dos cantos e sem fechar laços. Todo tabuleiro tem **uma solução só** e sai sem precisar de chute.

## Regras

- Trace em **cada casa** uma diagonal: descendente (`\`) ou ascendente (`/`).
- O número em um cruzamento diz exatamente **quantas diagonais tocam** aquele ponto.
- Cruzamentos sem número aceitam qualquer quantidade.
- As diagonais **nunca podem formar um laço** fechado.

## Controles

- Clique em uma casa para alternar entre vazia, `\` e `/`.
- Clique com o botão direito para alternar no sentido contrário: vazia, `/` e `\`.
- No teclado, use as setas e **Espaço** para alternar.
- As teclas `\` ou **Z** traçam a descendente; `/` ou **X**, a ascendente. Repetir a mesma tecla apaga.
- **Delete** (apagar) limpa a casa.
- **Dica** (tecla **H**) explica o próximo passo. Peça outra vez para aplicá-lo.

## Opções

| Opção | Escolhas | Padrão |
| --- | --- | --- |
| Tamanho | 6 × 6, 9 × 9, 13 × 13 | 6 × 6 |
| Dificuldade | Fácil, Médio, Difícil | Fácil |

## Dificuldade

O tamanho muda quanto tempo leva; a dificuldade muda o raciocínio que o tabuleiro exige.

- **Fácil.** Basta olhar um número de cada vez e não fechar laços.
- **Médio.** Também é preciso combinar dois números vizinhos.
- **Difícil.** Também é preciso supor uma única diagonal e seguir as consequências diretas até um absurdo. Nunca se faz uma suposição dentro de outra.

## Para começar bem

- Um 4 e um 0 no meio decidem as quatro casas em volta.
- No canto do tabuleiro, qualquer número já decide a casa.

## Salvar, desfazer e som

A partida é salva sozinha a cada jogada e continua de onde parou. **Desfazer** (⌘Z) e **Refazer** (⇧⌘Z) funcionam sem limite.

O que é igual em todos os jogos, como atalhos, som e recomeço, está em [Como usar](../../docs/COMO-USAR.md).

---

Família: Lógica. [Todos os jogos](../../README.md#jogos)
