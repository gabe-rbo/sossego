import SuiteCore
import SuiteTestSupport
import Testing
@testable import EmporioRules

@Suite struct EmporioRoomTests {
    @Test(arguments: 0..<9) func secretOrdersStayOnTheTable(seed: Int) throws {
        let options = EmporioRules.Options(players: 2 + seed % 3, goal: EmporioRules.goals[seed / 3])
        try checkRoom(
            EmporioRules.self, options: options, seed: UInt64(seed), rotates: true, maxMoves: 500,
            imagine: { state, seat, random in
                guard !state.isOver else { return state }
                var table = state.table, decks = state.decks
                for tier in 0..<3 {
                    let places = table.shops.indices.filter { $0 != seat.index }.flatMap { shop in
                        table.shops[shop].orders.indices.filter {
                            table.shops[shop].orders[$0].isSecret && table.shops[shop].orders[$0].tier == tier
                        }.map { (shop, $0) }
                    }
                    var pool = random.shuffled(decks[tier] + places.map { table.shops[$0].orders[$1].card! })
                    for (shop, index) in places { table.shops[shop].orders[index].card = pool.removeLast() }
                    decks[tier] = pool
                }
                return EmporioState(options: state.options, table: table, decks: decks, lastPlayed: state.lastPlayed)
            },
            choose: { state, random in random.element(of: moves(state)) },
            inspect: { table, seat, view in
                #expect(view.table.shops[0] == table.table.shops[seat.index])
                #expect(view.deckSizes == table.deckSizes)
                guard !table.isOver else { return }
                #expect(view.table.shops.dropFirst().allSatisfy { $0.orders.allSatisfy { ($0.card == nil) == $0.isSecret } })
            })
    }
}
