@testable import ContendaRules
import SuiteCore
import SuiteTestSupport
import Testing

struct RoomTests {
    @Test func everySeatSeesOnlyItsOwn() throws {
        for var options in variants() {
            for players in ContendaOptions.playerRange {
                options.players = players
                for seed in 0..<2 {
                    try checkRoom(Rules.self, options: options, seed: UInt64(seed), rotates: true, maxMoves: 160, imagine: imagine, choose: randomMove) { table, seat, view in
                        #expect(view.goals[0] == .hidden || !table.table.isOver || !view.goals.contains(.hidden))
                        #expect(view.table.lands(0) == table.table.lands(seat.index))
                    }
                }
            }
        }
    }

    /// Outra partida possível: monte, mãos e objetivos dos outros sorteados de novo.
    private func imagine(_ state: ContendaState, _ seat: Seat, _ random: inout SeededGenerator) -> ContendaState {
        guard !state.table.isOver else { return state }
        var next = state
        next.dice = SeededGenerator(seed: random.next())
        let others = state.table.seats.filter { $0 != seat.index }
        var unseen = random.shuffled(others.flatMap { state.hands[$0] } + state.deck)
        for other in others {
            next.hands[other] = unseen.prefix(state.table.cardCounts[other]).sorted()
            unseen.removeFirst(state.table.cardCounts[other])
            next.goals[other] = random.element(of: state.table.options.goals) ?? .last
        }
        next.deck = unseen
        return next
    }
}
