# Sossego

**86 jogos leves para Mac e Windows, em um app só.** Lógica, paciências, cartas, tabuleiro, ação e até um RPG. Nativo, sem conta,
sem anúncio, de graça, e todos os jogos funcionam sem internet.

- **Abre na hora e salva sozinho.** Pare no meio e continue outro dia.
- **Computador em cinco níveis**, de Iniciante a Mestre, que nunca espia as suas cartas.
- **Regras do seu jeito:** variantes prontas e regras da casa nos jogos em que cada mesa joga de um modo.
- **Quebra-cabeças honestos:** os de lógica se resolvem sem chute.
- **Avisa quando há versão nova**, mostra as novidades e, se você quiser, se atualiza sozinho.
- **Em sala:** 34 jogos funcionam entre Macs no mesmo Wi-Fi.

## Instalar

Precisa de um Mac com Apple Silicon (M1 ou mais novo) e macOS 26 ou mais novo. No Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/gabe-rbo/sossego/main/instalar.sh | bash
```

Se preferir baixar pelo navegador, siga o passo a passo em **[Instalar](INSTALAR.md)**, que também explica o aviso do macOS
na primeira abertura.

**No Windows 11**, baixe **Sossego-windows-instalador.exe** na [última versão](https://github.com/gabe-rbo/sossego/releases/latest)
e abra. O passo a passo, os avisos do Windows e o que ainda não foi testado estão em [Instalar](INSTALAR.md#no-windows).

> **Antes de instalar no Windows:** o Sossego não tem assinatura digital, que é paga, e o
> [Controle Inteligente de Aplicativos](https://support.microsoft.com/pt-BR/Windows/Security/threat-malware-protection/smart-app-control-frequently-asked-questions)
> do Windows 11 bloqueia programas assim, sem abrir exceção. Para ver se ele está ligado, abra **Segurança do Windows** e
> entre em **Controle de aplicativos e do navegador**. Desligado, a instalação segue. Ligado, o Sossego não deve abrir. Em
> avaliação, o Windows ainda está decidindo e pode passar a bloquear depois. Desligá-lo tira essa proteção de todos os
> programas: leia a página da Microsoft antes de decidir.

Depois de instalar, veja [Como usar](docs/COMO-USAR.md): atalhos, som, níveis e salas.

## Jogos

Cada jogo tem um README com regras, controles, opções e níveis. 📶 marca os que podem ser jogados em sala.

### Lógica

| Jogo | |
| --- | --- |
| [Akari](Games/Akari/README.md) | Acenda lâmpadas até não sobrar nenhuma casa no escuro. |
| [Barracas](Games/Tents/README.md) | Uma barraca para cada árvore, sem vizinhos colados. |
| [Binário](Games/Unruly/README.md) | Só 0 e 1, em equilíbrio, sem três seguidos. |
| [Campo Minado](Games/CampoMinado/README.md) | Abra o campo inteiro sem pisar em uma mina. Sem chutes. |
| [Cercas](Games/Palisade/README.md) | Divida o terreno em partes do mesmo tamanho. |
| [Contas cercadas](Games/Keen/README.md) | Preencha o quadrado para que cada cercado dê a conta certa. |
| [Desembaraçar](Games/Untangle/README.md) | Arraste os pontos até que nenhuma ligação cruze outra. |
| [Desigualdades](Games/Unequal/README.md) | Preencha o quadrado respeitando quem é maior e quem é menor. |
| [Diagonais](Games/Slant/README.md) | Trace uma diagonal em cada casa sem fechar nenhum laço. |
| [Dominó escondido](Games/Dominosa/README.md) | Ache onde está cada peça do jogo completo. |
| [Galáxias](Games/Galaxies/README.md) | Dê a cada ponto uma região que fique igual depois de meia-volta. |
| [Ímãs](Games/Magnets/README.md) | Ímãs e peças neutras, sem polos iguais encostados. |
| [Laço](Games/Loop/README.md) | Trace um único laço em volta dos números. |
| [Mapa](Games/Map/README.md) | Pinte o mapa com quatro cores, sem repetir entre vizinhas. |
| [Maré de cores](Games/Flood/README.md) | Espalhe uma cor só pela grade toda, em poucas jogadas. |
| [Monstros e espelhos](Games/Undead/README.md) | Descubra quem mora em cada casa pelo que se vê da borda. |
| [Pérolas](Games/Pearl/README.md) | Passe um único fio por todas as pérolas. |
| [Pontes](Games/Bridges/README.md) | Ligue todas as ilhas em um só arquipélago. |
| [Rede](Games/Net/README.md) | Gire as peças até ligar a rede inteira. |
| [Regiões numeradas](Games/Filling/README.md) | Cada número diz o tamanho da sua região. |
| [Repetidos](Games/Singles/README.md) | Risque números até nenhum se repetir na fileira. |
| [Resta um](Games/Pegs/README.md) | Salte sobre os pinos até sobrar um só. |
| [Retângulos](Games/Rectangles/README.md) | Corte o papel em retângulos do tamanho certo. |
| [Setas em Sequência](Games/Signpost/README.md) | Siga as setas e numere todas as casas. |
| [Sudoku](Games/Sudoku/README.md) | Cada número uma vez em cada linha, coluna e bloco. |
| [Torres](Games/Towers/README.md) | Mostre o número certo de torres de cada lado da cidade. |
| [Trilhos](Games/Tracks/README.md) | Uma linha de trem só, da entrada à saída. |
| [Vinco](Games/Vinco/README.md) | Dobre a folha até ela caber no tracejado. |

### Paciências

| Jogo | |
| --- | --- |
| [Klondike](Games/Klondike/README.md) | A paciência clássica, com sete colunas e quatro fundações. |
| [Paciência FreeCell](Games/FreeCell/README.md) | Todas as cartas à vista e células livres para manobrar. |
| [Paciência Mahjong](Games/Mahjong/README.md) | Tire os pares de peças livres até limpar a mesa. |
| [Paciência Spider](Games/Spider/README.md) | Dois baralhos, dez colunas e sequências do rei ao ás. |

### Cartas

| Jogo | |
| --- | --- |
| [Blackjack](Games/Blackjack/README.md) 📶 | Chegue a 21 sem estourar e saia da mesa com mais fichas. |
| [Buraco](Games/Buraco/README.md) 📶 | Monte canastras, pegue o morto e bata antes dos adversários. |
| [Cacheta](Games/Cacheta/README.md) 📶 | Nove cartas, três jogos e um curinga que muda a cada rodada. |
| [Conchavo](Games/Conchavo/README.md) 📶 | Finja ter os aliados certos e seja o último de pé. |
| [Copas](Games/Copas/README.md) 📶 | Fuja das copas e da dama de espadas, ou leve todas. |
| [Correio Elegante](Games/Correio/README.md) 📶 | Descubra quem guarda qual carta e proteja o seu amor secreto. |
| [Mau-mau](Games/MauMau/README.md) 📶 | Livre-se das cartas antes dos outros, e não esqueça de avisar. |
| [Pôquer](Games/Poquer/README.md) 📶 | Texas hold'em: aposte, blefe e fique com todas as fichas. |
| [Quermesse](Games/Fair/README.md) | Mãos de pôquer em fila: a ordem das cartas faz a conta. |
| [Truco](Games/Truco/README.md) 📶 | Mineiro ou paulista: três cartas, muito blefe. |

### Tabuleiro

| Jogo | |
| --- | --- |
| [Batalha Naval](Games/BatalhaNaval/README.md) 📶 | Esconda a sua frota e afunde a do adversário, tiro a tiro. |
| [Canteiro](Games/Canteiro/README.md) 📶 | Plante flores que só se tocam pela quina e ocupe o jardim. |
| [Contenda](Games/Contenda/README.md) 📶 | Junte tropas, cruze divisas e cumpra seu objetivo primeiro. |
| [Damas](Games/Damas/README.md) 📶 | Capture tudo, na regra brasileira, na russa ou na sua. |
| [Damas chinesas](Games/DamasChinesas/README.md) 📶 | Atravesse a estrela pulando de peça em peça. |
| [Dominó](Games/Domino/README.md) 📶 | Em duplas ou um contra um: encaixe, tranque e bata. |
| [Empório](Games/Emporio/README.md) 📶 | Encha a prateleira e faça a fama do seu secos e molhados. |
| [Favo](Games/Honeycomb/README.md) | Encaixe hexágonos e faça a paisagem crescer, sem pressa. |
| [Fuxico](Games/Fuxico/README.md) 📶 | Junte retalhos dos cestos e costure a colcha mais bonita. |
| [Gamão](Games/Gamao/README.md) 📶 | Leve as 15 peças para casa e retire antes do adversário. |
| [Go](Games/Go/README.md) 📶 | Cerque mais território que o adversário, pedra por pedra. |
| [Gomoku](Games/Gomoku/README.md) 📶 | Alinhe cinco pedras antes do adversário. |
| [Hex](Games/Hex/README.md) 📶 | Ligue as suas bordas antes que o adversário ligue as dele. |
| [Ilhéu](Games/Islet/README.md) | Erga uma vila numa ilha, onde cada obra vale pela vizinhança. |
| [Ludo](Games/Ludo/README.md) 📶 | Dê a volta no tabuleiro sem ser mandado de volta. |
| [Mancala](Games/Mancala/README.md) 📶 | Semeie de casa em casa e encha o seu armazém. |
| [Mutirão](Games/Mutirao/README.md) 📶 | Ache quatro curas antes que as doenças tomem o país. |
| [Nascente](Games/Nascente/README.md) 📶 | Explore, funde vilas e faça seu povo crescer. |
| [Quatro em linha](Games/QuatroEmLinha/README.md) 📶 | Solte as peças nas colunas e feche uma linha de quatro. |
| [Reversi](Games/Reversi/README.md) 📶 | Cerque as peças do adversário e vire o tabuleiro a seu favor. |
| [Rincão](Games/Rincao/README.md) 📶 | Abra estradas, erga ranchos e negocie com os vizinhos. |
| [Shogi](Games/Shogi/README.md) 📶 | O xadrez japonês, com peças que mudam de lado. |
| [Sumiço no Casarão](Games/Casarao/README.md) 📶 | Quem levou a coruja de prata, com o quê, e onde a escondeu? |
| [Trilha](Games/Trilha/README.md) 📶 | Alinhe três peças, tire as do adversário e prenda o resto. |
| [Tropeada](Games/Tropeada/README.md) 📶 | Abra trilhas com a sua tropa de mulas e entregue encomendas. |
| [Veredas](Games/Veredas/README.md) 📶 | Monte a paisagem e dispute trilhas, matas e campos. |
| [Xadrez](Games/Chess/README.md) 📶 | O clássico dos tabuleiros, contra o computador ou a dois. |

### Ação e estratégia

| Jogo | |
| --- | --- |
| [Alvará](Games/Alvara/README.md) | Faça de um povoado uma metrópole. |
| [Arraial](Games/Arraial/README.md) | Erga torres na estrada e segure as criaturas da mata. |
| [Azulejaria](Games/Azulejaria/README.md) | Monte uma fábrica de azulejos que trabalha sozinha. |
| [Bondes](Games/Bondes/README.md) | Trace linhas de bonde para uma cidade que não para de crescer. |
| [Cerco](Games/Invasion/README.md) | Segure as fileiras de insetos que descem. |
| [Cinturão](Games/Belt/README.md) | Pilote a nave e abra caminho entre as pedras. |
| [Cobrinha](Games/Snake/README.md) | Coma, cresça e não bata em si mesma. |
| [Despensa](Games/Pantry/README.md) | Junte os farelos sem cair nas patas dos gatos. |
| [Estopim](Games/Blast/README.md) | Tatus, potes de pólvora e uma pedreira cheia de caixotes. |
| [Quebra-muro](Games/Bricks/README.md) | Rebata a bola e derrube o muro. |
| [Quintal](Games/Quintal/README.md) | Monte um labirinto de torres e canse os bichos no caminho. |
| [Torreão](Games/Turret/README.md) | Assente pedras numa torre que dá a volta. |
| [Vaivém](Games/Vaivem/README.md) | Ligue casas e comércios antes que os pedidos se acumulem. |
| [Xepa](Games/Xepa/README.md) | As verduras passadas atacam. Fuja, revide e cresça. |

### Aventura

| Jogo | |
| --- | --- |
| [A Coroa Partida](Games/Coroa/README.md) | RPG clássico: masmorras, turnos e um rei para acordar. |

### Clássicos

| Jogo | |
| --- | --- |
| [Dobra](Games/Dobra/README.md) | Deslize e dobre os números até não caber mais. |
| [Vitral](Games/StainedGlass/README.md) | Troque os cacos e alinhe as cores. |

## Para quem programa

Compilar exige o Xcode 26 ou mais novo. Não há dependências externas.

```bash
scripts/jogos run
```

| Pasta | Papel |
| --- | --- |
| `Games/<Nome>` | Um jogo: `Rules`, `UI` e `Tests` |
| `Kits/<Nome>Kit` | Código que alguns jogos dividem |
| `Sources/SuiteCore` | Contrato das regras, histórico, sorteio reproduzível, arquivos salvos |
| `Sources/CardCore`, `Sources/CardUI` | Cartas, baralhos e mesa |
| `Sources/SuiteUI` | Moldura dos jogos, sessão, tabuleiro, cores |
| `Sources/GameCatalog` | Lista de jogos, gerada na compilação |
| `Sources/SuiteApp` | Janela, biblioteca e menus |

Leia [Como adicionar um jogo](docs/COMO-ADICIONAR-UM-JOGO.md). O [catálogo](docs/CATALOGO.md) lista o que já existe e o que
ainda é ideia, e [Sons](docs/SONS.md) explica como os sons são feitos.

## Licença e créditos

[MIT](LICENSE). Código, desenhos, textos e sons foram feitos para este projeto; os sons são sintetizados pelo próprio app.

Muitos dos quebra-cabeças de lógica seguem gêneros reunidos na
[coleção de Simon Tatham](https://www.chiark.greenend.org.uk/~sgtatham/puzzles/), que recomendamos. Nenhum código dela foi
usado aqui.
