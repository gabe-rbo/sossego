import CardCore
import SuiteCore
import SuiteTestSupport
import Testing
@testable import MauMauRules

@Suite struct RoomTests {
    @Test(arguments: 0..<everyVariant.count) func nothingHiddenLeavesTheTable(variant: Int) throws {
        for seed in 0..<3 {
            try checkRoom(
                MauMauRules.self, options: everyVariant[variant], seed: UInt64(variant * 10 + seed), rotates: true, maxMoves: 300,
                imagine: { state, seat, random in state.reimagined(for: seat.index, &random) },
                choose: { state, random in random.element(of: MauMauRules.legalMoves(in: state)) },
                inspect: { table, seat, view in
                    #expect(view.hands[0] == table.hands[seat.index] && view.points[0] == table.points[seat.index])
                    #expect(view.allCards.count == table.allCards.count && Set(view.allCards) == Set(table.allCards))
                })
        }
    }
}

extension State {
    /// Outra mesa que este lugar não distinguiria desta.
    func reimagined(for viewer: Int, _ random: inout SeededGenerator) -> State {
        var other = self
        let isOpen = phase == .over
        let others = hands.indices.filter { $0 != viewer && !isOpen }
        var pool = random.shuffled(stock + others.flatMap { hands[$0] })
        for seat in others {
            other.hands[seat] = Array(pool.suffix(hands[seat].count))
            pool.removeLast(hands[seat].count)
        }
        other.stock = pool
        return other
    }
}
