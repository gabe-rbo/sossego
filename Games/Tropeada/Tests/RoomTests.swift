import SuiteCore
import SuiteTestSupport
import Testing
@testable import TropeadaRules

@Suite struct TropeadaRoomTests {
    @Test(arguments: 0..<9) func handsAndOrdersStayOnTheTable(seed: Int) throws {
        let options = TropeadaRules.Options(
            players: 2 + seed % 3, mules: TropeadaRules.muleCounts[seed / 3], hasTrailBonus: seed % 2 == 0)
        try checkRoom(
            TropeadaRules.self, options: options, seed: UInt64(seed), rotates: true, maxMoves: 900,
            imagine: { state, seat, random in
                guard !state.isOver else { return state }
                var other = state
                other.random = SeededGenerator(seed: random.next())
                let others = state.table.players.indices.filter { $0 != seat.index }
                // Das mãos dos outros só se conhece o que pegaram aberto.
                var pool = state.deck
                for index in others {
                    let hidden = state.table.players[index].hand! - state.table.players[index].shown
                    pool += (0...Load.lead).flatMap { Array(repeating: $0, count: hidden[$0]) }
                }
                pool = random.shuffled(pool)
                for index in others {
                    var hand = state.table.players[index].shown
                    while hand.total < state.table.players[index].handCount { hand[pool.removeLast()] += 1 }
                    other.table.players[index].hand = hand
                }
                other.deck = pool
                // As encomendas curtas trocam de dono e de monte, e as longas entre si.
                var orders = random.shuffled(state.orderDeck + others.flatMap { state.table.players[$0].orders! })
                for index in others {
                    other.table.players[index].orders = (0..<state.table.players[index].orderCount).map { _ in orders.removeLast() }
                }
                other.orderDeck = orders
                other.firstOffers = state.firstOffers.map { _ in Array(random.shuffled(Array(TropeadaMap.orders.indices)).prefix(4)) }
                if state.table.turn != seat.index, case let .choosing(_, count, keep) = state.table.phase {
                    let offer = Array(random.shuffled(Array(TropeadaMap.orders.indices)).prefix(count)).sorted()
                    other.table.phase = .choosing(offer: offer, count: count, keep: keep)
                }
                return other
            },
            choose: { state, random in
                let all = moves(state), opens = all.filter { if case .open = $0 { true } else { false } }
                return random.element(of: !opens.isEmpty && random.chance(1, in: 2) ? opens : all)
            },
            inspect: { table, seat, view in
                #expect(view.table.players[0] == table.table.players[seat.index])
                #expect(view.deck.count == view.table.deckCount)
                #expect(view.orderDeck.count == view.table.orderDeckCount)
                guard !table.isOver else { return }
                #expect(view.table.players.dropFirst().allSatisfy { $0.hand == nil && $0.orders == nil })
            })
    }

    @Test func chosenOrdersAreSecret() throws {
        let state = try TropeadaRules.newGame(options: .init(), seed: 1)
        #expect(TropeadaRules.shownMove(.keep([1, 2]), by: Seat(0), to: Seat(1), in: state) == .keep([]))
        #expect(TropeadaRules.shownMove(.keep([1, 2]), by: Seat(0), to: Seat(0), in: state) == .keep([1, 2]))
    }
}
