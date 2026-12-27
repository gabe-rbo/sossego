import SuiteCore

/// Tudo o que se escolhe antes de jogar. Cada regra em que os cassinos divergem é um campo.
public struct BlackjackOptions: Codable, Hashable, Sendable {
    public enum Payout: String, CaseIterable, Codable, Sendable {
        case threeToTwo, sixToFive

        public var name: String { self == .threeToTwo ? "3 para 2" : "6 para 5" }
        /// O que um blackjack rende. As apostas são múltiplas de 10, então a conta é sempre exata.
        public func prize(_ bet: Int) -> Int { self == .threeToTwo ? bet * 3 / 2 : bet * 6 / 5 }
    }

    public enum Doubling: String, CaseIterable, Codable, Sendable {
        case any, nineToEleven, tenOrEleven

        public var name: String {
            switch self {
            case .any: "Com qualquer mão"
            case .nineToEleven: "Só com 9, 10 ou 11"
            case .tenOrEleven: "Só com 10 ou 11"
            }
        }

        func allows(_ value: HandValue) -> Bool {
            switch self {
            case .any: true
            case .nineToEleven: (9...11).contains(value.total)
            case .tenOrEleven: (10...11).contains(value.total)
            }
        }
    }

    // Não são regras: a variante pronta preserva estes três.
    public var level: ComputerLevel
    /// Pessoas à mesa, fora a banca. Com uma só, joga-se contra a banca.
    public var players: Int
    public var rounds: Int

    public var decks: Int
    public var payout: Payout
    /// A banca pede mais uma com 17 em que o ás vale 11.
    public var hitsSoft17: Bool
    public var doubling: Doubling
    public var doublesAfterSplit: Bool
    /// Em quantas mãos um par pode virar.
    public var maxHands: Int
    /// Desistir das duas primeiras cartas e perder só metade.
    public var surrenders: Bool
    public var insures: Bool
    /// A banca já recebe a segunda carta, fechada, e olha se tem blackjack antes de os outros jogarem. Sem isso ela só
    /// compra a segunda no fim, e um blackjack leva também o que se dobrou e dividiu.
    public var holeCard: Bool

    public init(
        level: ComputerLevel = .casual, players: Int = 4, rounds: Int = 20, decks: Int = 6, payout: Payout = .threeToTwo,
        hitsSoft17: Bool = false, doubling: Doubling = .any, doublesAfterSplit: Bool = true, maxHands: Int = 4,
        surrenders: Bool = true, insures: Bool = true, holeCard: Bool = true
    ) {
        self.level = level
        self.players = players
        self.rounds = rounds
        self.decks = decks
        self.payout = payout
        self.hitsSoft17 = hitsSoft17
        self.doubling = doubling
        self.doublesAfterSplit = doublesAfterSplit
        self.maxHands = maxHands
        self.surrenders = surrenders
        self.insures = insures
        self.holeCard = holeCard
    }

    public static let seatRange = 1...5
    public static let roundChoices = [10, 20, 40]
    public static let deckChoices = [2, 6, 8]

    /// Fichas de brincadeira com que cada um começa.
    public static let startingChips = 1000
    public static let minBet = 10
    public static let maxBet = 500

    public static let standard = BlackjackOptions()
    public static let presets: [(name: String, options: BlackjackOptions)] = [
        ("Americana", .standard),
        ("Europeia", BlackjackOptions(doubling: .nineToEleven, maxHands: 2, surrenders: false, holeCard: false)),
        ("Cassino mão-fechada", BlackjackOptions(
            decks: 8, payout: .sixToFive, hitsSoft17: true, doublesAfterSplit: false, maxHands: 2, surrenders: false)),
    ]

    public func with(rulesOf preset: BlackjackOptions) -> BlackjackOptions {
        var result = preset
        (result.level, result.players, result.rounds) = (level, players, rounds)
        return result
    }
}
