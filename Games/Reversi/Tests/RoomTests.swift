import SuiteCore
import SuiteTestSupport
import Testing
@testable import ReversiRules

@Suite struct ReversiRoomTests {
    @Test(arguments: 1...6) func eachPersonSeesTheirOwnSide(seed: UInt64) throws {
        try checkRoom(ReversiRules.self, options: .init(opponent: .person, humanColor: .random), seed: seed, rotates: false, maxMoves: 80,
                      choose: { state, random in random.element(of: state.position.size.points.filter { ReversiRules.applying($0, to: state) != nil }) },
                      inspect: { _, seat, view in
                          #expect(view.humanColor.seat == seat && view.computerSeat == Seat(1 - seat.index))
                      })
    }
}
