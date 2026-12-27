import SuiteCore
import SuiteTestSupport
import Testing
@testable import CorreioRules

@Suite struct CorreioRoomTests {
    @Test(arguments: 0..<24) func handsStayOnTheTable(seed: Int) throws {
        let options = CorreioOptions(players: 2 + seed % 3, breaksTies: seed % 2 == 0, opensThree: seed % 4 < 2)
        try checkRoom(
            CorreioRules.self, options: options, seed: UInt64(seed), rotates: true, maxMoves: 400,
            imagine: { state, seat, random in
                var other = state
                let me = seat.index, count = state.players
                other.random = SeededGenerator(seed: random.next())
                if state.phase == .play {
                    let owners = state.hands.indices.filter {
                        $0 != me && state.hands[$0] != 0 && state.known[me * count + $0] == 0
                    }
                    var pool = state.deck + owners.map { state.hands[$0] } + (state.aside == 0 ? [] : [state.aside])
                    if state.turn != me { pool.append(state.drawn) }
                    pool = random.shuffled(pool)
                    for owner in owners { other.hands[owner] = pool.removeLast() }
                    if state.aside != 0 { other.aside = pool.removeLast() }
                    if state.turn != me { other.drawn = pool.removeLast() }
                    other.deck = pool
                } else {
                    other.deck = random.shuffled(state.deck)
                }
                for eye in 0..<count where eye != me {
                    for owner in 0..<count where owner != me { other.known[eye * count + owner] = Int8(random.int(below: 9)) }
                }
                return other
            },
            choose: { state, random in random.element(of: CorreioRules.legalMoves(in: state)) },
            inspect: { table, seat, view in
                #expect(view.hands[0] == table.hands[seat.index] && view.deckCount == table.deckCount)
                #expect(view.wins[0] == table.wins[seat.index])
                if table.phase == .play, table.turn == seat.index { #expect(view.drawn == table.drawn) }
                // As dezesseis cartas continuam sendo as mesmas.
                let cards = view.deck + view.hands + view.open + view.discards.flatMap { $0 } + [view.aside, view.drawn]
                #expect(cards.filter { $0 != 0 }.sorted() == Guest.allCases.flatMap { Array(repeating: Int8($0.rawValue), count: $0.copies) })
            })
    }
}
