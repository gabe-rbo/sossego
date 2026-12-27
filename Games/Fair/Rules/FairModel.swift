import CardCore
import SuiteCore

public struct FairOptions: Codable, Hashable, Sendable {
    public enum Difficulty: String, CaseIterable, Codable, Sendable {
        case easy, normal, hard

        public var name: String {
            switch self {
            case .easy: "Festa mansa"
            case .normal: "Festa cheia"
            case .hard: "Festa de arromba"
            }
        }
    }

    public enum Deck: String, CaseIterable, Codable, Sendable {
        case plain, short, magician, godmother

        public var name: String {
            switch self {
            case .plain: "Da casa"
            case .short: "Curto"
            case .magician: "Do mágico"
            case .godmother: "Da comadre"
            }
        }

        public var text: String {
            switch self {
            case .plain: "As 52 cartas, sem nada de especial."
            case .short: "Sem as cartas de 2 a 5: 36 cartas."
            case .magician: "As 52 cartas, oito delas já com o enfeite Camaleão."
            case .godmother: "As 52 cartas e uma prenda comum de presente."
            }
        }
    }

    public var difficulty: Difficulty
    public var deck: Deck

    public init(difficulty: Difficulty = .normal, deck: Deck = .plain) {
        self.difficulty = difficulty
        self.deck = deck
    }

    public var recordMode: String { "\(difficulty.rawValue)-\(deck.rawValue)" }
}

/// O que foi preso numa carta. Quase todos dependem do lugar dela na fila.
public enum Enhancement: String, CaseIterable, Codable, Sendable {
    case ribbon, glitter, mirror, coin, chameleon, stamp

    public var name: String {
        switch self {
        case .ribbon: "Fita"
        case .glitter: "Purpurina"
        case .mirror: "Espelho"
        case .coin: "Moeda"
        case .chameleon: "Camaleão"
        case .stamp: "Carimbo"
        }
    }

    public var text: String {
        switch self {
        case .ribbon: "+10 pontos por lugar dela na fila: a quinta soma 50."
        case .glitter: "+2 de mult por carta que vem depois dela na fila."
        case .mirror: "Soma de novo o valor da carta antes dela na fila."
        case .coin: "Rende R$ 2 quando pontua na ponta da fila."
        case .chameleon: "Assume o naipe da carta antes dela; se for a primeira, o da seguinte."
        case .stamp: "Conta duas vezes se uma vizinha na fila for do mesmo naipe."
        }
    }
}

public struct FairCard: Codable, Hashable, Sendable {
    public var card: Card
    public var enhancement: Enhancement?

    public init(_ card: Card, _ enhancement: Enhancement? = nil) {
        self.card = card
        self.enhancement = enhancement
    }
}

public enum HandKind: Int, CaseIterable, Codable, Sendable, Comparable {
    case highCard, pair, colour, twoPair, trips, straight, flush, fullHouse, quads, straightFlush
    /// Só com cartas acrescentadas ao baralho.
    case quints

    public static func < (a: HandKind, b: HandKind) -> Bool { a.rawValue < b.rawValue }

    public var name: String {
        ["Carta alta", "Par", "Cor", "Dois pares", "Trinca", "Sequência", "Naipe", "Casa cheia", "Quadra",
         "Sequência de naipe", "Quina"][rawValue]
    }

    /// Pontos e multiplicador no nível 1, e quanto cada nível soma.
    var table: (points: Int, mult: Int, morePoints: Int, moreMult: Int) {
        switch self {
        case .highCard: (8, 1, 12, 1)
        case .pair: (12, 2, 14, 1)
        case .colour: (16, 2, 18, 1)
        case .twoPair: (24, 2, 18, 1)
        case .trips: (30, 3, 22, 1)
        case .straight: (36, 4, 26, 2)
        case .flush: (32, 4, 24, 2)
        case .fullHouse: (44, 4, 28, 2)
        case .quads: (55, 6, 32, 2)
        case .straightFlush: (90, 8, 40, 3)
        case .quints: (100, 10, 36, 3)
        }
    }

    public func base(level: Int) -> (points: Int, mult: Int) {
        (table.points + table.morePoints * (level - 1), table.mult + table.moreMult * (level - 1))
    }
}

/// A regra especial do leilão, a terceira rodada de cada noite.
public enum Auctioneer: String, CaseIterable, Codable, Sendable {
    case ladder, checkers, leader, shortCounter, ceiling, weariness, toll, cleanTable, highSum, smallHands

    public var name: String {
        switch self {
        case .ladder: "Ladeira"
        case .checkers: "Xadrez"
        case .leader: "Puxador"
        case .shortCounter: "Balcão curto"
        case .ceiling: "Teto baixo"
        case .weariness: "Cansaço"
        case .toll: "Pedágio"
        case .cleanTable: "Mesa limpa"
        case .highSum: "Conta alta"
        case .smallHands: "Fila miúda"
        }
    }

    public var text: String {
        switch self {
        case .ladder: "Carta menor que a anterior na fila não conta."
        case .checkers: "Carta da mesma cor que a anterior na fila não conta."
        case .leader: "Só contam as cartas do naipe da primeira da fila."
        case .shortCounter: "Só contam as três primeiras cartas da fila."
        case .ceiling: "O valor de cada carta vale no máximo 5 pontos."
        case .weariness: "Cada mão da rodada vale um quarto a menos que a anterior."
        case .toll: "Cada descarte custa até R$ 2."
        case .cleanTable: "Depois de cada mão, as cartas que sobraram também vão embora."
        case .highSum: "Se os valores jogados passam de 30, o mult cai à metade."
        case .smallHands: "Fila com menos de quatro cartas vale a metade."
        }
    }
}

public enum Stage: Int, Codable, Sendable {
    case popcorn, punch, auction

    public var name: String { ["Pipoca", "Quentão", "Leilão"][rawValue] }
}

/// Uma prenda que o jogador tem, com o que ela acumulou.
public struct OwnedTrinket: Codable, Equatable, Sendable {
    public var kind: Trinket
    public var counter = 0

    public init(_ kind: Trinket, counter: Int = 0) {
        self.kind = kind
        self.counter = counter
    }
}

public struct Offer: Codable, Equatable, Sendable {
    public enum Item: Codable, Equatable, Sendable {
        case trinket(Trinket)
        /// Sobe um nível de um tipo de mão.
        case recipe(HandKind)
        /// Três cartas enfeitadas, das quais se leva uma.
        case pack([FairCard])
        /// Tira uma carta do baralho.
        case removal
        /// Enfeita uma carta do baralho.
        case enhance(Enhancement)
    }

    public var item: Item
    public var price: Int
    public var isSold = false

    public init(item: Item, price: Int) {
        self.item = item
        self.price = price
    }
}

/// Uma compra que ainda espera a escolha de uma carta.
public enum Pending: Codable, Equatable, Sendable {
    case pack([FairCard])
    case removal
    case enhance(Enhancement)
}

/// Uma parcela da conta, com o total como ficou depois dela.
public struct ScoreStep: Codable, Equatable, Sendable {
    public enum Source: Codable, Equatable, Sendable {
        case card(Card)
        case trinket(Int)
        case auction
    }

    public enum Effect: Codable, Equatable, Sendable {
        case points(Int)
        case mult(Double)
        case times(Double)
        case money(Int)
    }

    public var source: Source
    public var effect: Effect
    public var points: Int
    public var mult: Double
}

/// A conta de uma mão.
public struct Tally: Codable, Equatable, Sendable {
    public var kind: HandKind
    public var level: Int
    public var played: [Card]
    public var scoring: [Card]
    public var basePoints: Int
    public var baseMult: Int
    public var steps: [ScoreStep] = []
    public var points: Int
    public var mult: Double
    public var money = 0

    public var total: Int { Int((Double(points) * mult).rounded(.down)) }
}

public struct Reward: Codable, Equatable, Sendable {
    public var stage = 0
    public var hands = 0
    /// Um real para cada quarto da meta que sobrou.
    public var surplus = 0
    public var extra = 0

    public init(stage: Int = 0, hands: Int = 0, surplus: Int = 0, extra: Int = 0) {
        self.stage = stage
        self.hands = hands
        self.surplus = surplus
        self.extra = extra
    }

    public var total: Int { stage + hands + surplus + extra }
}

public enum FairMove: Codable, Equatable, Sendable {
    /// As cartas na ordem da fila, que é a ordem em que contam.
    case play([Card])
    case discard([Card])
    case buy(Int)
    case sell(Int)
    /// Troca a prenda de lugar com a vizinha: -1 para a esquerda, 1 para a direita.
    case shift(Int, by: Int)
    case reroll
    case leaveShop
    /// Escolhe a carta de uma compra pendente.
    case pick(Card)
    case skip
}

public struct FairState: Codable, Equatable, Sendable {
    public static let nights = 7
    public static let trinketSlots = 6
    public static let cardsPerHand = 5

    public var difficulty: FairOptions.Difficulty
    public var deckStyle: FairOptions.Deck
    /// Todas as cartas que o jogador tem.
    public var deck: [FairCard]
    /// O que falta sair nesta rodada, na ordem.
    public var pile: [Card] = []
    public var hand: [Card] = []

    public var night = 1
    public var stage = Stage.popcorn
    public var score = 0
    public var target = 0
    public var handsLeft = 0
    public var discardsLeft = 0
    public var isShopping = false
    public var isWon = false
    public var isLost = false

    public var money: Int
    public var trinkets: [OwnedTrinket] = []
    /// Nível de cada tipo de mão e quantas vezes foi jogado, na ordem de `HandKind`.
    public var levels = Array(repeating: 1, count: HandKind.allCases.count)
    public var plays = Array(repeating: 0, count: HandKind.allCases.count)
    /// A regra do leilão desta noite.
    public var auctioneer: Auctioneer
    var seenAuctioneers: [Auctioneer] = []

    public var offers: [Offer] = []
    public var rerollPrice = 0
    public var pending: Pending?

    public var kindsThisRound: [HandKind] = []
    public var lastKind: HandKind?
    public var hasDiscarded = false
    public var lastTally: Tally?
    public var lastReward: Reward?
    /// Quantas mãos foram jogadas na partida: muda a cada mão, para a tela contar a nova.
    public var handsPlayed = 0
    public var bestHand = 0
    var random: SeededGenerator

    public func card(_ card: Card) -> FairCard? { deck.first { $0.card == card } }

    public func has(_ trinket: Trinket) -> Bool { trinkets.contains { $0.kind == trinket } }

    /// A regra especial em vigor, só na rodada do leilão.
    public var rule: Auctioneer? { stage == .auction && !isShopping ? auctioneer : nil }

    public var handSize: Int {
        9 + (has(.accordion) ? kindsThisRound.count : 0) - (has(.sackRace) ? 1 : 0)
    }
    public var handsPerRound: Int { 3 + (has(.extraToken) ? 1 : 0) }
    public var discardsPerRound: Int { 3 + (has(.sackRace) ? 2 : 0) }
}
