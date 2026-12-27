import CardCore
import SuiteCore

/// Tudo o que se escolhe antes de jogar. Cada regra em que as mesas divergem é um campo.
public struct CachetaOptions: Codable, Hashable, Sendable {
    /// Quais cartas do valor seguinte ao da vira são curingas.
    public enum Wild: String, CaseIterable, Codable, Sendable {
        case sameColor, anySuit, none

        public var name: String {
            switch self {
            case .sameColor: "Só da cor da vira"
            case .anySuit: "De qualquer naipe"
            case .none: "Sem curinga"
            }
        }
    }

    public enum Lives: Int, CaseIterable, Codable, Sendable {
        case five = 5, seven = 7, ten = 10

        public var name: String { "\(rawValue) pontos" }
    }

    // Não são regras: a variante pronta preserva estes três.
    public var level: ComputerLevel
    /// De 2 a 4, contando o jogador.
    public var players: Int
    public var lives: Lives

    public var wild: Wild
    /// Quem bate com a carta que alguém descartou pode pegá-la fora da vez.
    public var claimsOutOfTurn: Bool
    /// Bater com as dez cartas encaixadas tira 2 pontos dos outros, em vez de 1.
    public var tenCardsCostTwo: Bool
    /// O curinga que passou pelo lixo vale só como a carta que é.
    public var discardedWildIsPlain: Bool

    public init(
        level: ComputerLevel = .casual, players: Int = 4, lives: Lives = .ten, wild: Wild = .sameColor,
        claimsOutOfTurn: Bool = true, tenCardsCostTwo: Bool = true, discardedWildIsPlain: Bool = true
    ) {
        self.level = level
        self.players = players
        self.lives = lives
        self.wild = wild
        self.claimsOutOfTurn = claimsOutOfTurn
        self.tenCardsCostTwo = tenCardsCostTwo
        self.discardedWildIsPlain = discardedWildIsPlain
    }

    public static let standard = CachetaOptions()
    public static let presets: [(name: String, options: CachetaOptions)] = [
        ("Cacheta", .standard), ("Curinga de todo naipe", CachetaOptions(wild: .anySuit)),
        ("Pife, sem curinga", CachetaOptions(wild: .none)),
    ]

    public func with(rulesOf preset: CachetaOptions) -> CachetaOptions {
        var result = preset
        (result.level, result.players, result.lives) = (level, players, lives)
        return result
    }

    /// A carta é do valor seguinte ao da vira, na cor certa.
    public func isWild(_ card: Card, vira: Card) -> Bool {
        guard wild != .none, card.rank!.rawValue == vira.rank!.rawValue % 13 + 1 else { return false }
        return wild == .anySuit || card.suit!.isRed == vira.suit!.isRed
    }
}
