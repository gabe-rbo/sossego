import CardCore
import SuiteCore

/// Tudo o que se escolhe antes de jogar. Cada regra em que as mesas divergem é um campo.
public struct CachetaOptions: Codable, Hashable, Sendable {
    /// Quais cartas são curingas: as do valor seguinte ao da vira, os dois em toda rodada ou nenhuma.
    public enum Wild: String, CaseIterable, Codable, Sendable {
        case sameColor, anySuit, deuces, none

        public var name: String {
            switch self {
            case .sameColor: "Só da cor da vira"
            case .anySuit: "De qualquer naipe"
            case .deuces: "Sempre o 2"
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
    /// Bater com as dez cartas encaixadas tira 1 ponto a mais dos outros.
    public var tenCardsCostTwo: Bool
    /// O curinga que passou pelo lixo vale só como a carta que é.
    public var discardedWildIsPlain: Bool
    /// Os quatro coringas impressos entram no baralho e são sempre curingas, mesmo depois de passar pelo lixo.
    public var jokers: Bool
    /// A trinca pode repetir naipe.
    public var repeatsSuits: Bool
    /// Antes de cada rodada, quem não gostou da mão pode correr e perder 1 ponto. Em troca, perder jogando custa 2.
    public var allowsRunning: Bool

    public init(
        level: ComputerLevel = .casual, players: Int = 4, lives: Lives = .ten, wild: Wild = .sameColor,
        claimsOutOfTurn: Bool = true, tenCardsCostTwo: Bool = true, discardedWildIsPlain: Bool = true,
        jokers: Bool = false, repeatsSuits: Bool = false, allowsRunning: Bool = false
    ) {
        self.level = level
        self.players = players
        self.lives = lives
        self.wild = wild
        self.claimsOutOfTurn = claimsOutOfTurn
        self.tenCardsCostTwo = tenCardsCostTwo
        self.discardedWildIsPlain = discardedWildIsPlain
        self.jokers = jokers
        self.repeatsSuits = repeatsSuits
        self.allowsRunning = allowsRunning
    }

    public static let standard = CachetaOptions()
    public static let presets: [(name: String, options: CachetaOptions)] = [
        ("Cacheta", .standard), ("Curinga de todo naipe", CachetaOptions(wild: .anySuit)),
        ("Pife, sem curinga", CachetaOptions(wild: .none)),
        ("Coringa do baralho", CachetaOptions(wild: .none, jokers: true)),
        ("Com direito a correr", CachetaOptions(allowsRunning: true)),
    ]

    public func with(rulesOf preset: CachetaOptions) -> CachetaOptions {
        var result = preset
        (result.level, result.players, result.lives) = (level, players, lives)
        return result
    }

    /// Os dois baralhos desta mesa.
    public var deck: [Card] { .decks(2, jokersPerDeck: jokers ? 2 : 0) }

    /// A carta substitui outras nesta rodada. A vira nunca é um coringa impresso.
    public func isWild(_ card: Card, vira: Card) -> Bool {
        guard let rank = card.rank, let suit = card.suit else { return true }
        if wild == .deuces { return rank == .two }
        guard wild != .none, rank.rawValue == vira.rank!.rawValue % 13 + 1 else { return false }
        return wild == .anySuit || suit.isRed == vira.suit!.isRed
    }

    /// Pontos que cada um dos outros perde para esta batida.
    func cost(of win: CachetaWin) -> Int {
        (allowsRunning ? 2 : 1) + (win.usesTen && tenCardsCostTwo ? 1 : 0)
    }
}
