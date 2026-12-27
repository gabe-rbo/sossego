import SuiteCore
import SuiteTestSupport
import Testing
@testable import CasaraoRules

@Suite struct CasaraoRoomTests {
    @Test(arguments: 0..<24) func secretsStayOnTheTable(seed: Int) throws {
        let options = everyVariant[seed % everyVariant.count]
        try checkRoom(
            CasaraoRules.self, options: options, seed: UInt64(seed), rotates: true, maxMoves: 160,
            imagine: { state, seat, random in reimagined(state, for: seat.index, &random) },
            choose: { state, random in
                // Na vista não se sabe a resposta, então acusar é só de vez em quando, no palpite.
                if state.decider == state.turn, random.chance(1, in: 80) {
                    return .accuse(Theory(random.element(of: Clue.suspects)!, random.element(of: Clue.tools)!, random.element(of: Clue.rooms)!))
                }
                return random.element(of: CasaraoRules.legalMoves(in: state))
            },
            inspect: { table, seat, view in
                #expect(view.hand(of: 0) == table.hand(of: seat.index) && view.handCounts[0] == table.handCounts[seat.index])
                #expect(view.pawns[0] == table.pawns[seat.index] && view.places == table.places)
                guard table.phase != .over else { return }
                #expect((view.solution != nil) == table.isOut[seat.index])
                for other in 1..<view.players { #expect(view.hand(of: other).isEmpty) }
                for (mine, real) in zip(view.inquiries, table.inquiries) where real.shown != nil {
                    #expect((mine.shown != nil) == (real.asker == seat.index || real.answerer == seat.index))
                }
            })
    }

    /// Quem só assiste não recebe a carta, nem no histórico.
    @Test func bystandersDoNotGetTheCard() {
        let state = sorted.inside(1).after(.ask(Clue.suspects[0], Clue.tools[0]))
        let move = Move.show(Clue(rawValue: 13))
        #expect(CasaraoRules.shownMove(move, by: Seat(2), to: Seat(0), in: state) == move)
        #expect(CasaraoRules.shownMove(move, by: Seat(2), to: Seat(2), in: state) == move)
        #expect(CasaraoRules.shownMove(move, by: Seat(2), to: Seat(1), in: state) == .end)
    }
}

/// A mesma mesa com tudo o que `seat` não viu sorteado de novo: as mãos dos outros, a solução, os dados que virão e as
/// cartas mostradas entre outras pessoas. Respeita quem respondeu e quem passou, que ele ouviu.
func reimagined(_ state: State, for seat: Int, _ random: inout SeededGenerator) -> State {
    var other = state
    other.random = SeededGenerator(seed: random.next())
    guard state.phase != .over else { return state }
    let file = CaseFile(state.redacted(for: seat), seat: seat)
    guard let world = file.worlds(1, random: &random).first else {
        Issue.record("nenhum mundo: \(file.isBroken) \(state.isOut) \(seat) \(file.owners) \(file.clauses) \(state.holder) \(state.handCounts)")
        return state
    }
    other.holder = world.map { $0 == UInt8(state.players) ? State.solution : Int8($0) }
    for index in other.inquiries.indices {
        let inquiry = other.inquiries[index]
        guard let answerer = inquiry.answerer, inquiry.asker != seat, answerer != seat, inquiry.shown != nil else { continue }
        other.inquiries[index].shown = random.element(of: inquiry.theory.clues.filter { other.holder[$0.rawValue] == Int8(answerer) })
    }
    return other
}
