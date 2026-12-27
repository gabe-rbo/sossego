import SuiteCore
import SuiteTestSupport
import Testing
@testable import HexRules

@Suite struct HexRoomTests {
    @Test(arguments: 1...6) func eachPersonSeesTheirOwnSide(seed: UInt64) throws {
        try checkRoom(HexRules.self, options: .init(opponent: .person, starter: .random), seed: seed, rotates: false, maxMoves: 200,
                      choose: { state, random in random.element(of: state.legalMoves) },
                      inspect: { _, seat, view in
                          #expect(view.humanColor.seat == seat && view.computerSeat == Seat(1 - seat.index))
                      })
    }
}
