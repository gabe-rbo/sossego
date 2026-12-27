# Go

_Cerque mais território que o adversário, pedra por pedra._

Cerque território em um tabuleiro de 9, 13 ou 19 linhas, com contagem chinesa.

## Regras

- Vence quem terminar com mais **pontos**. Cada um põe uma pedra por vez nos **cruzamentos** das linhas; as pretas começam e as pedras não andam.
- **Liberdades** são os cruzamentos vazios ligados por uma linha a uma pedra. Pedras vizinhas da mesma cor formam um **grupo** e dividem as liberdades.
- **Captura:** um grupo que perde a última liberdade sai do tabuleiro.
- **Ko:** não vale jogada que repita uma posição que o tabuleiro já teve. Na prática, não dá para recapturar na hora uma pedra que acabou de capturar a sua.
- **Suicídio é proibido:** não se pode jogar onde a própria pedra ficaria sem liberdades, a não ser que a jogada capture.
- Quando não houver mais o que ganhar, **passe**. Depois de duas passadas seguidas vem a contagem.
- **Contagem por área** (regras chinesas): valem as pedras vivas no tabuleiro mais os pontos vazios que só uma cor cerca. As pedras mortas saem antes de contar.
- **Komi:** pontos extras das brancas por jogarem depois. O meio ponto evita empate.
- **Vantagem:** as pretas podem começar com pedras já postas; então as brancas jogam primeiro e o komi é de meio ponto.
- **Dica:** comece pelos cantos, depois as laterais, por último o centro.

## Controles

- Clique em um cruzamento para pôr a pedra.
- Use as **setas** para mover o cursor e **Espaço** para jogar. **P** passa e **D** desiste.
- Na contagem, clique em um grupo (ou **Espaço**) para trocar entre vivo e morto. **Return** aceita o resultado e **C** volta a jogar.
- O anel tracejado marca grupos com **uma liberdade só**. O botão **Marcar pedras em perigo**, na barra de ferramentas, liga e desliga.
- O ponto vermelho marca a última pedra posta.

## Opções

| Opção | Escolhas | Padrão |
| --- | --- | --- |
| Tabuleiro | 9 por 9, 13 por 13, 19 por 19 | 9 por 9 |
| Adversário | Computador, Duas pessoas (no mesmo Mac) | Computador |
| Nível | Iniciante a Mestre | Casual |
| Suas pedras | Pretas, Brancas, Sortear | Pretas |
| Komi | em **Ajustar…**: 0,5; 5,5; 6,5; 7,5 | 7,5 |
| Pedras de vantagem | em **Ajustar…**: Nenhuma ou de 2 a 9 (até 5 no 9 por 9) | Nenhuma |

## Computador

Os níveis, do mais fácil ao mais difícil: **Iniciante**, **Casual** (padrão), **Intermediário**, **Forte** e **Mestre**. Os mais fortes simulam mais partidas e usam palpites aprendidos em partidas do computador contra ele mesmo. Os mais fracos às vezes jogam só o que parece natural.

## Em sala, cada um no seu Mac

Dá para jogar contra outra pessoa no mesmo Wi-Fi.

Como abrir e entrar em uma sala: [Jogar em sala](../../docs/COMO-USAR.md#jogar-em-sala).

## Salvar, desfazer e som

A partida é salva sozinha a cada jogada e continua de onde parou. **Desfazer** (⌘Z) e **Refazer** (⇧⌘Z) funcionam sem limite.

O que é igual em todos os jogos, como atalhos, som e recomeço, está em [Como usar](../../docs/COMO-USAR.md).

---

Família: Tabuleiro. [Todos os jogos](../../README.md#jogos)
