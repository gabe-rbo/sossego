# Como adicionar um jogo

Cada jogo é uma pasta em `Games/`. Nada fora dela precisa mudar: o app descobre as pastas durante a
compilação, então várias pessoas podem trabalhar ao mesmo tempo sem conflito.

## 1. Criar

```bash
scripts/jogos new Torres
```

O nome usa só letras e números, sem acento, e começa com maiúscula. O comando copia um jogo pequeno
que já funciona (apagar lâmpadas em uma grade). Mantenha os nomes dos tipos e troque `Options`, `State`,
`Move`, a tela e os testes pelos do seu jogo:

| Pasta | O que contém | Depende de |
| --- | --- | --- |
| `Games/Torres/Rules/` | Regras, gerador, solucionador, adversário | `SuiteCore`, `CardCore` |
| `Games/Torres/UI/` | Tela, textos e ilustração | tudo acima, `SuiteUI`, `CardUI` |
| `Games/Torres/Tests/` | Testes das regras | regras e `SuiteTestSupport` |

O alvo da interface precisa declarar `public enum TorresModule: GameModule`. O `id` em `GameInfo` é o
nome do arquivo salvo, então não mude depois de publicado.

## 2. Escrever as regras

Implemente `GameRules` em `Rules/`, sem importar interface (o script recusa).

- `State` é a posição completa, um valor `Codable`. Se há sorteio durante a partida, guarde um
  `SeededGenerator` dentro dele.
- `Move` é um gesto inteiro. Pintar dez casas em um arrasto é uma jogada só, para desfazer de uma vez.
- `applying` devolve `nil` para jogada ilegal e é a única autoridade sobre legalidade.
- `status` sai das regras do jogo, nunca da comparação com uma solução guardada.
- `newGame` depende só de `options` e `seed`. Use `SeededGenerator`, nunca `random()` ou `shuffled()`
  da biblioteca padrão. Laços longos chamam `try Task.checkCancellation()`.
- Mudou o formato ou o sentido de `State`, `Move` ou `Options`? Aumente `rulesVersion`. Partidas antigas
  são descartadas, sem conversão.

- Não deixe o resultado depender da ordem de um `Set` ou `Dictionary`: ela muda a cada execução. Fixe em um
  teste o tabuleiro exato de uma semente, como `seedIsStableForever` no Akari.

Desfazer, refazer, salvar, continuar e recomeçar vêm prontos.

Em jogos contra adversários, desfazer não pode servir para espiar. Diga em `reveals` quais jogadas mostraram ao
jogador algo que estava escondido, e desfazer e recomeçar param ali:

```swift
static func reveals(_ move: Move, from old: State, to new: State) -> Bool
```

Vale para jogadas de qualquer autor: a carta comprada do monte, a resposta do adversário, a mão do parceiro que
apareceu, o fim da rodada. Compare `old` e `new` quando a revelação for consequência da jogada. A função é chamada
ao desenhar a tela, então deve ser barata. O padrão é `false`: em paciências, quebra-cabeças e jogos sem nada
escondido, desfazer é livre. `Games/Buraco` é o exemplo, e `checkRules` confere o limite.

### Código dividido entre jogos parecidos

Um solucionador de quadrado latino serve a vários jogos. Crie `Kits/LatinKit/Sources/` (e `Tests/`) e
escreva `LatinKit` em `Games/<Jogo>/Kits.txt` de cada jogo que o usa, um kit por linha. O nome termina em
`Kit`. Também não é preciso editar nenhum arquivo comum. Rode os testes dele com
`scripts/jogos test LatinKit`.

### Quebra-cabeças com solução única

Copie a estrutura de `Games/Akari`. Um tabuleiro só é aceito se a unicidade foi **provada**. Se a busca
estourar o limite de nós, o resultado é "não provado" e o tabuleiro é rejeitado. A dificuldade é a técnica
mais fraca que resolve o tabuleiro sem adivinhar. Confira o solucionador contra uma força bruta
independente, escrita nos testes, em milhares de tabuleiros pequenos.

### Jogos com adversário

Implemente `MultiplayerRules` e um `ComputerPlayer`, como em `Games/Chess`. O computador recebe só a
`Observation` do lugar dele. Em jogos de cartas, ela não pode conter mãos alheias, a ordem do monte nem o
gerador.

Todo jogo contra o computador tem os cinco níveis de `ComputerLevel`, de Iniciante a Mestre. Na tela, use
`OpponentPicker` (computador ou duas pessoas) ou `LevelPicker` (só o nível, como no buraco). Um nível mais
alto joga melhor, nunca espia. Prove a escala com um torneio nos testes, como `eachLevelBeatsThePrevious`
no xadrez. Em jogos de sorte, use mais partidas e troque os lugares com a mesma distribuição de cartas.

Buscas verificam `Task.isCancelled`. Nos testes, limite por nós; no app, por tempo.

### Regras personalizáveis

Se o jogo tem várias formas de jogar, `Options` ganha **um campo por regra**, e não um campo "variante".
As variantes conhecidas são valores prontos desse tipo. Na tela, `PresetPicker` escolhe uma delas e mostra
"Personalizado" quando o jogador muda uma regra. Use `applying` para preservar o que não é regra, como o
nível do computador e o número de jogadores:

```swift
PresetPicker(selection: options, presets: [("Fechado", .closed), ("Aberto", .open)],
             applying: { current, preset in preset.with(level: current.level, players: current.players) })
```

As últimas opções escolhidas ficam guardadas por jogo. Teste cada regra ligada e desligada.

### Jogos em tempo real

Defesa de torres, arcade e afins implementam `RealtimeRules` no lugar de `GameRules`.

- `tick` avança um passo fixo, 60 por segundo. Nunca consulte o relógio nem o tamanho da tela: velocidades e
  posições são em casas e passos.
- `apply` recebe a ação do jogador entre dois passos.
- O mesmo começo com as mesmas ações nos mesmos passos dá o mesmo resultado. Prove isso em um teste, e
  confira também que salvar no meio e continuar termina igual. `Tests/SuiteCoreTests` tem um exemplo.
- Com `acceptsInputWhilePaused`, dá para agir em pausa. Nesse caso o botão Continuar fica só na barra de
  ferramentas, para não cobrir o campo.
- Não há desfazer. O arquivo salvo é a posição, gravada a cada 10 segundos e ao pausar ou sair.
- `State` é copiado a cada quadro: prefira vetores de `struct` pequenos. Centenas de inimigos cabem bem.

Na tela, use `RealtimeSession` e `RealtimeScaffold`, que trazem relógio, pausa e velocidade (`speeds`). O jogo
se pausa quando a janela perde o foco ou um menu abre, e aí não gasta nada. Desenhe tudo em um só `Canvas`,
usando a fração do próximo passo para suavizar o movimento. Não crie uma view por inimigo.

Para o jogo ficar leve:

- `session.run` muda 60 vezes por segundo. Leia-o só dentro de `board`. No resto da tela use `status`,
  `options`, `hasRun` e `isRunning`, ou a barra de ferramentas inteira será refeita a cada quadro.
- Fundo que não muda vai em um `Canvas` separado, atrás do que se move, em uma view `Equatable` que não recebe
  a posição.
- Mouse, teclado e foco também custam se forem refeitos a cada quadro. Faça a view do tabuleiro receber só a
  `session`, sem ler `session.run` no `body`, e ponha dentro de um `Live` cada parte que muda:

  ```swift
  ZStack {
      Live(session) { state, progress in Canvas { context, _ in desenha(state, progress, &context) } }
      Live(session) { state, _ in Placar(pontos: state.score).equatable() }
  }
  .onKeyPress(phases: [.down, .up], action: handle)
  ```

  No Arraial isso baixou o uso de CPU de 48% para cerca de 30% de um núcleo na mesma onda.
- Uma cor de `Theme` ou `Color(light:dark:)` procura a aparência do sistema a cada preenchimento. Se o `Canvas`
  é refeito a cada quadro e pinta muitas formas, resolva cada cor uma vez no começo do quadro e use o resultado:

  ```swift
  let paper = context.resolve(.color(Theme.cell))
  for piece in pieces { context.fill(piece.path, with: paper) }
  ```

- Botões de vidro custam caro para refazer. Deixe-os fora do `Live` que mostra os pontos. No Bondes, isso e as
  cores resolvidas baixaram o uso de 32% para 15% de um núcleo.
- Meça jogando e compare com o Quebra-muro na mesma hora e no mesmo Mac. A porcentagem sozinha engana: o Mac
  muda a velocidade do processador conforme a carga, e o mesmo jogo já deu 11% e 31%.

Para medir sem tomar a frente da tela, abra a cópia de teste direto no jogo e deixe o relógio andar em segundo
plano:

```bash
open -g -n .build-torres/Sossego.app --args -AbrirJogo torres -RodarEmSegundoPlano YES
```

Uma partida salva abre pausada; sem partida salva, começa uma nova.

### Cartas

`[Card].decks(2, jokersPerDeck: 2)` dá as 108 cartas do buraco, todas distintas. A carta não sabe se é
curinga de jogo: no buraco o 2 também é, e isso pertence às regras.

### Testes

`checkRules` joga partidas ao acaso e confere determinismo, desfazer, refazer e salvar. A função `choose`
que você passa precisa sortear uma jogada **legal**, ou devolver `nil` para parar; `invariant` é conferida em
toda posição:

```swift
try checkRules(TorresRules.self, seed: 7,
               choose: { state, random in random.element(of: TorresRules.legalMoves(in: state)) },
               invariant: { state in #expect(state.cards.count == 52) })
```

Para montar posições específicas nos testes, dê a `State` um `public init` que recuse as impossíveis.

### Peças prontas

| Tipo | Para que serve |
| --- | --- |
| `GridPoint(linha, coluna)`, `GridDirection` | Casa e direção; `moved`, `path(to:)` |
| `GridSize(rows:columns:)` | `points`, `contains`, `neighbors(of:)`, `index` e `point` |
| `SeededGenerator` | `int(below:)`, `shuffled`, `element(of:)`, `chance(_:in:)` |
| `Card`, `Suit`, `Rank` | Cartas; `[Card].decks(_:jokersPerDeck:)`, `sortedForHand()` |

## 3. Escrever a tela

Use `GameScaffold`, que já traz barra de ferramentas, menus, novo jogo, ajuda, espera e resultado.
Você passa o subtítulo (`caption`), o texto do fim (`result`), o tabuleiro (`board`) e as linhas do formulário
(`optionsForm`, que pode faltar se o jogo não tem opções).

- Tabuleiros retangulares: `GridBoard`, com desenho em `Canvas`, ponteiro, teclado e VoiceOver.
- Cartas: `CardTable`, com arrasto, clique e animação. Copie `Games/Klondike`.
- Dicas: faça a dica seguir `PuzzleHint` e use `HintAssistant` com `.hints(...)` no tabuleiro e
  `.hintButton(...)` por fora de `GameScaffold`, como no Akari.
- Pintar arrastando: junte as casas com `GridPoint.path(to:)` e jogue uma vez só no fim.
- **Liquid Glass só em controles.** Use os botões padrão, `.buttonStyle(.glass)` ou `.glassEffect()`.
  Casas, peças e cartas são opacas, como pede a orientação da Apple; isso também mantém o app leve.
- Cores vêm de `Theme`, que já tem versão clara e escura. Informação nunca depende só de cor.
- O app pode vir a ser distribuído. De um jogo comercial, aproveite só a mecânica: nome, desenho, textos,
  personagens, fases e mapas são nossos. Não cite o nome original no app.
- Dentro de uma tela, não dê a uma função sua o nome de um modificador do SwiftUI (`badge`, `help`, `tag`…).
  O Swift pode escolher o modificador, e a tela passa a conter a si mesma sem fim: foi o que travou o Dominó.
- Desenhe tudo em código. Não use `Bundle.module` nem imagens de terceiros.
- Som: escreva `ChimeKit` em `Kits.txt`, guarde `Chimes()` e `MusicPlayer(.felt)` em `@State` e ponha, por fora da
  moldura, o modificador que traz os botões da barra, a vitória, a derrota e as pausas:

  ```swift
  .sounds(chimes, music: music, in: session) { old, new in new.pieces.count < old.pieces.count ? .capture : .place }
  ```

  Diga o que aconteceu (`Cue`), não que nota tocar. O som não pode denunciar o que a tela esconde. Em jogos contra
  alguém, passe `seat`; em jogos de pontos, `ending`. Em tempo real, use `.sounds(chimes, music: music, in: session)`
  e chame `chimes.play` quando algo acontecer, ou passe também `watch:`, com os números que importam. As músicas são `.felt` (piano), `.line` (marimbas) e `.porch` (violão).
  Efeitos começam ligados e baixos; música, só a pedido. Tudo é calculado na hora: nada de arquivos de áudio nem de
  melodias conhecidas. A origem de cada som está em `docs/SONS.md`.
- Textos em português do Brasil. Sem anúncios, contas, compras ou música que comece sozinha.

### Legível, sem sobreposição e em harmonia

- Nenhum texto fica abaixo de 10 pontos na tela, já contando `minimumScaleFactor` (nunca menor que 0,75) e letras
  proporcionais a uma casa: `max(10, casa * 0.2)`. Frases têm pelo menos 11 pontos. Só ícones podem ser menores.
- Texto tem contraste de 4,5 para 1 com o fundo, no claro e no escuro. As cores de `Theme` já têm sobre
  `cell` e `backdrop`; sobre o feltro, e no lugar de `.secondary`, use
  `Theme.quietInk`.
- O que está indisponível continua legível: `.buttonStyle(.drawn)` nos botões desenhados à mão e `.available(_:)`
  no resto, em vez de `.opacity(0.4)`.
- Botão do sistema que pode ficar indisponível usa `.action`, `.mainAction` ou `.borderedAction` no lugar de `.glass`,
  `.glassProminent` ou `.borderedProminent`; sem estilo, já sai certo. Para vermelho e verde escritos sobre o feltro,
  use `Theme.errorInk` e `Theme.doneInk`.
- Texto não passa por cima de peça, linha, carta nem de outro texto. Meça com `textSize` e teste onde cada nome cai,
  como em `Games/Contenda/Rules/MapLabels.swift`. Se não couber inteiro, mostre só ao apontar.
- Avisos, contagens e barras têm lugar reservado fora do campo de jogo, que existe mesmo sem aviso para nada pular.
- Lista de lances ou de acontecimentos que rola leva `.followsNewest(quantos)`: fica no mais novo e não corta linha ao meio;
  `quantos` precisa mudar a cada acontecimento, mesmo com a lista cheia. Outro texto que rola leva `.fadesCutLines()`.
- Nome de quem está à mesa, onde o espaço é curto, usa `PersonName(nome)`: encurta para "Maria S." em vez de cortar. Em sala,
  um nome tem até 18 letras.
- Botões empilhados têm a mesma largura e alinham com o que está em cima e embaixo.
- A frase da biblioteca (`tagline`) cabe em duas linhas do menor cartão.
- O jogo cresce com a janela, até a tela cheia: tabuleiro, cartas e peças seguem o espaço disponível, sem um limite
  fixo pequeno (`GridMetrics.largestCell` é só para tabuleiros de poucas casas). Em janela larga, botões e textos de
  apoio vão para o lado do tabuleiro, para não tomar a altura dele, e letras e traços do tabuleiro crescem junto.
- Olhe fotos da tela em 760 × 560, no tamanho comum e em tela cheia, no claro e no escuro, no começo e no fim da
  partida, com nomes compridos e números grandes. `LegibilityTests` pega parte disso; o resto só se vê olhando.

### Tutorial

Um jogo que não se entende em um minuto ganha um tutorial: páginas com desenho, título e duas ou três frases, que
passam com os botões, as setas, as bolinhas ou um arrasto. Ele abre sozinho na primeira visita e volta por **Como
jogar**, em **Ver o tutorial**, ou pelo menu do jogo. Crie `UI/<Nome>Tutorial.swift` com uma extensão do módulo e
nada mais precisa mudar. O de `Games/Mutirao` serve de modelo.

```swift
extension MeuJogoModule {
    public static func makeTutorial() -> [TutorialPage] {
        [TutorialPage("Compre uma carta", "Na sua vez, clique no monte.") { BuyScene() }]
    }
}
```

- De 4 a 10 páginas. A primeira diz como se ganha e a última dá um bom começo. Uma ideia por página.
- O texto é simples, sem Markdown, e cabe em três linhas; o título, em uma. `tutorialsFitTheirPages` confere.
- O desenho é uma `TutorialScene`, sempre de 480 por 230, em que cada coisa tem lugar fixo: `.at(x, y)`. Use a arte do
  próprio jogo e as peças de `TutorialArt`: `SceneLabel`, `SceneArrow`, `SceneStep`, `ScenePointer`, `ScenePanel`,
  `SceneBadge`, `SceneDie`, `RoundedTop` e `Face`, a carinha.
- Uma legenda não cobre peça nem outra legenda, e nenhuma letra tem menos de 10 pontos. Olhe todas as páginas, no claro e
  no escuro.
- Os números do desenho são contas de verdade: confira com as regras. Se elas mudarem, o tutorial muda junto.
- `SOSSEGO_TUTORIAL=1` abre o tutorial toda vez, para testar. Com `SOSSEGO_JOGO`, ele não abre sozinho.
- No Windows, `scaleEffect` não encolhe texto, então passe o tamanho à sua view, e só existem os símbolos de
  `Windows/Sources/PortUI/Symbols.swift`.

### Jogar em sala

Um jogo de turnos para duas ou mais pessoas pode ser jogado por vários Macs no mesmo Wi-Fi. O Mac que abre a sala guarda
a partida de verdade; cada pessoa recebe um `State` próprio, com o que o lugar dela pode ver, e a tela de sempre o
desenha. Não há código de rede no jogo: basta um `Rules/<Nome>Room.swift` que faça as regras adotarem `RoomRules`, e o
botão "Jogar em sala" aparece sozinho. Jogos em tempo real ficam de fora.

- `view(of:for:)` faz a posição de um lugar. Quem olha vira o **lugar 0** (ou, nos jogos de duas cores, a cor da pessoa),
  então mãos, placares, vez, histórico e tudo o que guarda um lugar giram juntos: use `rotated(from:)`.
- **Nada escondido sai do Mac que abriu a sala.** Troque o gerador por `SeededGenerator(seed: 0)` e as cartas que a pessoa
  não vê por outras possíveis, sorteadas de um jeito que só dependa do que ela já sabe.
- Se a jogada cita um lugar, traduza em `tableMove` e `shownMove`. Em `shownMove`, apague também o que for segredo, como
  as cartas passadas a outra pessoa.
- `isIntermission` é a pausa entre rodadas: todas as pessoas precisam pedir para seguir.
- Nos testes, `checkRoom` joga partidas inteiras ao acaso. Passe sempre `imagine`, que sorteia de novo tudo o que o lugar
  não vê: se a vista mudar, algo vazou.
- Na tela, os nomes vêm de `RoomNames` (`atTable`, `turn(of:_:)`, `opponent`). O histórico usa `match.state(after:)` em
  vez de refazer as jogadas, porque dados e cartas saem no outro Mac. Um seletor próprio de adversário some quando
  `RoomCenter.shared.isActive`.

## 4. Testar

```bash
scripts/jogos rules Torres
```

```bash
GAMES=Torres scripts/jogos run
```

O primeiro compila e testa só as regras. O segundo abre uma cópia do app só com o seu jogo, montada na pasta
de compilação; `dist/Sossego.app` é sempre a versão completa. Antes de entregar, rode
`GAMES=Torres scripts/jogos test`. Enquanto outros jogos estão pela metade, `scripts/jogos test` sem filtro
pode falhar por causa deles: a rodada completa é de quem junta tudo.

Nunca use `swift build` direto: o SwiftPM guarda o manifesto em cache e ignora pastas novas sem avisar.
Para trabalhar em paralelo na mesma pasta, dê um diretório próprio a cada um com `SCRATCH=.build-torres`.
O script deixa no máximo duas compilações ao mesmo tempo.

## Pronto quando

- [ ] `checkRules` passa em muitas sementes, com uma invariante forte (por exemplo, as cartas se conservam).
- [ ] Cada regra especial tem um teste.
- [ ] Dá para jogar inteiro só com o mouse e só com o teclado.
- [ ] Nos jogos em tempo real: pausa sozinho ao perder o foco e mantém 60 quadros por segundo com a tela cheia.
- [ ] Desfazer volta até a última decisão do jogador, mesmo com o computador pensando, e não passa de algo que
      estava escondido.
- [ ] Se o jogo tem sala: `checkRoom` passa em toda variante e número de pessoas, com `imagine`.
- [ ] Fechar no meio e abrir de novo continua a partida.
- [ ] Fica bom no claro, no escuro e na menor janela.
- [ ] Parado, o app usa perto de 0% de CPU.
- [ ] `Games/<Nome>/README.md` conta as regras, os controles e as opções, e a lista do `README.md` principal cita o
      jogo. Mudou regra, opção ou controle, mude o README junto.
- [ ] Na barra, em pausa e na menor janela, nenhum botão vai para o menu "»".
