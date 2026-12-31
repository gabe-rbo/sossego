import CardCore

/// Um jogo baixado: sequência de um naipe ou trinca. Aceita no máximo um curinga (coringa ou 2).
///
/// Quem decide se um conjunto de cartas vale é sempre `arrange`. Acrescentar uma carta é arrumar de novo
/// todas elas, então um curinga na ponta muda de lugar sozinho quando a sequência cresce.
public struct Meld: Codable, Hashable, Sendable {
    public enum Kind: Codable, Hashable, Sendable {
        case sequence(Suit)
        case set(Rank)
    }

    public let kind: Kind
    /// Em ordem. Em uma sequência, a carta `i` ocupa a posição `low + i`.
    public let cards: [Card]
    /// Posição da primeira carta de uma sequência: 1 é o ás baixo e 14, o ás alto. Zero em trincas.
    public let low: Int
    public let wild: Card?

    public var isCanastra: Bool { cards.count >= 7 }
    public var isClean: Bool { wild == nil }
    public var isSequence: Bool { low > 0 }

    /// A melhor arrumação das cartas, limpa se possível, ou `nil` se elas não formam jogo.
    ///
    /// - Parameter keeping: curinga do jogo que está sendo aumentado. Com `twosCanTurnNatural` desligado,
    ///   ele continua curinga para sempre.
    public static func arrange(_ cards: [Card], options: BuracoOptions, keeping: Card? = nil) -> Meld? {
        guard cards.count >= 3 else { return nil }
        if options.twosFormSets, cards.allSatisfy({ $0.rank == .two }) {
            return Meld(kind: .set(.two), cards: inSuitOrder(cards), low: 0, wild: nil)
        }
        var naturals: [Card] = [], flexible: [Card] = []
        for card in cards {
            if card.isJoker || card.rank == .two { flexible.append(card) } else { naturals.append(card) }
        }
        guard let first = naturals.first, flexible.count <= 2 else { return nil }
        let locked = options.twosCanTurnNatural ? nil : keeping

        if naturals.allSatisfy({ $0.suit == first.suit }),
           let meld = sequence(naturals, flexible, suit: first.suit!, locked: locked) {
            return meld
        }
        if options.sets.allows(first.rank!), naturals.count >= 2, flexible.count <= 1,
           naturals.allSatisfy({ $0.rank == first.rank }) {
            return Meld(kind: .set(first.rank!), cards: inSuitOrder(naturals) + flexible, low: 0, wild: flexible.first)
        }
        return nil
    }

    private static func inSuitOrder(_ cards: [Card]) -> [Card] {
        cards.sorted { ($0.suit!.rawValue, $0.id) < ($1.suit!.rawValue, $1.id) }
    }

    private static func sequence(_ naturals: [Card], _ flexible: [Card], suit: Suit, locked: Card?) -> Meld? {
        // Cada escolha diz qual 2 do naipe, se algum, fica no próprio lugar. O resto é curinga.
        let twos = flexible.filter { $0.suit == suit && $0 != locked }.sorted { $0.id < $1.id }
        for natural in twos.map(Optional.some) + [nil] {
            let wilds = flexible.filter { $0 != natural }
            guard wilds.count <= 1 else { continue }
            if let meld = place(naturals + (natural.map { [$0] } ?? []), wild: wilds.first, suit: suit) { return meld }
        }
        return nil
    }

    private static func place(_ naturals: [Card], wild: Card?, suit: Suit) -> Meld? {
        var slots = [Card?](repeating: nil, count: 15)
        var aces: [Card] = []
        for card in naturals {
            let position = card.rank!.rawValue
            if position == 1 { aces.append(card); continue }
            guard slots[position] == nil else { return nil }
            slots[position] = card
        }
        guard aces.count <= 2 else { return nil }
        aces.sort { $0.id < $1.id }
        let placements: [[Int]] = switch aces.count {
        case 0: [[]]
        case 1: [[1], [14]]
        default: [[1, 14]]
        }
        for placement in placements {
            var row = slots
            for (ace, position) in zip(aces, placement) { row[position] = ace }
            guard var low = row.firstIndex(where: { $0 != nil }), var high = row.lastIndex(where: { $0 != nil })
            else { continue }
            let gaps = (low...high).filter { row[$0] == nil }
            if let wild {
                if gaps.count == 1 {
                    row[gaps[0]] = wild
                } else if gaps.isEmpty, high < 14 {
                    high += 1
                    row[high] = wild
                } else if gaps.isEmpty, low > 1 {
                    low -= 1
                    row[low] = wild
                } else {
                    continue
                }
            } else if !gaps.isEmpty {
                continue
            }
            return Meld(kind: .sequence(suit), cards: row[low...high].map { $0! }, low: low, wild: wild)
        }
        return nil
    }

    /// Este jogo com mais cartas, ou `nil` se elas não cabem.
    public func adding(_ more: [Card], options: BuracoOptions) -> Meld? {
        guard more.allSatisfy(mayFit), let meld = Meld.arrange(cards + more, options: options, keeping: wild), meld.sameKind(as: self)
        else { return nil }
        return meld
    }

    /// Recusa rápida: naipe ou valor errado nunca cabe.
    private func mayFit(_ card: Card) -> Bool {
        guard let rank = card.rank, rank != .two else { return true }
        return switch kind {
        case .sequence(let suit): card.suit == suit && cards.count < 14
        case .set(let own): rank == own
        }
    }

    private func sameKind(as other: Meld) -> Bool { kind == other.kind }

    // MARK: Pontos

    /// Bônus de canastra, sem os pontos das cartas.
    public func bonus(_ options: BuracoOptions) -> Int {
        guard isCanastra else { return 0 }
        if kind == .set(.two) { return 1000 }
        guard isClean else { return options.dirtyPoints }
        if options.bigCanastras, isSequence {
            if cards.count == 14 { return 1000 }
            if cards.count == 13 { return 500 }
        }
        if options.fullSetIsBig, !isSequence, cards.count == 8 { return 1000 }
        return options.cleanPoints
    }

    /// Que carta o curinga substitui: o valor e, em uma sequência, o naipe. `nil` em um jogo limpo.
    public var wildStandsFor: (rank: Rank, suit: Suit?)? {
        guard let wild, let index = cards.firstIndex(of: wild) else { return nil }
        switch kind {
        case .set(let rank): return (rank, nil)
        case .sequence(let suit):
            let position = low + index
            return (Rank(rawValue: position == 14 ? 1 : position)!, suit)
        }
    }

    public func allowsGoingOut(_ options: BuracoOptions) -> Bool {
        isCanastra && (isClean || options.goingOut == .any)
    }
}
