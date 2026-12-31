import CardCore
import SuiteCore
import SuiteTestSupport
import Testing
@testable import CachetaRules

@Suite struct CachetaRoomTests {
    @Test(arguments: 0..<everyVariant.count) func nothingHiddenLeavesTheTable(variant: Int) throws {
        try checkRoom(
            CachetaRules.self, options: everyVariant[variant], seed: UInt64(variant), rotates: true, maxMoves: 500,
            imagine: { state, seat, random in
                var other = state
                let me = seat.index, winner = state.phase == .over && state.result?.win != nil ? state.result?.winner : nil
                let others = state.hands.indices.filter { $0 != me && $0 != winner }
                // Embaralha o que ele não viu: as mãos dos outros, menos o que pegaram do lixo, e o monte.
                var pool = random.shuffled(state.stock + others.flatMap { seat in
                    state.hands[seat].filter { !state.pickups[seat].contains($0) }
                })
                for seat in others {
                    let count = state.hands[seat].count - state.pickups[seat].count
                    other.hands[seat] = random.shuffled(state.pickups[seat] + pool.suffix(count))
                    pool.removeLast(count)
                }
                other.stock = pool
                // Só o primeiro a poder bater é público.
                other.claimants = Array(state.claimants.prefix(1)) + state.hands.indices.filter {
                    _ in !state.claimants.isEmpty && random.int(below: 2) == 0
                }
                return other
            },
            choose: { state, random in
                let moves = CachetaRules.legalMoves(in: state)
                return moves.contains(.knock) ? .knock : random.element(of: moves)
            },
            inspect: { table, seat, view in
                #expect(view.hands[0] == table.hands[seat.index] && view.lives[0] == table.lives[seat.index])
                #expect(Set(view.allCards) == Set(table.allCards) && view.allCards.count == table.allCards.count)
            })
    }

    @Test func theMatchGoesOnWhileSomeoneIsPlaying() throws {
        var state = try CachetaRules.newGame(options: Options(players: 4), seed: 1)
        state.phase = .over
        state.lives = [0, 3, 2, 0]
        #expect(state.isMatchOver)
        #expect(try #require(CachetaRules.seating([0, 1], in: state)).isMatchOver == false)
        #expect(try #require(CachetaRules.seating([0, 3], in: state)).isMatchOver)
    }
}
