import ChessRules
import SuiteCore
import SuiteTestSupport
import Testing

@Suite struct ChessRoomTests {
    @Test(arguments: 1...6) func eachPersonSeesTheirOwnColor(seed: UInt64) throws {
        try checkRoom(ChessRules.self, options: .init(opponent: .person, humanColor: .random), seed: seed, rotates: false,
                      choose: { state, random in random.element(of: state.legalMoves) },
                      inspect: { table, seat, view in
                          #expect(view.humanColor.seat == seat && view.position == table.position)
                          #expect(view.computerSeat == Seat(1 - seat.index))
                      })
    }
}
