# Shogi

_O xadrez japonês, com peças que mudam de lado._

Um tabuleiro de 9 por 9, contra o computador ou a dois, com ideogramas ou letras nas peças e vantagens para igualar forças.

## Regras

- As peças claras jogam para cima e fazem o primeiro lance; as escuras jogam para baixo. Com vantagem, começam as escuras.
- Vence quem deixar o **rei** adversário sem escapatória. Quem não tem nenhum lance legal também perde.
- Todas as peças capturam do mesmo jeito que andam:

| Peça | Letra | Anda | Promovida |
| --- | --- | --- | --- |
| Rei 玉 | R | uma casa em qualquer direção | não promove |
| Torre 飛 | T | em linha reta, quantas casas quiser | ganha uma casa na diagonal |
| Bispo 角 | B | na diagonal, quantas casas quiser | ganha uma casa em linha reta |
| Ouro 金 | O | uma casa em linha reta ou para a frente na diagonal | não promove |
| Prata 銀 | Pr | uma casa na diagonal ou para a frente | anda como ouro |
| Cavalo 桂 | C | pula duas casas para a frente e uma para o lado | anda como ouro |
| Lança 香 | L | para a frente, quantas casas quiser | anda como ouro |
| Peão 歩 | P | uma casa para a frente | anda como ouro |

- **Promoção:** nas três linhas do fundo do adversário, ao entrar, andar ou sair, a peça pode ser virada. É obrigatório quando ela não teria mais para onde ir.
- **Peças na mão:** o que você captura fica com você, sem promoção. Em vez de andar, ponha uma delas em qualquer casa vazia.
- **Limites ao pôr:** um peão não entra na coluna em que você já tem outro não promovido e não pode dar o mate. Peão, lança e cavalo não entram onde nunca mais andariam.
- **Repetição:** a mesma posição, com as mesmas mãos e a mesma vez, pela quarta vez é empate. Se um dos lados só deu xeques nesse tempo, ele perde.
- **Rei que entra:** vence quem, na sua vez e fora de xeque, tiver o rei e mais dez peças nas três linhas do fundo do adversário e somar 28 pontos, ou 27 para as peças escuras. Contam essas peças e as da mão: torre e bispo valem 5, as outras 1. O jogo reconhece sozinho.
- Depois de 500 lances, é empate.

## Controles

- Clique em uma peça, do tabuleiro ou da sua mão, e depois no destino, ou arraste. Clicar em uma peça do adversário mostra aonde ela vai.
- No teclado, use as **setas** e **Espaço**; as mãos ficam nas colunas ao lado do tabuleiro. **Esc** desmarca.
- Ao promover, clique na peça ou aperte **P** ou **Espaço** para promover e **M** para manter.
- Em **Aparência**, na barra de ferramentas, escolha ideogramas, letras ou os dois, e vire o tabuleiro.

## Opções

| Opção | Escolhas | Padrão |
| --- | --- | --- |
| Adversário | Computador, Duas pessoas (no mesmo Mac) | Computador |
| Nível | Iniciante a Mestre | Casual |
| Vantagem | Nenhuma, Uma lança, Bispo, Torre, Torre e lança, Duas, Quatro, Seis, Oito ou Dez peças | Nenhuma |
| Quem começa, ou quem dá a vantagem | Você, O computador, Sortear | Você |
| Rei que entra vence por pontos | ligado ou desligado | ligado |

**Vantagem:** o jogador mais forte começa sem essas peças, que não entram no jogo, e faz o primeiro lance.

## Computador

Os níveis, do mais fácil ao mais difícil: **Iniciante**, **Casual** (padrão), **Intermediário**, **Forte** e **Mestre**. Os mais fortes enxergam mais lances à frente e escolhem com mais rigor. O Forte e o Mestre também procuram mates longos, feitos só de xeques.

## Em sala, cada um no seu Mac

Dá para jogar contra outra pessoa no mesmo Wi-Fi, e cada uma vê as próprias peças embaixo.

Como abrir e entrar em uma sala: [Jogar em sala](../../docs/COMO-USAR.md#jogar-em-sala).

## Salvar, desfazer e som

A partida é salva sozinha a cada jogada e continua de onde parou. **Desfazer** (⌘Z) e **Refazer** (⇧⌘Z) funcionam sem limite.

O que é igual em todos os jogos, como atalhos, som e recomeço, está em [Como usar](../../docs/COMO-USAR.md).

---

Família: Tabuleiro. [Todos os jogos](../../README.md#jogos)
