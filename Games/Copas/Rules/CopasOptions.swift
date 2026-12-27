import CardCore
import SuiteCore

/// Tudo o que se escolhe antes de jogar. Cada regra em que as mesas divergem é um campo.
public struct CopasOptions: Codable, Hashable, Sendable {
    /// O que acontece quando alguém leva todas as copas e a dama de espadas.
    public enum Moon: String, CaseIterable, Codable, Sendable {
        case othersGain, selfLoses

        public var name: String { self == .othersGain ? "Os outros somam 26" : "Quem acertou desconta 26" }
    }

    public enum Target: Int, CaseIterable, Codable, Sendable {
        case short = 50, standard = 100

        public var name: String { "Até \(rawValue) pontos" }
    }

    // Não são regras: a variante pronta preserva estes dois.
    public var level: ComputerLevel
    public var target: Target

    /// Troca três cartas: à esquerda, à direita, em frente e, na quarta rodada, ninguém passa.
    public var passes: Bool
    /// Na primeira vaza já pode cair copas e a dama de espadas.
    public var pointsOnFirstTrick: Bool
    /// A dama de espadas também abre as copas.
    public var queenBreaksHearts: Bool
    /// O valete de ouros desconta 10 de quem o leva.
    public var jackOfDiamonds: Bool
    public var moon: Moon

    public init(
        level: ComputerLevel = .casual, target: Target = .standard, passes: Bool = true,
        pointsOnFirstTrick: Bool = false, queenBreaksHearts: Bool = false, jackOfDiamonds: Bool = false,
        moon: Moon = .othersGain
    ) {
        self.level = level
        self.target = target
        self.passes = passes
        self.pointsOnFirstTrick = pointsOnFirstTrick
        self.queenBreaksHearts = queenBreaksHearts
        self.jackOfDiamonds = jackOfDiamonds
        self.moon = moon
    }

    public static let standard = CopasOptions()
    public static let presets: [(name: String, options: CopasOptions)] = [
        ("Tradicional", .standard), ("Com valete de ouros", CopasOptions(jackOfDiamonds: true)),
    ]

    public func with(rulesOf preset: CopasOptions) -> CopasOptions {
        var result = preset
        (result.level, result.target) = (level, target)
        return result
    }

    /// Pontos que a carta dá a quem leva a vaza.
    public func points(_ card: Card) -> Int {
        if card.suit == .hearts { return 1 }
        if card == .queenOfSpades { return 13 }
        return jackOfDiamonds && card == .jackOfDiamonds ? -10 : 0
    }

    public func points(_ cards: some Sequence<Card>) -> Int { cards.reduce(0) { $0 + points($1) } }
}

extension Card {
    public static let queenOfSpades = Card(.queen, .spades)
    public static let jackOfDiamonds = Card(.jack, .diamonds)
    static let twoOfClubs = Card(.two, .clubs)

    /// Copas ou a dama de espadas.
    public var isPenalty: Bool { suit == .hearts || self == .queenOfSpades }
    /// De 0 (o dois) a 12 (o ás).
    public var power: Int { (rank!.rawValue + 11) % 13 }
}
