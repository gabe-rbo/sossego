import SuiteCore

/// Compara jogadas imaginando o que vem depois: sorteia o que não se vê, joga algumas vezes por todos e avalia.
struct Dream {
    let view: RincaoRules.Observation
    let planner: Planner
    /// Mundos sorteados por decisão.
    let worlds: Int
    /// Quantas vezes seguidas se imagina.
    let turns: Int
    /// Quantas jogadas candidatas são comparadas.
    let width: Int

    /// Uma partida inteira possível, sorteada só com o que este lugar sabe.
    static func imagine(_ view: RincaoRules.Observation, _ random: inout SeededGenerator) -> RincaoState {
        var table = view.table
        table.keepsNews = false
        table.news = []
        let me = view.seat, seats = table.seats
        // O que falta no armazém e não está na própria mão está com os outros.
        var pool = Goods.each(Supply.bank) - table.bank - view.hand
        var hands = Array(repeating: Goods(), count: seats.count)
        hands[me] = view.hand
        var others = seats.filter { $0 != me }
        random.shuffle(&others)
        for other in others {
            for _ in 0..<table.handSizes[other] {
                let weights = pointwiseMax(view.estimates[other] - hands[other].floats, SIMD8(repeating: 0.02)) * pool.floats
                var pick = Float(random.int(below: 1 << 20)) / Float(1 << 20) * weights.sum()
                let good = Good.allCases.first { good in
                    guard pool[good] > 0 else { return false }
                    pick -= weights[good.rawValue]
                    return pick < 0
                } ?? Good.allCases.last { pool[$0] > 0 }!
                pool[good] -= 1
                hands[other][good] += 1
            }
        }
        var deck: [Card] = []
        for card in Card.allCases {
            let seen = view.cards[card] + (card == .sieve ? table.sieves.reduce(0, +) : 0)
            deck += Array(repeating: card, count: max(0, card.copies - seen))
        }
        random.shuffle(&deck)
        var cards = Array(repeating: Cards(), count: seats.count)
        cards[me] = view.cards
        for other in others {
            for _ in 0..<table.cardCounts[other] {
                if let card = deck.popLast() { cards[other][card] += 1 }
            }
        }
        // Mutirões, farturas e atravessadores já jogados deixam cartas a mais.
        deck.removeLast(max(0, deck.count - table.deckCount))
        return RincaoState(
            table: table, hands: hands, cards: cards, fresh: view.fresh, deck: deck,
            dice: SeededGenerator(seed: random.next()), theft: SeededGenerator(seed: random.next()), estimates: [])
    }

    /// Joga por todos até passarem `turns` vezes e diz a chance de `me`.
    private func follow(_ state: inout RincaoState, _ me: Int) -> Float {
        let end = state.table.turns + turns
        var steps = 0
        while let seat = state.table.decider, state.table.isFounding || state.table.turns < end, steps < 400 {
            let move = planner.best(planner.options(Outlook(state, me: seat), fresh: state.fresh)).move
            guard state.play(move) else { break }
            steps += 1
        }
        return Outlook(state, me: me).chance(planner.weights)
    }

    func rank(_ options: [Planner.Option], _ random: inout SeededGenerator) throws -> [Planner.Option] {
        // Jogadas iguais aparecem quando duas construções pedem a mesma troca antes.
        var seen: Set<RincaoMove> = []
        var best = options.sorted { $0.chance > $1.chance }.filter { seen.insert($0.move).inserted }
        best = Array(best.prefix(width))
        guard best.count > 1 else { return best }
        var totals = [Float](repeating: 0, count: best.count)
        for _ in 0..<worlds {
            try Task.checkCancellation()
            let world = Self.imagine(view, &random)
            for index in best.indices {
                var state = world
                guard state.play(best[index].move) else { continue }
                totals[index] += follow(&state, view.seat)
            }
        }
        for index in best.indices { best[index].chance = totals[index] / Float(worlds) }
        return best
    }
}
