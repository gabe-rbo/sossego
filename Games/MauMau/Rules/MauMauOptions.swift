import CardCore
import SuiteCore

/// Tudo o que se escolhe antes de jogar. Cada regra em que as mesas divergem é um campo.
public struct MauMauOptions: Codable, Hashable, Sendable {
    public enum Length: String, CaseIterable, Codable, Sendable {
        case oneRound, fifty, hundred

        /// Os pontos com que cada um começa. `nil` quando a partida é uma rodada só.
        public var points: Int? {
            switch self {
            case .oneRound: nil
            case .fifty: 50
            case .hundred: 100
            }
        }

        public var name: String { points.map { "Começando com \($0) pontos" } ?? "Uma rodada só" }
    }

    /// O que faz quem não tem o que jogar.
    public enum Draw: String, CaseIterable, Codable, Sendable {
        case one, untilPlayable

        public var name: String { self == .one ? "Uma carta" : "Até poder jogar" }
    }

    // Não são regras: a variante pronta preserva estes três.
    public var level: ComputerLevel
    public var players: Int
    public var length: Length

    public var handSize: Int
    public var draw: Draw
    /// Quatro curingas, que caem sobre qualquer carta e fazem o próximo comprar cinco.
    public var jokers: Bool
    /// Quem tem de comprar pode responder com outra carta de compra e passar a conta adiante.
    public var stacks: Bool
    /// O nove faz o jogador anterior comprar uma.
    public var nines: Bool
    /// Esquecer de avisar que vai ficar com uma carta custa duas.
    public var announces: Bool
    /// A última carta pode ser uma que tem efeito.
    public var endsOnSpecial: Bool

    public init(
        level: ComputerLevel = .casual, players: Int = 4, length: Length = .hundred, handSize: Int = 7,
        draw: Draw = .one, jokers: Bool = false, stacks: Bool = true, nines: Bool = true, announces: Bool = true,
        endsOnSpecial: Bool = true
    ) {
        self.level = level
        self.players = players
        self.length = length
        self.handSize = handSize
        self.draw = draw
        self.jokers = jokers
        self.stacks = stacks
        self.nines = nines
        self.announces = announces
        self.endsOnSpecial = endsOnSpecial
    }

    public static let seatRange = 2...6
    public static let handSizes = [5, 7, 9]

    public static let standard = MauMauOptions()
    public static let presets: [(name: String, options: MauMauOptions)] = [
        ("Tradicional", .standard),
        ("Com curingas", MauMauOptions(jokers: true)),
        ("Para crianças", MauMauOptions(handSize: 5, stacks: false, nines: false, announces: false)),
    ]

    public func with(rulesOf preset: MauMauOptions) -> MauMauOptions {
        var result = preset
        (result.level, result.players, result.length) = (level, players, length)
        return result
    }

    /// Dois baralhos em qualquer mesa.
    public var deck: [Card] { .decks(2, jokersPerDeck: jokers ? 2 : 0) }

    /// Quantas cartas ela faz o próximo comprar.
    public func penalty(_ card: Card) -> Int { card.isJoker ? 5 : card.rank == .seven ? 2 : 0 }

    /// Se ela faz alguma coisa além de cair na mesa.
    public func isSpecial(_ card: Card) -> Bool {
        switch card.rank {
        case nil, .ace, .seven, .jack, .queen: true
        case .nine: nines
        default: false
        }
    }
}

extension Card {
    /// Cai sobre qualquer carta, e quem joga diz o naipe.
    public var choosesSuit: Bool { isJoker || rank == .jack }

    /// O que ela custa a quem ficar com ela na mão.
    public var cost: Int {
        guard let rank else { return 20 }
        return rank == .ace ? 15 : min(rank.rawValue, 10)
    }
}
