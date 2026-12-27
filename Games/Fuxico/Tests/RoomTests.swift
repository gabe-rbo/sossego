import SuiteCore
import SuiteTestSupport
import Testing
@testable import FuxicoRules

@Suite struct FuxicoRoomTests {
    @Test(arguments: 0..<9) func everyoneSeesTheSameTable(seed: Int) throws {
        let options = FuxicoRules.Options(players: 2 + seed % 3, goal: 1 + seed / 3 % 2)
        try checkRoom(
            FuxicoRules.self, options: options, seed: UInt64(seed), rotates: true, maxMoves: 1200,
            imagine: { state, _, random in
                var other = state
                other.random = SeededGenerator(seed: random.next())
                return other
            },
            choose: { state, random in random.element(of: moves(state)) },
            inspect: { table, seat, view in
                #expect(view.table.total == table.table.total)
                for other in 0..<options.players {
                    let real = (other + seat.index) % options.players
                    #expect(view.table.score(other) == table.table.score(real))
                    #expect(view.table.floorItems(other) == table.table.floorItems(real))
                }
            })
    }
}
