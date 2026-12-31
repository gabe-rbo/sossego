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

    public enum Deck: String, CaseIterable, Codable, Sendable {
        case full, short

        public var name: String { self == .full ? "Completo" : "Do 7 ao ás" }
    }

    /// O que acontece quando alguém joga um ás.
    public enum Ace: String, CaseIterable, Codable, Sendable {
        /// `again`: quem jogou joga outra carta em seguida.
        case skips, again, plain

        public var name: String {
            switch self {
            case .skips: "Pula o próximo"
            case .again: "Joga outra vez"
            case .plain: "Sem efeito"
            }
        }
    }

    // Não são regras: a variante pronta preserva estes três.
    public var level: ComputerLevel
    public var players: Int
    public var length: Length

    public var deckKind: Deck
    public var handSize: Int
    public var draw: Draw
    public var ace: Ace
    /// O oito pula o próximo.
    public var eightSkips: Bool
    /// A dama inverte o sentido da mesa.
    public var queenReverses: Bool
    /// Um valete pode cair sobre outro.
    public var jackOnJack: Bool
    /// Quatro curingas, que caem sobre qualquer carta e fazem o próximo comprar cinco. Só valem no baralho completo: no
    /// curto, tanta compra faz a rodada quase nunca acabar.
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
        endsOnSpecial: Bool = true, deckKind: Deck = .full, ace: Ace = .skips, eightSkips: Bool = false,
        queenReverses: Bool = true, jackOnJack: Bool = true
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
        self.deckKind = deckKind
        self.ace = ace
        self.eightSkips = eightSkips
        self.queenReverses = queenReverses
        self.jackOnJack = jackOnJack
    }

    public static let seatRange = 2...6
    public static let handSizes = [5, 7, 9]

    public static let standard = MauMauOptions()
    public static let presets: [(name: String, options: MauMauOptions)] = [
        ("Tradicional", .standard),
        ("Com curingas", MauMauOptions(jokers: true)),
        ("Alemão", MauMauOptions(handSize: 5, nines: false, deckKind: .short, ace: .again, eightSkips: true,
                                 queenReverses: false, jackOnJack: false)),
        ("Para crianças", MauMauOptions(handSize: 5, stacks: false, nines: false, announces: false)),
    ]

    public func with(rulesOf preset: MauMauOptions) -> MauMauOptions {
        var result = preset
        (result.level, result.players, result.length) = (level, players, length)
        return result
    }

    /// Dois baralhos em qualquer mesa.
    public var deck: [Card] {
        let all = [Card].decks(2, jokersPerDeck: usesJokers ? 2 : 0)
        guard deckKind == .short else { return all }
        return all.filter { $0.rank == .ace || $0.rank!.rawValue >= 7 }
    }

    public var usesJokers: Bool { jokers && deckKind == .full }

    /// Quantas cartas ela faz o próximo comprar.
    public func penalty(_ card: Card) -> Int { card.isJoker ? 5 : card.rank == .seven ? 2 : 0 }

    /// Se ela faz alguma coisa além de cair na mesa.
    public func isSpecial(_ card: Card) -> Bool {
        switch card.rank {
        case nil, .seven, .jack: true
        case .ace: ace != .plain
        case .eight: eightSkips
        case .nine: nines
        case .queen: queenReverses
        default: false
        }
    }

    /// Se ela faz o próximo perder a vez.
    func skips(_ card: Card) -> Bool { card.rank == .ace && ace == .skips || card.rank == .eight && eightSkips }

    /// Se ela pode ser a última da mão. O ás que pede outra carta nunca pode.
    func canEnd(_ card: Card) -> Bool {
        !(card.rank == .ace && ace == .again) && (endsOnSpecial || !isSpecial(card))
    }

    /// Se a carta cai sobre uma de valor `rank`, com `suit` para seguir.
    func fits(_ card: Card, on rank: Rank?, suit: Suit) -> Bool {
        if card.rank == .jack, rank == .jack { return jackOnJack }
        return card.choosesSuit || card.suit == suit || card.rank == rank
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
