import SuiteCore
import SuiteTestSupport
import Testing
@testable import GamaoRules

@Suite struct GamaoRoomTests {
    @Test(arguments: 1...8) func eachPersonPlaysWithTheLightCheckers(seed: UInt64) throws {
        let scoring = GamaoRules.Scoring(target: seed % 2 == 0 ? 1 : 5, usesCube: seed % 2 == 1)
        try checkRoom(
            GamaoRules.self, options: .init(scoring: scoring, opponent: .person), seed: seed, rotates: true, maxMoves: 1500,
            imagine: { state, _, random in
                // Os próximos dados não podem chegar ao outro Mac.
                var other = state
                other.random = SeededGenerator(seed: random.next())
                return other
            },
            choose: { state, random in
                // Dobrar sempre acabaria com a partida em poucos lances.
                let moves = state.legalMoves
                return random.element(of: moves.count > 1 && random.int(below: 8) > 0 ? moves.filter { $0 != .double } : moves)
            },
            inspect: { table, seat, view in
                let player = GamaoPlayer.allCases[seat.index]
                #expect(view.board.pips(.light) == table.board.pips(player) && view.score[0] == table.score[seat.index])
                #expect(view.legalMoves == table.legalMoves)
            })
    }
}
