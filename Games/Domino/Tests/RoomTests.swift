import SuiteCore
import SuiteTestSupport
import Testing
@testable import DominoRules

@Suite struct DominoRoomTests {
    static let tables: [DominoOptions] = DominoOptions.Table.allCases.flatMap { table in
        DominoOptions.Stock.allCases.flatMap { stock in
            DominoOptions.Opener.allCases.map {
                DominoOptions(table: table, scoring: stock == .drawOne ? .ends : .strikes, stock: stock, opener: $0)
            }
        }
    }

    @Test(arguments: tables, 1...4) func nothingHiddenLeavesTheTable(options: DominoOptions, seed: UInt64) throws {
        try checkRoom(
            DominoRules.self, options: options, seed: seed, rotates: true, maxMoves: 300,
            imagine: { state, seat, random in
                guard state.phase == .play else { return state }
                var other = state
                let others = state.hands.indices.filter { $0 != seat.index }
                var pool = random.shuffled(state.stock + others.flatMap { state.hands[$0] })
                for seat in others {
                    other.hands[seat] = Array(pool.suffix(state.hands[seat].count))
                    pool.removeLast(state.hands[seat].count)
                }
                other.stock = pool
                if state.turn != seat.index { other.openingTile = other.hands[state.turn].max() }
                return other
            },
            choose: { state, random in random.element(of: state.legalMoves) },
            inspect: { table, seat, view in
                #expect(view.hands[0] == table.hands[seat.index] && view.scores[0] == table.scores[table.options.team(of: seat.index)])
                #expect(view.result?.team.map { view.scores[$0] } == table.result?.team.map { table.scores[$0] })
                #expect(Set(view.hands.joined()).count == view.hands.joined().count)
                if table.phase == .over { #expect(view.hands == table.hands.rotated(from: seat.index)) }
            })
    }
}
