import CardCore
import SuiteCore
import SuiteTestSupport
import Testing
@testable import CopasRules

@Suite struct CopasRoomTests {
    @Test(arguments: 0..<everyVariant.count) func nothingHiddenLeavesTheTable(variant: Int) throws {
        try checkRoom(
            CopasRules.self, options: everyVariant[variant], seed: UInt64(variant), rotates: true, maxMoves: 260,
            imagine: { state, seat, random in
                var other = state.disguised(for: seat.index, random: &random)
                // As cartas recebidas são conhecidas; as outras passadas, não.
                let giver = (seat.index + 4 - state.passOffset) % 4
                if state.phase != .pass, state.passOffset != 0 { other.passed[giver] = state.passed[giver] }
                return other
            },
            choose: { state, random in legalMoves(state, &random) },
            inspect: { table, seat, view in
                #expect(view.hands[0] == table.hands[seat.index] && view.scores[0] == table.scores[seat.index])
                #expect(Set(view.allCards) == Set(table.allCards) && view.allCards.count == table.allCards.count)
                #expect(view.handPoints[0] == table.handPoints[seat.index])
            })
    }

    @Test func passedCardsAreMasked() throws {
        let state = try CopasRules.newGame(options: CopasOptions(), seed: 1)
        let move = Move.pass(Array(state.hands[0].prefix(3)))
        #expect(CopasRules.shownMove(move, by: Seat(0), to: Seat(1), in: state) == .pass([]))
        #expect(CopasRules.shownMove(move, by: Seat(0), to: Seat(0), in: state) == move)
    }
}
