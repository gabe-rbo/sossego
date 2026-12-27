/// Uma prenda muda a conta, as regras ou o dinheiro. "A fila" são as cartas jogadas, na ordem escolhida.
public enum Trinket: String, CaseIterable, Codable, Sendable {
    // A ordem da fila, carta a carta.
    case staircase, downhill, checkedCloth, neighbours, twins, caller, farewell, filling, vanguard, tailLight
    case loveNote, ringToss, greasyPole, fishing, peanutBrittle, cornQueen, candyApple, luckySeven
    // A soma dos valores.
    case twentyOne, roundSum, lightWeight, fullPlate, primeNumber, evenSum, oddSum, shortHop, bothEnds
    // O tipo de mão e o jeito de enfileirar.
    case bookends, squareDance, twoStep, uniform, huddle, redString, nightParty
    // As cartas que ficaram na mão.
    case savedPlate, cheerleaders, upTheSleeve, backRow
    // A história da rodada.
    case crescendo, repertoire, halfway, comeback
    // O dinheiro.
    case countedCoins, kitty, bigSpender, tip, haggle, houseGift
    // As que crescem.
    case embers, bingoCard, houseRecord, maypole, vow, album
    // As que mudam as regras.
    case carousel, almostEqual, wildSeven, halfColour, accordion, cleanSwap, extraToken, sackRace
    // O lugar da própria prenda.
    case middleStall, gate, backOfSquare

    public enum Rarity: Int, Codable, Sendable {
        case common, uncommon, rare

        public var name: String { ["comum", "incomum", "rara"][rawValue] }
    }

    public var rarity: Rarity {
        switch self {
        case .staircase, .downhill, .checkedCloth, .caller, .farewell, .tailLight, .loveNote, .ringToss, .greasyPole,
             .fishing, .peanutBrittle, .luckySeven, .lightWeight, .fullPlate, .evenSum, .oddSum, .bothEnds, .bookends,
             .uniform, .redString, .nightParty, .cheerleaders, .repertoire, .halfway, .countedCoins, .bigSpender, .tip,
             .haggle, .backOfSquare:
            .common
        case .neighbours, .twins, .filling, .vanguard, .candyApple, .twentyOne, .roundSum, .primeNumber, .shortHop,
             .squareDance, .twoStep, .huddle, .savedPlate, .upTheSleeve, .backRow, .crescendo, .kitty, .houseGift,
             .embers, .bingoCard, .houseRecord, .album, .carousel, .wildSeven, .halfColour, .cleanSwap, .extraToken,
             .sackRace, .gate:
            .uncommon
        case .cornQueen, .comeback, .maypole, .vow, .almostEqual, .accordion, .middleStall:
            .rare
        }
    }

    public var price: Int { [4, 6, 9][rarity.rawValue] }
    public var sellPrice: Int { price / 2 }

    public var name: String {
        switch self {
        case .staircase: "Escadinha"
        case .downhill: "Ladeira abaixo"
        case .checkedCloth: "Toalha xadrez"
        case .neighbours: "Vizinhos de porta"
        case .twins: "Gêmeas"
        case .caller: "Puxador de quadrilha"
        case .farewell: "Saideira"
        case .filling: "Miolo"
        case .vanguard: "Abre-alas"
        case .tailLight: "Lanterninha"
        case .loveNote: "Bilhetinho"
        case .ringToss: "Argola"
        case .greasyPole: "Pau de sebo"
        case .fishing: "Pescaria"
        case .peanutBrittle: "Pé de moleque"
        case .cornQueen: "Rainha do milho"
        case .candyApple: "Maçã do amor"
        case .luckySeven: "Número da sorte"
        case .twentyOne: "Vinte e um"
        case .roundSum: "Conta redonda"
        case .lightWeight: "Peso leve"
        case .fullPlate: "Prato cheio"
        case .primeNumber: "Número primo"
        case .evenSum: "Troco certo"
        case .oddSum: "Conta quebrada"
        case .shortHop: "Pulo curto"
        case .bothEnds: "Os dois extremos"
        case .bookends: "Casal na roça"
        case .squareDance: "Quadrilha"
        case .twoStep: "Dois pra lá"
        case .uniform: "Uniforme"
        case .huddle: "Roda de conversa"
        case .redString: "Cordão vermelho"
        case .nightParty: "Festa noturna"
        case .savedPlate: "Prato guardado"
        case .cheerleaders: "Torcida"
        case .upTheSleeve: "Par na manga"
        case .backRow: "Canto da sala"
        case .crescendo: "Crescendo"
        case .repertoire: "Repertório"
        case .halfway: "Meio caminho"
        case .comeback: "Virada"
        case .countedCoins: "Dinheiro contado"
        case .kitty: "Vaquinha"
        case .bigSpender: "Folgado"
        case .tip: "Gorjeta"
        case .haggle: "Pechincha"
        case .houseGift: "Brinde da casa"
        case .embers: "Brasa"
        case .bingoCard: "Cartela de bingo"
        case .houseRecord: "Recorde da casa"
        case .maypole: "Mastro"
        case .vow: "Promessa"
        case .album: "Álbum de figurinhas"
        case .carousel: "Carrossel"
        case .almostEqual: "Quase igual"
        case .wildSeven: "Sete coringa"
        case .halfColour: "Meia cor"
        case .accordion: "Sanfona"
        case .cleanSwap: "Troca limpa"
        case .extraToken: "Ficha extra"
        case .sackRace: "Corrida do saco"
        case .middleStall: "Barraca do meio"
        case .gate: "Porteira"
        case .backOfSquare: "Fundo da praça"
        }
    }

    public var text: String {
        switch self {
        case .staircase: "Carta maior que a anterior na fila: +3 de mult."
        case .downhill: "Carta menor que a anterior na fila: +25 pontos."
        case .checkedCloth: "Carta de cor diferente da anterior: +18 pontos."
        case .neighbours: "Carta de número seguido ao da anterior, acima ou abaixo: +5 de mult."
        case .twins: "Carta com o mesmo número da anterior conta outra vez."
        case .caller: "Carta do mesmo naipe da primeira da fila, fora ela: +4 de mult."
        case .farewell: "A última carta da fila soma o dobro do seu valor a mais."
        case .filling: "Em fila de três ou cinco, a carta do meio conta mais duas vezes."
        case .vanguard: "Se a primeira da fila for maior que todas as outras, ela dá +70 pontos e +4 de mult."
        case .tailLight: "Se a última da fila for a menor, ela dá +12 de mult."
        case .loveNote: "Carta de copas ao lado de outra de copas na fila: +5 de mult."
        case .ringToss: "Espadas no 1º, 3º ou 5º lugar da fila: +30 pontos."
        case .greasyPole: "Carta de paus: +6 pontos por lugar dela na fila."
        case .fishing: "Carta de ouros logo depois de uma preta rende R$ 2."
        case .peanutBrittle: "Carta de 2 a 6 logo depois de uma figura: +12 de mult."
        case .cornQueen: "Dama logo depois de um rei na fila: ×2,5."
        case .candyApple: "Ás no fim da fila: ×2."
        case .luckySeven: "Se a soma da fila for ímpar, cada 7 dá +10 de mult."
        case .twentyOne: "Se os valores jogados somam 21: ×4."
        case .roundSum: "Se a soma dos valores é múltipla de 10: ×2."
        case .lightWeight: "Soma até 20: +14 de mult."
        case .fullPlate: "Soma de 50 ou mais: +80 pontos."
        case .primeNumber: "Se a soma é um número primo: +12 de mult."
        case .evenSum: "Soma par: +40 pontos."
        case .oddSum: "Soma ímpar: +7 de mult."
        case .shortHop: "Quatro cartas ou mais, com no máximo 5 entre a maior e a menor: ×2."
        case .bothEnds: "Um 2 e um ás na mesma fila: +100 pontos."
        case .bookends: "Três cartas ou mais, a primeira e a última de mesmo número: +12 de mult."
        case .squareDance: "Sequência escolhida em ordem, subindo ou descendo: ×2,5."
        case .twoStep: "Dois pares intercalados no começo da fila (a, b, a, b): ×3."
        case .uniform: "Cor ou naipe enfileirados do menor para o maior: +120 pontos."
        case .huddle: "Trinca, casa ou quadra com os iguais juntos na fila: +60 pontos e +6 de mult."
        case .redString: "Cor ou naipe só de vermelhas: +12 de mult."
        case .nightParty: "Cor ou naipe só de pretas: +100 pontos."
        case .savedPlate: "Cada carta na mão com o número de uma que pontua: +10 de mult."
        case .cheerleaders: "Cada carta na mão do naipe da primeira da fila: +15 pontos."
        case .upTheSleeve: "Se sobrar um par na mão: ×1,8."
        case .backRow: "Se toda carta na mão for menor que toda carta da fila: ×2."
        case .crescendo: "Tipo de mão melhor que o da mão anterior da rodada: ×2."
        case .repertoire: "+5 de mult por tipo de mão diferente na rodada, contando este."
        case .halfway: "Com metade da meta já feita: +15 de mult."
        case .comeback: "Depois de pelo menos uma mão, com menos de um quarto da meta feito: ×2,5."
        case .countedCoins: "Com dinheiro em número par (zero vale): +9 de mult."
        case .kitty: "Com menos de R$ 5: ×2."
        case .bigSpender: "O bônus de sobra conta a cada 20% da meta, até R$ 8."
        case .tip: "Fila de três ou mais, sempre subindo: rende R$ 1."
        case .haggle: "Renovar a barraca começa na metade do preço."
        case .houseGift: "A cada noite nova, o tipo de mão que você mais jogou sobe um nível."
        case .embers: "Ganha +2 de mult a cada fila de três ou mais sempre subindo, já contando esta."
        case .bingoCard: "Marca cada número já jogado: +5 pontos por número marcado, dos treze."
        case .houseRecord: "Ganha +3 de mult cada vez que uma mão sua é a maior da partida, da próxima em diante."
        case .maypole: "Ganha ×0,3 a cada rodada vencida logo na primeira mão."
        case .vow: "+6 de mult por rodada vencida sem descartar. Um descarte zera."
        case .album: "+4 de mult por enfeite diferente no baralho."
        case .carousel: "Sequências dão a volta: rei, ás e 2 se seguem."
        case .almostEqual: "Sem par de verdade, duas cartas de números seguidos formam um Par."
        case .wildSeven: "O 7 vale qualquer naipe."
        case .halfColour: "A Cor precisa de só quatro cartas."
        case .accordion: "A mão cresce uma carta a cada mão jogada na rodada."
        case .cleanSwap: "Descartar cinco cartas da mesma cor não gasta descarte."
        case .extraToken: "+1 mão por rodada, mas a meta sobe um décimo."
        case .sackRace: "+2 descartes por rodada, mas o prêmio da rodada cai R$ 2."
        case .middleStall: "Com uma prenda de cada lado: ×2."
        case .gate: "+4 de mult por prenda à direita dela."
        case .backOfSquare: "+20 pontos por prenda à esquerda dela."
        }
    }
}
