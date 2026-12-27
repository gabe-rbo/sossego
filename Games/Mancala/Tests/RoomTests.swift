import SuiteCore
import SuiteTestSupport
import Testing
@testable import MancalaRules

@Suite struct MancalaRoomTests {
    @Test(arguments: 1...6) func eachPersonSeesTheirOwnSide(seed: UInt64) throws {
        try checkRoom(MancalaRules.self, options: .init(opponent: .person, starter: .random), seed: seed, rotates: false, maxMoves: 150,
                      choose: { state, random in random.element(of: (0..<14).filter { MancalaRules.applying($0, to: state) != nil }) },
                      inspect: { _, seat, view in
                          #expect(view.humanSide.seat == seat && view.computerSeat == Seat(1 - seat.index))
                      })
    }
}
