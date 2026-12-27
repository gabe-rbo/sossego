import SuiteCore
import SuiteTestSupport
import Testing
@testable import DamasRules

@Suite struct DamasRoomTests {
    @Test(arguments: 1...6) func eachPersonSeesTheirOwnSide(seed: UInt64) throws {
        try checkRoom(DamasRules.self, options: .init(opponent: .person, humanColor: .random), seed: seed, rotates: false, maxMoves: 120,
                      choose: { state, random in random.element(of: state.legalMoves) },
                      inspect: { _, seat, view in
                          #expect(view.humanColor.seat == seat && view.computerSeat == Seat(1 - seat.index))
                      })
    }
}
