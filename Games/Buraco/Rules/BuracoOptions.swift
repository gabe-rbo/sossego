import CardCore
import SuiteCore

/// Tudo o que se escolhe antes de jogar. Cada regra em que as mesas brasileiras divergem é um campo.
public struct BuracoOptions: Hashable, Sendable {
    public enum Table: String, CaseIterable, Codable, Sendable {
        case duel, pairs

        public var name: String { self == .duel ? "Um contra um" : "Em duplas" }
        public var seatCount: Int { self == .duel ? 2 : 4 }
    }

    /// Que cartas podem formar trinca. O 2 é sempre curinga em uma trinca, nunca o valor dela.
    public enum SetRule: String, CaseIterable, Codable, Sendable {
        case none, aces, acesAndKings, any

        public var name: String {
            switch self {
            case .none: "Não valem"
            case .aces: "Só de ases"
            case .acesAndKings: "De ases e de reis"
            case .any: "De qualquer valor"
            }
        }

        func allows(_ rank: Rank) -> Bool {
            switch self {
            case .none: false
            case .aces: rank == .ace
            case .acesAndKings: rank == .ace || rank == .king
            case .any: rank != .two
            }
        }
    }

    public enum Pile: String, CaseIterable, Codable, Sendable {
        /// Só a carta de cima aparece, e quem leva o lixo precisa usá-la na hora.
        case closed
        /// Todas aparecem e o lixo pode ser levado sem condição.
        case open

        public var name: String { self == .closed ? "Fechado" : "Aberto" }
    }

    /// A canastra que a dupla precisa ter para bater.
    public enum GoingOut: String, CaseIterable, Codable, Sendable {
        case any, clean

        public var name: String { self == .any ? "Limpa ou suja" : "Só limpa" }
    }

    /// Quando perde pontos quem termina a rodada sem ter pegado o morto.
    public enum MortoPenalty: String, CaseIterable, Codable, Sendable {
        case never, ifOtherTook, always

        public var name: String {
            switch self {
            case .never: "Não perde"
            case .ifOtherTook: "−100 se o outro lado pegou"
            case .always: "−100 sempre"
            }
        }
    }

    public enum Target: Int, CaseIterable, Codable, Sendable {
        case singleHand = 0, brief = 1000, short = 1500, medium = 2000, standard = 3000, long = 5000

        public var name: String { self == .singleHand ? "Uma rodada" : "\(rawValue.formatted(.number.locale(.init(identifier: "pt_BR")))) pontos" }
    }

    // Não são regras: as variantes prontas preservam estes três.
    public var table: Table
    public var level: ComputerLevel
    public var target: Target

    /// Cartas de cada um no começo da rodada. Os mortos têm sempre 11.
    public var handSize: Int
    /// Coringas no baralho: nenhum, dois ou quatro. Sem eles, só os 2 são curingas.
    public var jokerCount: Int
    public var sets: SetRule
    /// Três ou mais 2 formam um jogo só deles, sem curinga, e a canastra de 2 vale 1000.
    public var twosFormSets: Bool
    /// O 2 que servia de curinga vira carta comum, e a canastra fica limpa, quando a sequência do naipe
    /// dele chega à posição certa.
    public var twosCanTurnNatural: Bool
    public var pile: Pile
    /// No lixo fechado, a carta de cima também pode ir para um jogo já baixado.
    public var pileFitsMelds: Bool
    /// Para entrar em um jogo já baixado, a carta de cima precisa ir com ao menos mais uma da mão, no mesmo jogo. Em um
    /// jogo novo isso acontece sempre.
    public var pileNeedsHandCard: Bool

    public var goingOut: GoingOut
    /// Bater exige descartar a última carta. Não vale para pegar o morto.
    public var mustDiscardToGoOut: Bool
    public var mortoPenalty: MortoPenalty
    /// Quando o monte acaba, um morto que ninguém pegou vira monte. Sem isso, a rodada termina.
    public var mortoBecomesStock: Bool
    /// Pontos que a primeira baixada da rodada precisa somar, ou zero.
    public var openingMinimum: Int
    /// O mínimo vale desde o começo, e não só a partir da metade dos pontos da partida.
    public var openingAlways: Bool

    public var jokerPoints: Int
    /// Pontos de cada 2, como curinga ou no próprio lugar.
    public var twoPoints: Int
    public var acePoints: Int
    public var dirtyPoints: Int
    public var cleanPoints: Int
    /// Canastra limpa de 13 cartas vale 500 e a de ás a ás, 1000.
    public var bigCanastras: Bool
    /// As oito cartas de um valor, sem curinga, valem 1000.
    public var fullSetIsBig: Bool
    /// Bônus por bater.
    public var goingOutPoints: Int

    public init(
        table: Table = .duel, level: ComputerLevel = .casual, target: Target = .short,
        handSize: Int = 11, jokerCount: Int = 4, sets: SetRule = .any, twosFormSets: Bool = false,
        twosCanTurnNatural: Bool = true, pile: Pile = .closed, pileFitsMelds: Bool = true,
        pileNeedsHandCard: Bool = false,
        goingOut: GoingOut = .any, mustDiscardToGoOut: Bool = false, mortoPenalty: MortoPenalty = .ifOtherTook,
        mortoBecomesStock: Bool = true, openingMinimum: Int = 0, openingAlways: Bool = false,
        jokerPoints: Int = 20, twoPoints: Int = 10, acePoints: Int = 15, dirtyPoints: Int = 100,
        cleanPoints: Int = 200, bigCanastras: Bool = true, fullSetIsBig: Bool = false, goingOutPoints: Int = 100
    ) {
        self.table = table
        self.level = level
        self.target = target
        self.handSize = handSize
        self.jokerCount = jokerCount
        self.sets = sets
        self.twosFormSets = twosFormSets
        self.twosCanTurnNatural = twosCanTurnNatural
        self.pile = pile
        self.pileFitsMelds = pileFitsMelds
        self.pileNeedsHandCard = pileNeedsHandCard
        self.goingOut = goingOut
        self.mustDiscardToGoOut = mustDiscardToGoOut
        self.mortoPenalty = mortoPenalty
        self.mortoBecomesStock = mortoBecomesStock
        self.openingMinimum = openingMinimum
        self.openingAlways = openingAlways
        self.jokerPoints = jokerPoints
        self.twoPoints = twoPoints
        self.acePoints = acePoints
        self.dirtyPoints = dirtyPoints
        self.cleanPoints = cleanPoints
        self.bigCanastras = bigCanastras
        self.fullSetIsBig = fullSetIsBig
        self.goingOutPoints = goingOutPoints
    }

    // MARK: Escolhas

    public static let handSizes = [9, 11, 13, 15]
    public static let jokerCounts = [0, 2, 4]
    public static let openingMinimums = [0, 50, 75, 90, 100, 120]
    public static let jokerValues = [10, 15, 20, 25, 30, 50]
    public static let twoValues = [5, 10, 15, 20, 25]
    public static let aceValues = [10, 15, 20]
    public static let dirtyValues = [50, 100, 150, 200]
    public static let cleanValues = [200, 250, 300, 400, 500]
    public static let goingOutValues = [0, 50, 100, 150, 200]

    /// Com trinca, e bate com canastra suja.
    public static let closed = BuracoOptions()
    /// "Sem trinca, bate limpa".
    public static let stbl = BuracoOptions(sets: .none, goingOut: .clean)
    public static let open = BuracoOptions(sets: .none, pile: .open, goingOut: .clean)
    /// Lixo fechado só com os 2 de curinga, trinca de ases e batida com limpa. A carta de cima do lixo sempre vai com
    /// outra da mão.
    public static let withoutJokers = BuracoOptions(
        jokerCount: 0, sets: .aces, pileNeedsHandCard: true, goingOut: .clean, openingMinimum: 75, twoPoints: 15,
        bigCanastras: false)

    public static let presets: [(name: String, options: BuracoOptions)] = [
        ("Fechado", .closed), ("STBL", .stbl), ("Aberto", .open), ("Só o 2 de curinga", .withoutJokers),
    ]

    /// As regras de `preset` com a mesa, o nível e a duração atuais.
    public func with(rulesOf preset: BuracoOptions) -> BuracoOptions {
        var result = preset
        (result.table, result.level, result.target) = (table, level, target)
        return result
    }

    /// Se as regras são as mesmas, sem olhar a mesa, o nível nem a duração.
    public func hasSameRules(as other: BuracoOptions) -> Bool { with(rulesOf: other) == self }

    // MARK: Consequências

    public var seatCount: Int { table.seatCount }
    /// Com dois jogadores, cada um é o seu próprio lado.
    public func team(of seat: Int) -> Int { seat % 2 }

    /// Pontos da carta, na mesa ou na mão.
    public func points(_ card: Card) -> Int {
        guard let rank = card.rank else { return jokerPoints }
        switch rank {
        case .ace: return acePoints
        case .two: return twoPoints
        case .three, .four, .five, .six, .seven: return 5
        default: return 10
        }
    }

    public func points(_ cards: some Sequence<Card>) -> Int { cards.reduce(0) { $0 + points($1) } }

    /// Se a primeira baixada de um lado com este placar precisa somar o mínimo.
    func needsOpening(score: Int) -> Bool {
        guard openingMinimum > 0 else { return false }
        return openingAlways || (target != .singleHand && score * 2 >= target.rawValue)
    }

    /// Os dois baralhos desta mesa, em ordem.
    public var deck: [Card] { .decks(2, jokersPerDeck: jokerCount / 2) }
}
