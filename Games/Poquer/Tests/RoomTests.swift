import CardCore
import SuiteCore
import SuiteTestSupport
import Testing
@testable import PoquerRules

@Suite struct RoomTests {
    @Test(arguments: everyVariant) func nothingHiddenLeavesTheTable(options: Options) throws {
        for seed in 0..<4 as Range<UInt64> {
            try checkRoom(
                PoquerRules.self, options: options, seed: seed, rotates: true, maxMoves: 150,
                imagine: { state, seat, random in state.reimagined(for: seat.index, &random) },
                choose: { state, random in someMove(state, &random) },
                inspect: { table, seat, view in
                    #expect(view.isWhole && view.board == table.board && view.players[0] == table.players[seat.index])
                    for other in 0..<table.seatCount where table.players[other].isShown {
                        #expect(view.players[(other - seat.index + table.seatCount) % table.seatCount].cards == table.players[other].cards)
                    }
                })
        }
    }
}
