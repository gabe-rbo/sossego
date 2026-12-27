import SuiteCore
import SuiteTestSupport
import Testing
@testable import MutiraoRules

@Suite struct MutiraoRoomTests {
    /// Outro Mac recebe a mesma mesa, mas nada da ordem dos montes.
    @Test(arguments: 0..<30) func decksStayHidden(seed: Int) throws {
        try checkRoom(
            MutiraoRules.self, options: everyVariant[seed % everyVariant.count], seed: UInt64(seed), rotates: true, maxMoves: 250,
            imagine: { state, _, random in state.imagined(&random) }, choose: anyMove,
            inspect: { table, seat, view in
                #expect(view.hands[0] == table.hands[seat.index] && view.roles[0] == table.roles[seat.index])
                #expect(view.threatLayers == table.threatLayers && view.cardsLeft == table.cardsLeft)
                #expect(view.people.contains(0) == table.people.contains(seat.index))
            })
    }

    /// O que o computador recebe não muda quando a ordem dos montes muda.
    @Test(arguments: 0..<12) func partnersDoNotPeek(seed: UInt64) throws {
        var state = try MutiraoRules.newGame(options: everyVariant[Int(seed)], seed: seed), random = SeededGenerator(seed: seed)
        for _ in 0..<60 where state.phase != .over {
            let other = state.imagined(&random)
            #expect(other.redacted() == state.redacted())
            state = state.after(anyMove(state, &random)!)
        }
    }
}
