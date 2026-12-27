import SuiteCore
import SuiteTestSupport
import Testing
@testable import GomokuRules

@Suite struct GomokuRoomTests {
    @Test(arguments: 1...6) func eachPersonSeesTheirOwnSide(seed: UInt64) throws {
        try checkRoom(GomokuRules.self, options: .init(opening: seed % 2 == 0 ? .swap : .free, opponent: .person, starter: .random), seed: seed, rotates: false, maxMoves: 80,
                      choose: { state, random in random.element(of: state.roomMoves) },
                      inspect: { _, seat, view in
                          #expect(view.humanSeat == seat && view.computerSeat == Seat(1 - seat.index))
                      })
    }
}

private extension GomokuState {
    /// Tudo o que se pode jogar agora.
    var roomMoves: [GomokuMove] {
        guard ending == nil else { return [] }
        if case .choosing(let canExtend) = phase {
            return [.take(.black), .take(.white)] + (canExtend ? [.extend] : [])
        }
        return GomokuBoard.size.points.filter(canPlace).map(GomokuMove.place)
    }
}
