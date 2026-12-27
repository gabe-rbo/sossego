import CardCore

/// Quanto vale uma mão: o maior total que não passa de 21, com um ás valendo 11 se couber.
public struct HandValue: Hashable, Sendable {
    /// Com todo ás valendo 1.
    public private(set) var hard = 0
    public private(set) var hasAce = false

    public init() {}
    public init(_ cards: some Sequence<Card>) { for card in cards { add(card.points) } }

    /// `points` vai de 1, o ás, a 10.
    mutating func add(_ points: Int) {
        hard += points
        if points == 1 { hasAce = true }
    }

    func adding(_ points: Int) -> HandValue {
        var next = self
        next.add(points)
        return next
    }

    /// Um ás está valendo 11.
    public var isSoft: Bool { hasAce && hard <= 11 }
    public var total: Int { isSoft ? hard + 10 : hard }
    public var isBust: Bool { hard > 21 }
}

extension Card {
    /// De 1, o ás, a 10, as figuras.
    public var points: Int { min(10, rank!.rawValue) }
}

extension [Card] {
    /// Ás e dez nas duas primeiras cartas. Depois de dividir um par, é só um 21.
    public var isNatural: Bool { count == 2 && HandValue(self).total == 21 }
}
