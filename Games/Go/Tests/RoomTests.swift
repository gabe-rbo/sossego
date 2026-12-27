import SuiteCore
import SuiteTestSupport
import Testing
@testable import GoRules

@Suite struct GoRoomTests {
    @Test(arguments: 1...6) func eachPersonSeesTheirOwnSide(seed: UInt64) throws {
        try checkRoom(GoRules.self, options: .init(opponent: .person, humanColor: .random), seed: seed, rotates: false, maxMoves: 200,
                      choose: { state, random in random.element(of: goMoves(state)) },
                      inspect: { _, seat, view in
                          #expect(view.humanColor.seat == seat && view.computerSeat == Seat(1 - seat.index))
                      })
    }
}

/// Passa com frequência, para chegar à contagem.
private func goMoves(_ state: GoState) -> [GoRules.Move] {
    switch state.phase {
    case .playing: Array(state.board.size.points.filter(state.canPlay).prefix(3)).map(GoRules.Move.play) + [.pass, .pass]
    case .counting: [.accept, .resume] + state.board.size.points.filter { state.board.color(at: $0) != nil }.prefix(3).map(GoRules.Move.toggleDead)
    case .over: []
    }
}
