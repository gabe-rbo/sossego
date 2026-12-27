import CardCore

/// Uma rodada de copas em bits, para jogar milhares de finais por segundo.
///
/// A carta é `naipe * 13 + força`, com o ás na posição 12.
struct CopasEngine {
    struct Config {
        var pointsOnFirstTrick: Bool
        var queenBreaksHearts: Bool
        var jackOfDiamonds: Bool
        var selfLosesOnMoon: Bool
    }

    static let queen = bit(Card.queenOfSpades), jack = bit(Card.jackOfDiamonds), twoOfClubs = bit(Card.twoOfClubs)
    static let hearts = suitMask(Suit.hearts.rawValue), spades = suitMask(Suit.spades.rawValue)
    /// Rei e ás de espadas: o que obriga a levar a dama.
    static let highSpades: UInt64 = 0b11 << UInt64(Suit.spades.rawValue * 13 + 11)

    static func index(_ card: Card) -> Int { card.suit!.rawValue * 13 + card.power }
    static func bit(_ card: Card) -> UInt64 { 1 << UInt64(index(card)) }
    static func suitMask(_ suit: Int) -> UInt64 { 0x1FFF << UInt64(suit * 13) }
    static func mask(_ cards: some Sequence<Card>) -> UInt64 { cards.reduce(0) { $0 | bit($1) } }

    let config: Config
    var hands = SIMD4<UInt64>()
    var turn = 0
    /// Cartas da vaza em andamento: naipe que abriu, a maior até agora e de quem é.
    var played = 0
    var leadSuit = 0
    var top = 0
    var topSeat = 0
    var trick: UInt64 = 0
    var isFirstTrick = false
    var isHeartsBroken = false
    /// Cartas já levadas por cada lugar.
    var taken = SIMD4<UInt64>()

    init(config: Config) { self.config = config }

    // MARK: Regras

    var legal: UInt64 {
        let hand = hands[turn]
        if played == 0 {
            if isFirstTrick { return Self.twoOfClubs }
            let others = hand & ~Self.hearts
            return isHeartsBroken || others == 0 ? hand : others
        }
        let following = hand & Self.suitMask(leadSuit)
        if following != 0 { return following }
        if isFirstTrick, !config.pointsOnFirstTrick {
            let harmless = hand & ~(Self.hearts | Self.queen)
            if harmless != 0 { return harmless }
        }
        return hand
    }

    mutating func play(_ card: UInt64) {
        let index = card.trailingZeroBitCount
        hands[turn] &= ~card
        trick |= card
        if card & Self.hearts != 0 || (config.queenBreaksHearts && card == Self.queen) { isHeartsBroken = true }
        if played == 0 {
            (leadSuit, top, topSeat) = (index / 13, index, turn)
        } else if index / 13 == leadSuit, index > top {
            (top, topSeat) = (index, turn)
        }
        played += 1
        if played < 4 {
            turn = (turn + 1) & 3
            return
        }
        taken[topSeat] |= trick
        turn = topSeat
        (played, trick, isFirstTrick) = (0, 0, false)
    }

    var isOver: Bool { played == 0 && hands[turn] == 0 }

    func points(of cards: UInt64) -> Int {
        (cards & Self.hearts).nonzeroBitCount + (cards & Self.queen != 0 ? 13 : 0)
            - (config.jackOfDiamonds && cards & Self.jack != 0 ? 10 : 0)
    }

    /// Pontos finais de cada lugar, com a lua.
    var finalPoints: SIMD4<Int> {
        var points = SIMD4<Int>()
        for seat in 0..<4 { points[seat] = self.points(of: taken[seat]) }
        for seat in 0..<4 where taken[seat] & (Self.hearts | Self.queen) == Self.hearts | Self.queen {
            if config.selfLosesOnMoon {
                points[seat] -= 52
            } else {
                for other in 0..<4 { points[other] += other == seat ? -26 : 26 }
            }
        }
        return points
    }

    // MARK: Um jeito razoável de jogar

    private static func lowest(_ cards: UInt64) -> UInt64 { cards & (0 &- cards) }
    private static func highest(_ cards: UInt64) -> UInt64 { 1 << UInt64(63 - cards.leadingZeroBitCount) }

    /// Foge dos pontos: a política de todos nas simulações, e a do nível mais fraco.
    func evasiveCard() -> UInt64 {
        let legal = legal
        if legal & (legal - 1) == 0 { return legal }
        if played == 0 { return leadCard(legal) }
        let suit = Self.suitMask(leadSuit)
        if legal & suit != 0 {
            let under = legal & ((1 << UInt64(top)) - 1)
            let isQueenInTrick = trick & Self.queen != 0
            // A dama vai embora se alguém já jogou carta maior.
            if under & Self.queen != 0 { return Self.queen }
            let trickPoints = points(of: trick)
            if played == 3, trickPoints <= 0, !isQueenInTrick {
                // Último a jogar em vaza limpa: livra-se da mais alta, menos da dama.
                let safe = legal & ~Self.queen
                return Self.highest(safe != 0 ? safe : legal)
            }
            if under != 0 { return Self.highest(under) }
            let over = legal & ~Self.queen
            if over == 0 { return legal }
            return played == 3 ? Self.highest(over) : Self.lowest(over)
        }
        return discard(legal)
    }

    private func leadCard(_ legal: UInt64) -> UInt64 {
        let hand = hands[turn]
        let queenIsOut = (hands[0] | hands[1] | hands[2] | hands[3]) & ~hand & Self.queen != 0
        // Caçar a dama com espadas baixas quando não há risco de levá-la.
        if queenIsOut, hand & Self.highSpades == 0, legal & Self.spades != 0 { return Self.highest(legal & Self.spades) }
        var best = Self.lowest(legal), bestScore = Int.max
        for suit in 0..<4 {
            let cards = legal & Self.suitMask(suit)
            guard cards != 0 else { continue }
            var card = Self.lowest(cards)
            if card == Self.queen { card = Self.lowest(cards & ~card | (cards == card ? card : 0)) }
            // Prefere a carta mais baixa, e naipes curtos no empate.
            var score = card.trailingZeroBitCount % 13 * 4 + cards.nonzeroBitCount
            if card & (Self.queen | Self.highSpades) != 0 { score += 100 }
            if score < bestScore { (best, bestScore) = (card, score) }
        }
        return best
    }

    private func discard(_ legal: UInt64) -> UInt64 {
        if legal & Self.queen != 0 { return Self.queen }
        let hand = hands[turn]
        let queenIsOut = (hands[0] | hands[1] | hands[2] | hands[3]) & ~hand & Self.queen != 0
        if queenIsOut, legal & Self.highSpades != 0 { return Self.highest(legal & Self.highSpades) }
        var best = Self.highest(legal), bestScore = Int.min
        for suit in 0..<4 {
            var cards = legal & Self.suitMask(suit)
            if config.jackOfDiamonds, cards != Self.jack { cards &= ~Self.jack }
            guard cards != 0 else { continue }
            let card = Self.highest(cards)
            let score = card.trailingZeroBitCount % 13 * 4 - cards.nonzeroBitCount + (suit == Suit.hearts.rawValue ? 14 : 0)
            if score > bestScore { (best, bestScore) = (card, score) }
        }
        return best
    }

    /// Quer todas as vazas: para tentar a lua, ou para imaginar quem está tentando.
    func greedyCard() -> UInt64 {
        let legal = legal
        if legal & (legal - 1) == 0 { return legal }
        if played == 0 {
            // A mais alta de todas; no empate, a do naipe mais comprido.
            var best = legal, bestScore = -1
            for suit in 0..<4 {
                let cards = legal & Self.suitMask(suit)
                guard cards != 0 else { continue }
                let card = Self.highest(cards)
                let score = card.trailingZeroBitCount % 13 * 16 + cards.nonzeroBitCount
                if score > bestScore { (best, bestScore) = (card, score) }
            }
            return best
        }
        let suit = Self.suitMask(leadSuit)
        if legal & suit != 0 {
            let over = legal & ~((2 << UInt64(top)) - 1)
            return over == 0 ? Self.lowest(legal) : played == 3 ? Self.lowest(over) : Self.highest(over)
        }
        let harmless = legal & ~(Self.hearts | Self.queen)
        return Self.lowest(harmless != 0 ? harmless : legal)
    }

    /// Joga até o fim. Os lugares em `greedy` (um bit por lugar) querem todas as vazas.
    mutating func playOut(greedy: Int) {
        while !isOver { play(greedy >> turn & 1 == 1 ? greedyCard() : evasiveCard()) }
    }
}
