public enum Suit: Int, CaseIterable, Codable, Sendable {
    case clubs, diamonds, hearts, spades

    public var isRed: Bool { self == .diamonds || self == .hearts }
    public var name: String { ["paus", "ouros", "copas", "espadas"][rawValue] }
}

public enum Rank: Int, CaseIterable, Codable, Sendable, Comparable {
    case ace = 1, two, three, four, five, six, seven, eight, nine, ten, jack, queen, king

    public static func < (a: Rank, b: Rank) -> Bool { a.rawValue < b.rawValue }

    /// Índice impresso na carta.
    public var symbol: String {
        switch self {
        case .ace: "A"
        case .jack: "J"
        case .queen: "Q"
        case .king: "K"
        default: String(rawValue)
        }
    }

    public var name: String {
        ["ás", "dois", "três", "quatro", "cinco", "seis", "sete", "oito", "nove", "dez",
         "valete", "dama", "rei"][rawValue - 1]
    }
}

/// Uma carta física. Duas cartas iguais de baralhos diferentes são valores diferentes, então o
/// valor serve de identidade em animações, conjuntos e dicionários.
///
/// Ser curinga é decisão das regras de cada jogo, não da carta: no buraco o 2 também substitui
/// outras cartas. Aqui só existe `isJoker`, que diz o que está impresso nela.
public struct Card: Hashable, Sendable, Identifiable {
    /// `baralho * 54 + posição`. Posições de 0 a 51 são as cartas comuns; 52 e 53, os coringas.
    public let id: Int

    static let slotsPerDeck = 54

    public init(_ rank: Rank, _ suit: Suit, deck: Int = 0) {
        precondition(deck >= 0)
        id = deck * Self.slotsPerDeck + suit.rawValue * 13 + rank.rawValue - 1
    }

    private init(id: Int) { self.id = id }

    /// `number` é 0 ou 1: cada baralho tem no máximo dois coringas.
    public static func joker(_ number: Int, deck: Int = 0) -> Card {
        precondition(deck >= 0 && (0...1).contains(number))
        return Card(id: deck * slotsPerDeck + 52 + number)
    }

    public var deck: Int { id / Self.slotsPerDeck }
    private var slot: Int { id % Self.slotsPerDeck }

    public var isJoker: Bool { slot >= 52 }
    public var rank: Rank? { isJoker ? nil : Rank(rawValue: slot % 13 + 1) }
    public var suit: Suit? { isJoker ? nil : Suit(rawValue: slot / 13) }

    public var name: String {
        guard let rank, let suit else { return "coringa" }
        return "\(rank.name) de \(suit.name)"
    }
}

/// Salva só o número, para arquivos pequenos.
extension Card: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let id = try container.decode(Int.self)
        guard id >= 0 else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Carta inválida: \(id)")
        }
        self.init(id: id)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(id)
    }
}

extension Card: CustomStringConvertible {
    public var description: String {
        guard let rank, let suit else { return "★\(deck)" }
        return rank.symbol + ["♣", "♦", "♥", "♠"][suit.rawValue] + (deck > 0 ? "'\(deck)" : "")
    }
}

extension [Card] {
    /// Baralhos completos em ordem. `decks: 2, jokersPerDeck: 2` dá as 108 cartas do buraco.
    public static func decks(_ decks: Int = 1, jokersPerDeck: Int = 0) -> [Card] {
        precondition(decks > 0 && (0...2).contains(jokersPerDeck))
        return (0..<decks).flatMap { deck in
            Suit.allCases.flatMap { suit in Rank.allCases.map { Card($0, suit, deck: deck) } }
                + (0..<jokersPerDeck).map { Card.joker($0, deck: deck) }
        }
    }

    /// Ordena uma mão para exibição: por naipe e depois por valor, com os coringas no fim.
    public func sortedForHand() -> [Card] {
        sorted { a, b in
            (a.isJoker ? 1 : 0, a.suit?.rawValue ?? 0, a.rank?.rawValue ?? 0, a.id)
                < (b.isJoker ? 1 : 0, b.suit?.rawValue ?? 0, b.rank?.rawValue ?? 0, b.id)
        }
    }
}
