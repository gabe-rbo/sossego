import CardCore
import SuiteCore
import SuiteTestSupport
import Testing
@testable import BlackjackRules

@Suite struct RoomTests {
    @Test(arguments: everyVariant.filter { $0.players > 1 }) func nothingHiddenLeavesTheTable(options: Options) throws {
        for seed in 0..<6 as Range<UInt64> {
            try checkRoom(
                BlackjackRules.self, options: options, seed: seed, rotates: true, maxMoves: 200,
                imagine: { state, _, random in state.reimagined(&random) },
                choose: { state, random in random.element(of: BlackjackRules.legalMoves(in: state)) },
                inspect: { table, seat, view in
                    #expect(view.players[0] == table.players[seat.index] && view.shownDealer == table.shownDealer)
                    #expect(view.allCards.count == table.allCards.count && Set(view.allCards) == Set(table.allCards))
                    #expect(view.isHoleHidden || view.dealer == table.dealer)
                })
        }
    }
}
