import SuiteCore
import SuiteTestSupport
import Testing
@testable import ConchavoRules

@Suite struct ConchavoRoomTests {
    @Test func alliesStayOnTheTable() throws {
        for (index, options) in everyVariant.enumerated() {
            for seed in 0..<6 {
                try checkRoom(
                    ConchavoRules.self, options: options, seed: UInt64(seed + index * 100), rotates: true, maxMoves: 400,
                    imagine: { state, seat, random in
                        guard state.phase != .over else { return state }
                        var other = state
                        let me = seat.index, drawsForMe = state.turn == me
                        other.random = SeededGenerator(seed: random.next())
                        var pool = state.deck
                        for owner in state.hands.indices where owner != me {
                            pool += (0..<state.hands[owner].count).map { state.hands[owner][$0] }
                        }
                        if state.drawn >= 0, !drawsForMe { pool.append(state.drawn) }
                        pool = random.shuffled(pool)
                        for owner in state.hands.indices where owner != me {
                            for index in 0..<state.hands[owner].count { other.hands[owner][index] = pool.removeLast() }
                        }
                        if state.drawn >= 0, !drawsForMe { other.drawn = pool.removeLast() }
                        other.deck = pool
                        return other
                    },
                    choose: { state, random in random.element(of: ConchavoRules.legalMoves(in: state)) },
                    inspect: { table, seat, view in
                        #expect(view.hands[0] == table.hands[seat.index] && view.coins[0] == table.coins[seat.index])
                        #expect(view.fallenRoles(of: 0) == table.fallenRoles(of: seat.index))
                        #expect(view.log.count == table.log.count && view.deckCount == table.deckCount)
                        guard table.phase != .over else { return }
                        #expect(view.hands.dropFirst().allSatisfy { $0.roles.allSatisfy { $0 == nil } })
                    })
            }
        }
    }
}
