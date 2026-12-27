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
        case plain, short, twoSuits, rich

        public var name: String {
            switch self {
            case .plain: "Da casa"
            case .short: "Curto"
            case .twoSuits: "Dois naipes"
            case .rich: "Do festeiro"
            }
        }

        public var text: String {
            switch self {
            case .plain: "As 52 cartas e um descarte a mais por rodada."
            case .short: "Sem as cartas de 2 a 5: 36 cartas."
            case .twoSuits: "Só copas e espadas, em dobro."
            case .rich: "As 52 cartas e R$ 12 a mais no começo."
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

/// O que foi preso numa carta.
public enum Enhancement: String, CaseIterable, Codable, Sendable {
    case ribbon, glitter, mirror, coin, rainbow, stamp

    public var name: String {
        switch self {
        case .ribbon: "Fita"
        case .glitter: "Purpurina"
        case .mirror: "Espelho"
        case .coin: "Moeda"
        case .rainbow: "Furta-cor"
        case .stamp: "Carimbo"
        }
    }

    public var text: String {
        switch self {
        case .ribbon: "+30 pontos ao pontuar."
        case .glitter: "+4 de multiplicador ao pontuar."
        case .mirror: "Multiplica por 1,5 ao pontuar."
        case .coin: "Rende R$ 3 se estiver na mão quando a rodada for vencida."
        case .rainbow: "Vale como qualquer naipe."
        case .stamp: "Tudo nela conta duas vezes."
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
    case highCard, pair, twoPair, trips, straight, flush, fullHouse, quads, straightFlush
    /// Só com cartas acrescentadas ou enfeitadas.
    case quints, flushHouse, flushQuints

    public static func < (a: HandKind, b: HandKind) -> Bool { a.rawValue < b.rawValue }

    public var name: String {
        ["Carta alta", "Par", "Dois pares", "Trinca", "Sequência", "Naipe", "Casa cheia", "Quadra",
         "Sequência de naipe", "Quina", "Casa de naipe", "Quina de naipe"][rawValue]
    }

    /// Pontos e multiplicador no nível 1, e quanto cada nível soma.
    var table: (points: Int, mult: Int, morePoints: Int, moreMult: Int) {
        switch self {
        case .highCard: (10, 1, 10, 1)
        case .pair: (15, 2, 15, 1)
        case .twoPair: (25, 2, 20, 1)
        case .trips: (35, 3, 20, 2)
        case .straight: (40, 4, 30, 3)
        case .flush: (45, 4, 20, 2)
        case .fullHouse: (50, 4, 25, 2)
        case .quads: (70, 7, 30, 3)
        case .straightFlush: (110, 8, 40, 4)
        case .quints: (130, 12, 35, 3)
        case .flushHouse: (150, 14, 40, 4)
        case .flushQuints: (170, 16, 50, 3)
        }
    }

    public func base(level: Int) -> (points: Int, mult: Int) {
        (table.points + table.morePoints * (level - 1), table.mult + table.moreMult * (level - 1))
    }
}

/// A regra especial do leilão, a terceira rodada de cada noite.
public enum Auctioneer: String, CaseIterable, Codable, Sendable {
    case drizzle, dew, dust, termites, grumpy, fiveOnly, noDiscards, tightHand, noRepeat, hurry, halfBase, tax, greedy

    public var name: String {
        switch self {
        case .drizzle: "Chuva fina"
        case .dew: "Sereno"
        case .dust: "Poeira"
        case .termites: "Cupim"
        case .grumpy: "Mau humor"
        case .fiveOnly: "Fila fechada"
        case .noDiscards: "Sem troco"
        case .tightHand: "Mesa apertada"
        case .noRepeat: "Plateia exigente"
        case .hurry: "Pressa"
        case .halfBase: "Pregão baixo"
        case .tax: "Pedágio"
        case .greedy: "Lance alto"
        }
    }

    public var text: String {
        switch self {
        case .drizzle: "As cartas de ouros não contam."
        case .dew: "As cartas de copas não contam."
        case .dust: "As cartas de espadas não contam."
        case .termites: "As cartas de paus não contam."
        case .grumpy: "Valetes, damas e reis não contam."
        case .fiveOnly: "Cada mão precisa ter cinco cartas."
        case .noDiscards: "Não há descartes."
        case .tightHand: "Você segura duas cartas a menos."
        case .noRepeat: "Cada tipo de mão vale uma vez só."
        case .hurry: "Só duas mãos."
        case .halfBase: "O tipo de mão vale a metade."
        case .tax: "Cada mão jogada custa R$ 2."
        case .greedy: "A meta é uma vez e meia maior."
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
    public var interest = 0
    public var extra = 0

    public init(stage: Int = 0, hands: Int = 0, interest: Int = 0, extra: Int = 0) {
        self.stage = stage
        self.hands = hands
        self.interest = interest
        self.extra = extra
    }

    public var total: Int { stage + hands + interest + extra }
}

public enum FairMove: Codable, Equatable, Sendable {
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
    public static let nights = 8
    public static let trinketSlots = 5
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
    /// Quantas mãos seguidas do mesmo tipo.
    public var streak = 0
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

    public var handSize: Int { 8 + (has(.accordion) ? 2 : 0) - (rule == .tightHand ? 2 : 0) }
    public var handsPerRound: Int { rule == .hurry ? 2 : 4 + (has(.secondWind) ? 1 : 0) }
    public var discardsPerRound: Int {
        rule == .noDiscards ? 0 : 3 + (has(.swap) ? 2 : 0) + (deckStyle == .plain ? 1 : 0)
    }
}
