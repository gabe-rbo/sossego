import SuiteCore
import SuiteTestSupport
import Testing
@testable import QuatroEmLinhaRules

@Suite struct QuatroEmLinhaRoomTests {
    @Test(arguments: 1...6) func eachPersonSeesTheirOwnSide(seed: UInt64) throws {
        try checkRoom(QuatroEmLinhaRules.self, options: .init(opponent: .person, humanColor: .random), seed: seed, rotates: false, maxMoves: 60,
                      choose: { state, random in random.element(of: state.position.legalMoves) },
                      inspect: { _, seat, view in
                          #expect(view.humanColor.seat == seat && view.computerSeat == Seat(1 - seat.index))
                      })
    }
}
