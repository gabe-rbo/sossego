import CardCore
import SuiteCore
import SuiteTestSupport
import Testing
@testable import BuracoRules

@Suite struct BuracoRoomTests {
    @Test(arguments: 0..<everyVariant.count, 1...2) func nothingHiddenLeavesTheTable(variant: Int, seed: UInt64) throws {
        try checkRoom(
            BuracoRules.self, options: everyVariant[variant], seed: seed, rotates: true, maxMoves: 300,
            imagine: { state, seat, random in
                var other = state
                let others = state.hands.indices.filter { $0 != seat.index }
                // Embaralha o que ele não viu: as mãos dos outros, menos o que pegaram do lixo, os mortos e o monte.
                var pool = random.shuffled(state.stock + state.mortos.flatMap { $0 } + others.flatMap { seat in
                    state.hands[seat].filter { !state.known[seat].contains($0) }
                })
                func take(_ count: Int) -> [Card] {
                    defer { pool.removeLast(count) }
                    return Array(pool.suffix(count))
                }
                for seat in others {
                    other.hands[seat] = state.known[seat] + take(state.hands[seat].count - state.known[seat].count)
                }
                other.mortos = state.mortos.map { take($0.count) }
                other.stock = pool
                return other
            },
            choose: { state, random in
                let moves = BuracoRules.candidateMoves(in: state)
                let lays = moves.filter { if case .lay = $0 { true } else { false } }
                return random.element(of: lays.isEmpty ? moves : lays)
            },
            inspect: { table, seat, view in
                #expect(view.hands[0] == table.hands[seat.index] && view.scores[0] == table.scores[seat.index % 2])
                #expect(Set(view.allCards) == Set(table.allCards) && view.allCards.count == table.allCards.count)
            })
    }
}
