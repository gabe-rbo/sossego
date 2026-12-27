import SuiteCore
import SuiteTestSupport
import Testing
@testable import RincaoRules

@Suite struct RincaoRoomTests {
    @Test(arguments: everyVariant) func handsStayOnTheTable(options: Options) throws {
        try checkRoom(
            RincaoRules.self, options: options, seed: 3, rotates: true, maxMoves: 400,
            imagine: { state, seat, random in
                guard !RincaoRules.status(of: state).isFinished else { return state }
                var other = state
                let me = seat.index, others = state.table.seats.filter { $0 != me }
                other.dice = SeededGenerator(seed: random.next())
                other.theft = SeededGenerator(seed: random.next())
                other.bag = random.shuffled(state.bag)
                // Dois outros trocam um bem escondido por outro.
                if others.count > 1 {
                    let a = others[0], b = others[1]
                    if let give = random.element(of: Good.allCases.filter({ state.hands[a][$0] > 0 })),
                       let take = random.element(of: Good.allCases.filter({ state.hands[b][$0] > 0 })) {
                        other.hands[a] += Goods([take: 1]) - Goods([give: 1])
                        other.hands[b] += Goods([give: 1]) - Goods([take: 1])
                    }
                }
                // As cartas compradas pelos outros e o baú.
                var pool = state.deck
                for owner in others { for card in Card.allCases { pool += Array(repeating: card, count: state.cards[owner][card]) } }
                pool = random.shuffled(pool)
                for owner in others {
                    other.cards[owner] = Cards()
                    for _ in 0..<state.cards[owner].total { other.cards[owner][pool.removeLast()] += 1 }
                }
                other.deck = pool
                if state.turn != me { other.fresh = Cards([.feast: 1]) }
                if let theft = state.lastTheft, theft.by != me, theft.from != me {
                    other.lastTheft?.good = random.element(of: Good.allCases)!
                }
                for watcher in others { other.estimates[watcher] = other.estimates[watcher].map { $0 + 1 } }
                return other
            },
            choose: { state, random in
                let moves = RincaoRules.legalMoves(in: state)
                let builds = moves.filter { if case .found = $0 { true } else if case .upgrade = $0 { true } else if case .pave = $0 { true } else { $0 == .buyCard } }
                return random.element(of: builds.isEmpty || random.chance(1, in: 4) ? moves : builds)
            },
            inspect: { table, seat, view in
                let me = seat.index
                #expect(view.hands[0] == table.hands[me] && view.cards[0] == table.cards[me])
                #expect(view.hands.map { $0.total } == view.table.handSizes && view.table.points(0) == table.table.points(me))
                #expect(view.estimates.dropFirst().allSatisfy { $0.isEmpty })
                // O que a vista deixa fazer é o que a mesa aceita.
                if table.table.decider == me {
                    #expect(RincaoRules.legalMoves(in: view).count == RincaoRules.legalMoves(in: table).count)
                }
            })
    }
}
