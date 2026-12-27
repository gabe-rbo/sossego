import SuiteCore

/// Tudo o que se escolhe antes de jogar.
public struct PoquerOptions: Codable, Hashable, Sendable {
    /// Até onde se pode aumentar uma aposta.
    public enum Limit: String, CaseIterable, Codable, Sendable {
        case none, pot, fixed

        public var name: String {
            switch self {
            case .none: "Sem limite"
            case .pot: "Até o pote"
            case .fixed: "Valor fixo"
            }
        }
    }

    // Não são regras: a variante pronta preserva estes dois.
    public var level: ComputerLevel
    public var players: Int

    public var limit: Limit
    /// Fichas de brincadeira com que cada um começa.
    public var stack: Int
    /// De quantas em quantas mãos os blinds sobem. Zero: nunca.
    public var growth: Int
    /// Todos põem um pouco no pote antes de cada mão.
    public var hasAnte: Bool

    public init(
        level: ComputerLevel = .casual, players: Int = 4, limit: Limit = .none, stack: Int = 1000, growth: Int = 8,
        hasAnte: Bool = false
    ) {
        self.level = level
        self.players = players
        self.limit = limit
        self.stack = stack
        self.growth = growth
        self.hasAnte = hasAnte
    }

    public static let seatRange = 2...6
    public static let stackChoices = [500, 1000, 2000]
    public static let growthChoices = [4, 8, 15, 0]
    /// Toda aposta é múltipla da menor ficha, e a sobra de um pote dividido também.
    public static let chip = 5

    public static let standard = PoquerOptions()
    public static let presets: [(name: String, options: PoquerOptions)] = [
        ("Torneio", .standard),
        ("Rápido", PoquerOptions(stack: 500, growth: 4, hasAnte: true)),
        ("Até o pote", PoquerOptions(limit: .pot)),
        ("Limite fixo", PoquerOptions(limit: .fixed)),
    ]

    public func with(rulesOf preset: PoquerOptions) -> PoquerOptions {
        var result = preset
        (result.level, result.players) = (level, players)
        return result
    }

    private static let blinds = [20, 30, 40, 60, 100, 150, 200, 300, 400, 600, 1000]

    /// O big blind da mão de número `hand`, contado de 1. O small é a metade.
    public func bigBlind(hand: Int) -> Int {
        guard growth > 0 else { return Self.blinds[0] }
        let step = (hand - 1) / growth, last = Self.blinds.count - 1
        return step <= last ? Self.blinds[step] : Self.blinds[last] << min(20, step - last)
    }

    public func ante(hand: Int) -> Int { hasAnte ? max(Self.chip, bigBlind(hand: hand) / 50 * Self.chip) : 0 }
}
