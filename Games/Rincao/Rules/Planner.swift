import SuiteCore

/// Escolhe jogadas comparando a chance de vencer depois de cada uma. É rápido o bastante para jogar por todos nas
/// partidas imaginadas.
@_spi(Tuning) public struct Planner {
    var weights: RincaoWeights
    /// Ganho mínimo, em chance de vencer, para propor ou aceitar uma troca.
    var tradeMargin: Float = 0.002
    /// Propostas que faz por vez.
    var offers = 2
    /// Propõe outros termos quando recusa.
    var counters = true

    struct Option {
        var move: RincaoMove
        var chance: Float
    }

    // MARK: Decisões

    /// As jogadas que valem a pena comparar, com a chance de vencer depois de cada uma.
    func options(_ view: Outlook, fresh: Cards = Cards()) -> [Option] {
        switch view.table.phase {
        case .over: return []
        case .foundRanch:
            return view.table.buildings.indices.filter(view.table.isOpen).map { corner in
                Option(move: .found(corner), chance: after(view) { $0.table.putRanch($0.me, corner) })
            }
        case .foundRoad(let corner):
            return RincaoRules.foundingRoads(view.table, from: corner).map { edge in
                Option(move: .pave(edge), chance: after(view) { $0.table.putRoad($0.me, edge) })
            }
        case .roll:
            // Antes dos dados só importa jogar ou não uma carta.
            return [Option(move: .roll, chance: view.chance(weights) + 0.002)] + cardOptions(view, fresh)
        case .discard(let owed): return [Option(move: .discard(discard(view, owed[view.me])), chance: 0)]
        case .haunt: return haunts(view)
        case .freeRoads:
            return [Option(move: .withdraw, chance: view.chance(weights))] + view.table.roadSpots(view.me).map { edge in
                Option(move: .pave(edge), chance: after(view) { $0.table.putRoad($0.me, edge) })
            }
        case .main: return [Option(move: .endTurn, chance: view.chance(weights))] + builds(view) + cardOptions(view, fresh)
        case .answer(let offer, _): return answers(view, offer)
        case .choose(let offer, let replies): return partners(view, offer, replies)
        }
    }

    /// Se o melhor a fazer já está pago: aí as trocas esperam, para não gastar o que a construção pede.
    func isReadyToBuild(_ options: [Option]) -> Bool {
        switch best(options).move {
        case .found, .upgrade, .pave, .buyCard: true
        default: false
        }
    }

    func best(_ options: [Option]) -> Option { options.max { $0.chance < $1.chance }! }

    func after(_ view: Outlook, _ change: (inout Outlook) -> Void) -> Float {
        var next = view
        change(&next)
        return next.chance(weights)
    }

    // MARK: Construir

    /// As trocas com o armazém que faltam para pagar `price`, ou `nil` se nem assim dá.
    static func exchanges(_ hand: Goods, for price: Goods, _ table: RincaoTable, _ seat: Int) -> [(give: Good, take: Good)]? {
        var spare = hand - price
        var needs: [Good] = []
        for good in Good.allCases where spare[good] < 0 {
            guard table.bank[good] >= -spare[good] else { return nil }
            needs += Array(repeating: good, count: -spare[good])
            spare[good] = 0
        }
        var swaps: [(Good, Good)] = []
        for need in needs {
            // Entrega do que mais sobra depois de pagar.
            var pick: Good?, most = -1
            for good in Good.allCases {
                let rest = spare[good] - table.rate(seat, good)
                if rest > most { (pick, most) = (good, rest) }
            }
            guard let pick else { return nil }
            spare[pick] -= table.rate(seat, pick)
            swaps.append((pick, need))
        }
        return swaps
    }

    private func builds(_ view: Outlook) -> [Option] {
        let table = view.table, me = view.me, hand = view.hand
        var options: [Option] = []
        func consider(_ price: Goods, _ moves: [RincaoMove], _ build: (inout Outlook, RincaoMove) -> Void) {
            guard !moves.isEmpty, let swaps = Self.exchanges(hand, for: price, table, me) else { return }
            var paid = view
            var left = hand - price
            for swap in swaps {
                left[swap.give] -= table.rate(me, swap.give)
                left[swap.take] += 1
            }
            paid.hands[me] = left.floats
            paid.table.handSizes[me] = left.total
            for move in moves {
                let chance = after(paid) { build(&$0, move) }
                options.append(Option(move: swaps.first.map { .exchange(give: $0.give, take: $0.take) } ?? move, chance: chance))
            }
        }
        consider(Price.town, table.townSpots(me).map { .upgrade($0) }) { view, move in
            if case .upgrade(let corner) = move { view.table.putTown(me, corner) }
        }
        consider(Price.ranch, table.ranchSpots(me).map { .found($0) }) { view, move in
            if case .found(let corner) = move { view.table.putRanch(me, corner) }
        }
        consider(Price.road, table.roadSpots(me).map { .pave($0) }) { view, move in
            if case .pave(let edge) = move { view.table.putRoad(me, edge) }
        }
        if table.deckCount > 0 {
            // A carta que vem é uma média das que faltam sair.
            var mix = SIMD8<Float>.zero
            for card in Card.allCases { mix[card.rawValue] = Float(card.copies) }
            mix -= view.cards[me]
            mix[Card.sieve.rawValue] -= Float(table.sieves.reduce(0, +))
            mix = pointwiseMax(mix, .zero)
            mix /= max(1, mix.sum())
            consider(Price.card, [.buyCard]) { view, _ in
                view.cards[me] += mix
                view.table.cardCounts[me] += 1
                view.table.deckCount -= 1
            }
        }
        return options
    }

    // MARK: Cartas e Saci

    private func cardOptions(_ view: Outlook, _ fresh: Cards) -> [Option] {
        let table = view.table, me = view.me
        guard !table.hasPlayedCard else { return [] }
        let ready = Cards(values: SIMD8<Int8>(view.cards[me].rounded(.toNearestOrEven))) - fresh
        guard ready.total > 0 else { return [] }
        func spend(_ card: Card) -> Outlook {
            var next = view
            next.cards[me][card.rawValue] -= 1
            next.table.cardCounts[me] -= 1
            next.table.hasPlayedCard = true
            return next
        }
        var options: [Option] = []
        if ready[.sieve] > 0 {
            var next = spend(.sieve)
            next.table.addSieve(me)
            options.append(Option(move: .playSieve, chance: best(haunts(next)).chance))
        }
        if ready[.roadwork] > 0 {
            var next = spend(.roadwork)
            var built = 0
            for _ in 0..<2 {
                let roads = next.table.roadSpots(me).map { edge in (edge, after(next) { $0.table.putRoad(me, edge) }) }
                guard let best = roads.max(by: { $0.1 < $1.1 }) else { break }
                next.table.putRoad(me, best.0)
                built += 1
            }
            if built > 0 { options.append(Option(move: .playRoadwork, chance: next.chance(weights))) }
        }
        if ready[.plenty] > 0 {
            let next = spend(.plenty)
            for a in Good.allCases {
                for b in Good.allCases where b.rawValue >= a.rawValue {
                    let goods = Goods([a: 1]) + Goods([b: 1])
                    guard table.bank.contains(goods) else { continue }
                    options.append(Option(move: .playPlenty(a, b), chance: after(next) {
                        $0.hands[me] += goods.floats
                        $0.table.handSizes[me] += 2
                    }))
                }
            }
        }
        if ready[.broker] > 0 {
            let next = spend(.broker)
            for good in Good.allCases {
                options.append(Option(move: .playBroker(good), chance: after(next) { view in
                    for other in table.seats where other != me {
                        view.hands[me][good.rawValue] += view.hands[other][good.rawValue]
                        view.hands[other][good.rawValue] = 0
                    }
                }))
            }
        }
        return options
    }

    private func haunts(_ view: Outlook) -> [Option] {
        let table = view.table, me = view.me
        return table.hauntable.flatMap { tile -> [Option] in
            let victims = table.victims(at: tile)
            guard !victims.isEmpty else {
                return [Option(move: .haunt(tile: tile, victim: nil), chance: after(view) { $0.table.saci = tile })]
            }
            return victims.map { victim in
                Option(move: .haunt(tile: tile, victim: victim), chance: after(view) {
                    $0.table.saci = tile
                    let part = $0.hands[victim] / max(1, $0.hands[victim].sum())
                    $0.hands[victim] -= part
                    $0.hands[me] += part
                })
            }
        }
    }

    /// Entrega um bem por vez, sempre o que menos faz falta.
    private func discard(_ view: Outlook, _ count: Int) -> Goods {
        var view = view, given = Goods()
        for _ in 0..<count {
            let scorer = HandScorer(view, weights)
            var pick = Good.wood, best = -Float.infinity
            for good in Good.allCases where view.hands[view.me][good.rawValue] > 0.5 {
                var hand = view.hands[view.me]
                hand[good.rawValue] -= 1
                let chance = scorer.chances([(view.me, hand)])[view.me]
                if chance > best { (pick, best) = (good, chance) }
            }
            view.hands[view.me][pick.rawValue] -= 1
            given[pick] += 1
        }
        return given
    }

    // MARK: Trocas entre pessoas

    /// Como ficam as chances de quem está em `view` e do outro se a troca acontecer.
    private func trade(_ scorer: HandScorer, _ offer: Offer, from proposer: Int, with other: Int) -> [Float] {
        let change = offer.take.floats - offer.give.floats, hands = scorer.view.hands
        return scorer.chances([(proposer, hands[proposer] + change), (other, hands[other] - change)])
    }

    /// Se quem recebe pode fechar a partida nesta vez com o que ganhar.
    private func givesTheGame(_ view: Outlook, _ offer: Offer, to seat: Int) -> Bool {
        let table = view.table
        let points = Float(table.points(seat)) + view.cards[seat][Card.feast.rawValue]
        guard points + 1 >= Float(table.options.target) else { return false }
        let hand = view.hands[seat] + offer.take.floats - offer.give.floats
        func pays(_ price: Goods) -> Bool { all(hand .>= price.floats - 0.5) }
        return pays(Price.town) || pays(Price.ranch) || (pays(Price.road) && table.roadLengths[seat] >= 4)
    }

    private static let swaps: [Offer] = Good.allCases.flatMap { give in
        Good.allCases.filter { $0 != give }.flatMap { take in
            [(1, 1), (2, 1), (1, 2)].map { Offer(give: Goods([give: $0]), take: Goods([take: $1])) }
        }
    }

    /// A proposta que mais ajuda e que alguém deve topar, ou `nil`.
    func proposal(_ view: Outlook) -> Offer? {
        let table = view.table, me = view.me, hand = view.hand
        guard table.options.tradesWithPeople, table.offers.count < offers else { return nil }
        let scorer = HandScorer(view, weights), now = scorer.now
        var pick: Offer?, best = tradeMargin
        for offer in Self.swaps where hand.contains(offer.give) && !table.offers.contains(offer) {
            // Pedir mais pelo mesmo depois de uma recusa só irrita.
            if table.offers.contains(where: { $0.give == offer.give && offer.take.contains($0.take) }) { continue }
            for other in table.seats where other != me {
                let has = odds(view.hands[other], offer.take)
                guard has > 0.35 else { continue }
                let then = trade(scorer, offer, from: me, with: other)
                guard then[other] > now[other] + tradeMargin / 2 else { continue }
                let worth = (then[me] - now[me]) * has
                if worth > best { (pick, best) = (offer, worth) }
            }
        }
        return pick
    }

    /// Chance de uma mão esperada ter mesmo aqueles bens.
    private func odds(_ hand: SIMD8<Float>, _ goods: Goods) -> Float {
        var odds: Float = 1
        for good in Good.allCases where goods[good] > 0 { odds *= min(1, hand[good.rawValue] / Float(goods[good])) }
        return odds
    }

    private func answers(_ view: Outlook, _ offer: Offer) -> [Option] {
        let me = view.me, proposer = view.table.turn, hand = view.hand
        let scorer = HandScorer(view, weights), now = scorer.now
        var options = [Option(move: .reply(.no), chance: now[me] + tradeMargin)]
        if hand.contains(offer.take), !givesTheGame(view, offer, to: proposer) {
            options.append(Option(move: .reply(.yes), chance: trade(scorer, offer, from: proposer, with: me)[me]))
        }
        guard counters, options.count == 1 || options[1].chance < options[0].chance else { return options }
        for terms in Self.swaps where hand.contains(terms.take) && terms != offer {
            // Só outros termos sobre o que já está em jogo: o que ele quer ou o que ele oferece.
            guard sharesAGood(terms.take, offer.take), odds(view.hands[proposer], terms.give) > 0.5,
                  !givesTheGame(view, terms, to: proposer) else { continue }
            let then = trade(scorer, terms, from: proposer, with: me)
            guard then[proposer] > now[proposer] + tradeMargin / 2 else { continue }
            options.append(Option(move: .reply(.counter(terms)), chance: then[me] - tradeMargin))
        }
        return options
    }

    private func sharesAGood(_ a: Goods, _ b: Goods) -> Bool { Good.allCases.contains { a[$0] > 0 && b[$0] > 0 } }

    private func partners(_ view: Outlook, _ offer: Offer, _ replies: [Reply?]) -> [Option] {
        let scorer = HandScorer(view, weights), me = view.me
        return [Option(move: .withdraw, chance: scorer.now[me])] + view.table.seats.compactMap { other in
            let terms: Offer
            switch replies[other] {
            case .yes: terms = offer
            case .counter(let better): terms = better
            case .no, nil: return nil
            }
            guard view.hand.contains(terms.give) else { return nil }
            return Option(move: .settle(with: other), chance: trade(scorer, terms, from: me, with: other)[me])
        }
    }
}
