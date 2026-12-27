import CardCore

/// A conta de uma mão: que tipo ela é, quais cartas pontuam e o que cada coisa soma, na ordem.
///
/// Ordem: o tipo de mão; cada carta que pontua, da esquerda para a direita (os pontos dela, o enfeite e as
/// prendas, nas vagas da esquerda para a direita); as cartas que ficaram na mão; e por fim as prendas que olham a
/// mão inteira, de novo da esquerda para a direita. Por isso um "×" rende mais depois dos "+".
public enum FairScoring {
    // MARK: Que mão é

    static func isFace(_ rank: Rank) -> Bool { rank >= .jack }

    /// Valor de pontos da carta.
    public static func chips(_ rank: Rank) -> Int {
        rank == .ace ? 11 : isFace(rank) ? 10 : rank.rawValue
    }

    /// Ordem no pôquer, com o ás no alto.
    static func height(_ rank: Rank) -> Int { rank == .ace ? 14 : rank.rawValue }

    private static func suits(_ card: FairCard, in state: FairState) -> Set<Suit> {
        if card.enhancement == .rainbow { return Set(Suit.allCases) }
        let suit = card.card.suit!
        guard state.has(.dusk) else { return [suit] }
        return Set(Suit.allCases.filter { $0.isRed == suit.isRed })
    }

    /// As cartas de um naipe só, se houver o bastante.
    private static func flush(_ cards: [FairCard], needing length: Int, in state: FairState) -> [Card]? {
        Suit.allCases
            .map { suit in cards.filter { suits($0, in: state).contains(suit) }.map(\.card) }
            .filter { $0.count >= length }
            .max { $0.count < $1.count }
    }

    /// As cartas da maior sequência, uma por número, se chegar ao tamanho pedido.
    private static func straight(_ cards: [FairCard], needing length: Int, maxStep: Int) -> [Card]? {
        var byHeight: [Int: Card] = [:]
        for card in cards {
            let rank = card.card.rank!
            byHeight[height(rank)] = card.card
            if rank == .ace { byHeight[1] = card.card }
        }
        var best: [Int] = [], run: [Int] = []
        for value in byHeight.keys.sorted() {
            if let last = run.last, value - last > maxStep { run = [] }
            run.append(value)
            if run.count > best.count { best = run }
        }
        guard best.count >= length else { return nil }
        var used: [Card] = []
        for value in best where !used.contains(byHeight[value]!) { used.append(byHeight[value]!) }
        return used.count >= length ? used : nil
    }

    /// O tipo da mão e as cartas que pontuam, na ordem em que foram jogadas.
    public static func classify(_ played: [Card], in state: FairState) -> (kind: HandKind, scoring: [Card], traits: Traits) {
        let cards = played.compactMap(state.card)
        let length = state.has(.shortcut) ? 4 : 5
        var groups: [Int: [Card]] = [:]
        for card in cards {
            let rank = card.card.rank!
            groups[state.has(.kinfolk) && isFace(rank) ? 11 : height(rank), default: []].append(card.card)
        }
        let sized = groups.sorted { ($0.value.count, $0.key) > ($1.value.count, $1.key) }.map(\.value)
        let first = sized.first?.count ?? 0, second = sized.count > 1 ? sized[1].count : 0
        let flushed = flush(cards, needing: length, in: state)
        let run = straight(cards, needing: length, maxStep: state.has(.bonfireJump) ? 2 : 1)
        let traits = Traits(
            hasPair: first >= 2, hasTrips: first >= 3, hasStraight: run != nil, hasFlush: flushed != nil)

        let kind: HandKind
        var scoring: [Card]
        if first >= 5, let flushed {
            (kind, scoring) = (.flushQuints, sized[0] + flushed)
        } else if first >= 3, second >= 2, let flushed {
            (kind, scoring) = (.flushHouse, sized[0] + sized[1] + flushed)
        } else if first >= 5 {
            (kind, scoring) = (.quints, sized[0])
        } else if let flushed, let run {
            (kind, scoring) = (.straightFlush, flushed + run)
        } else if first == 4 {
            (kind, scoring) = (.quads, sized[0])
        } else if first == 3, second >= 2 {
            (kind, scoring) = (.fullHouse, sized[0] + sized[1])
        } else if let flushed {
            (kind, scoring) = (.flush, flushed)
        } else if let run {
            (kind, scoring) = (.straight, run)
        } else if first == 3 {
            (kind, scoring) = (.trips, sized[0])
        } else if first == 2, second == 2 {
            (kind, scoring) = (.twoPair, sized[0] + sized[1])
        } else if first == 2 {
            (kind, scoring) = (.pair, sized[0])
        } else {
            (kind, scoring) = (.highCard, sized.first ?? [])
        }
        if state.has(.cord) { scoring = played }
        return (kind, played.filter(scoring.contains), traits)
    }

    public struct Traits: Equatable, Sendable {
        public var hasPair, hasTrips, hasStraight, hasFlush: Bool
    }

    // MARK: A conta

    /// A carta não conta por causa da regra do leilão.
    public static func isDebuffed(_ card: FairCard, in state: FairState) -> Bool {
        let suit = card.card.suit!, isRainbow = card.enhancement == .rainbow
        return switch state.rule {
        case .drizzle: suit == .diamonds && !isRainbow
        case .dew: suit == .hearts && !isRainbow
        case .dust: suit == .spades && !isRainbow
        case .termites: suit == .clubs && !isRainbow
        case .grumpy: isFace(card.card.rank!)
        default: false
        }
    }

    /// A prenda que vale em cada vaga para a conta, seguindo quem imita quem.
    static func effective(_ trinkets: [OwnedTrinket]) -> [(slot: Int, trinket: OwnedTrinket)] {
        trinkets.indices.compactMap { slot in
            var at = slot
            var seen: Set<Int> = []
            while trinkets.indices.contains(at), seen.insert(at).inserted {
                switch trinkets[at].kind {
                case .parrot: at += 1
                case .mirrorStall: at = 0
                default: return (slot, trinkets[at])
                }
            }
            return nil
        }
    }

    /// Calcula a mão. Não muda nada: o que cresce com a jogada precisa ter crescido antes.
    public static func score(_ played: [Card], in state: FairState) -> Tally {
        let (kind, scoring, traits) = classify(played, in: state)
        let level = state.levels[kind.rawValue]
        var (points, mult) = kind.base(level: level)
        if state.rule == .halfBase { (points, mult) = (points / 2, max(1, mult / 2)) }
        var tally = Tally(
            kind: kind, level: level, played: played, scoring: scoring,
            basePoints: points, baseMult: mult, points: points, mult: Double(mult))

        func add(_ source: ScoreStep.Source, _ effect: ScoreStep.Effect) {
            switch effect {
            case .points(let value): tally.points += value
            case .mult(let value): tally.mult += value
            case .times(let value): tally.mult *= value
            case .money(let value): tally.money += value
            }
            tally.steps.append(ScoreStep(source: source, effect: effect, points: tally.points, mult: tally.mult))
        }

        let trinkets = effective(state.trinkets)
        let counting = scoring.compactMap(state.card).filter { !isDebuffed($0, in: state) }

        for (number, card) in counting.enumerated() {
            let rank = card.card.rank!
            var times = 1 + (card.enhancement == .stamp ? 1 : 0)
            for (_, owned) in trinkets {
                switch owned.kind {
                case .opener where number == 0: times += 2
                case .encore where isFace(rank): times += 1
                case .echo where (2...5).contains(rank.rawValue): times += 1
                default: break
                }
            }
            for _ in 0..<times {
                let source = ScoreStep.Source.card(card.card)
                add(source, .points(chips(rank)))
                switch card.enhancement {
                case .ribbon: add(source, .points(30))
                case .glitter: add(source, .mult(4))
                case .mirror: add(source, .times(1.5))
                default: break
                }
                for (slot, owned) in trinkets {
                    let trinket = ScoreStep.Source.trinket(slot)
                    let suits = suits(card, in: state)
                    switch owned.kind {
                    case .loveNote where suits.contains(.hearts): add(trinket, .mult(3))
                    case .ringToss where suits.contains(.spades): add(trinket, .points(25))
                    case .greasyPole where suits.contains(.clubs):
                        add(trinket, .points(12))
                        add(trinket, .mult(2))
                    case .fishing where suits.contains(.diamonds): add(trinket, .money(1))
                    case .greenCorn where !isFace(rank) && rank.rawValue % 2 == 0: add(trinket, .mult(4))
                    case .hominy where !isFace(rank) && rank.rawValue % 2 == 1: add(trinket, .points(30))
                    case .peanutCandy where (2...5).contains(rank.rawValue):
                        add(trinket, .points(20))
                        add(trinket, .mult(4))
                    case .candyApple where rank == .ace:
                        add(trinket, .points(20))
                        add(trinket, .mult(5))
                    case .cornQueen where rank == .queen: add(trinket, .times(1.5))
                    case .accordionist where isFace(rank): add(trinket, .points(30))
                    case .luckySeven where rank == .seven: add(trinket, .mult(7))
                    case .lastLap where number == counting.count - 1: add(trinket, .times(2))
                    default: break
                    }
                }
            }
        }

        let held = state.hand.filter { !played.contains($0) }.compactMap(state.card)
            .filter { !isDebuffed($0, in: state) }
        for card in held {
            let rank = card.card.rank!
            for _ in 0..<(card.enhancement == .stamp ? 2 : 1) {
                for (slot, owned) in trinkets {
                    let trinket = ScoreStep.Source.trinket(slot)
                    switch owned.kind {
                    case .bestMan where rank == .king: add(trinket, .times(1.5))
                    case .checkedCloth where card.card.suit!.isRed: add(trinket, .points(20))
                    case .bridesmaid where rank == .queen: add(trinket, .mult(6))
                    default: break
                    }
                }
            }
        }

        let scoringSuits = counting.map { Self.suits($0, in: state) }
        let ranks = counting.map { $0.card.rank! }
        for (slot, owned) in trinkets {
            let source = ScoreStep.Source.trinket(slot)
            switch owned.kind {
            case .fourCorners where coversFourSuits(counting, in: state): add(source, .times(3))
            case .bunting where counting.count >= 3
                && (scoringSuits.allSatisfy { $0.contains(.hearts) || $0.contains(.diamonds) }
                    || scoringSuits.allSatisfy { $0.contains(.spades) || $0.contains(.clubs) }):
                add(source, .times(1.5))
            case .wedding where ranks.contains(.king) && ranks.contains(.queen): add(source, .times(3))
            case .savedPlate:
                if let low = held.map({ height($0.card.rank!) }).min() { add(source, .mult(Double(2 * low))) }
            case .cottonCandy: add(source, .points(60))
            case .pastryStall: add(source, .mult(8))
            case .hotAirBalloon where played.count <= 3: add(source, .mult(18))
            case .countryDuo where traits.hasPair: add(source, .mult(8))
            case .forroTrio where traits.hasTrips: add(source, .points(100))
            case .squareDance where traits.hasStraight: add(source, .times(3))
            case .barnRaising where traits.hasFlush:
                add(source, .points(60))
                add(source, .mult(10))
            case .fullHouseParty where played.count == 5:
                add(source, .points(40))
                add(source, .mult(6))
            case .loneCard where played.count == 1: add(source, .times(4))
            case .lastCall where state.handsLeft == 1: add(source, .times(3))
            case .earlyBird where state.kindsThisRound.isEmpty: add(source, .mult(20))
            case .highStakes where state.discardsLeft == 0: add(source, .mult(15))
            case .debut where !state.kindsThisRound.contains(kind): add(source, .mult(10))
            case .longShot where kind == .highCard: add(source, .times(3))
            case .piggyBank where state.money >= 3: add(source, .mult(Double(state.money / 3)))
            case .coinPurse where state.money > 0: add(source, .points(4 * state.money))
            case .strongbox where state.money >= 20: add(source, .times(2))
            case .emptyStall where state.trinkets.count < FairState.trinketSlots:
                add(source, .times(1 + 0.5 * Double(FairState.trinketSlots - state.trinkets.count)))
            case .stickerAlbum: add(source, .mult(Double(4 * state.trinkets.count)))
            case .potatoSack where !state.pile.isEmpty: add(source, .points(2 * state.pile.count))
            case .broom where state.deck.count < 52: add(source, .times(1 + 0.25 * Double(52 - state.deck.count)))
            case .seamstress:
                let count = state.deck.count { $0.enhancement != nil }
                if count > 0 { add(source, .mult(Double(5 * count))) }
            case .bonfire where owned.counter > 0: add(source, .mult(Double(2 * owned.counter)))
            case .bingo where owned.counter > 0: add(source, .points(20 * owned.counter))
            case .yeast where owned.counter > 0: add(source, .mult(Double(3 * owned.counter)))
            case .raffle where owned.counter > 0: add(source, .points(4 * owned.counter))
            case .fireworks where owned.counter > 0: add(source, .times(1 + 0.5 * Double(owned.counter)))
            case .stubborn where state.streak > 1: add(source, .mult(Double(4 * (state.streak - 1))))
            default: break
            }
        }
        return tally
    }

    /// Uma carta para cada naipe; a furta-cor serve ao que faltar.
    private static func coversFourSuits(_ cards: [FairCard], in state: FairState) -> Bool {
        func assign(_ missing: [Suit], _ available: [Set<Suit>]) -> Bool {
            guard let suit = missing.first else { return true }
            return available.indices.contains { number in
                guard available[number].contains(suit) else { return false }
                var rest = available
                rest.remove(at: number)
                return assign(Array(missing.dropFirst()), rest)
            }
        }
        return cards.count >= 4 && assign(Suit.allCases, cards.map { suits($0, in: state) })
    }
}
