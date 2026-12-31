import CardCore
import SuiteCore
import SuiteTestSupport
import Testing
@testable import TrucoRules

@Suite struct TrucoRoomTests {
    @Test(arguments: 0..<everyVariant.count, 1...6) func nothingHiddenLeavesTheTable(variant: Int, seed: UInt64) throws {
        try checkRoom(
            TrucoRules.self, options: everyVariant[variant], seed: seed, rotates: true, maxMoves: 400,
            imagine: { state, seat, random in
                var other = State(imagining: TrucoRules.observation(of: state, for: seat), random: &random)
                other.result = state.result
                return other
            },
            choose: { state, random in
                let moves = TrucoRules.legalMoves(in: state)
                // Correr sempre acabaria com as mãos cedo demais.
                return random.element(of: moves.count > 1 ? moves.filter { $0 != .run || random.int(below: 4) == 0 } : moves)
            },
            inspect: { table, seat, view in
                if !table.isPlayedBlind { #expect(view.hands[0] == table.hands[seat.index]) }
                #expect(Set(view.allCards) == Set(table.allCards) && view.allCards.count == table.allCards.count)
                #expect(view.scores[0] == table.scores[seat.index % 2])
                #expect(view.games[0] == table.games[seat.index % 2])
            })
    }

    @Test func aPersonAnswersForThePair() throws {
        let state = try TrucoRules.newGame(options: .mineiro, seed: 3)
        #expect(state.people == nil)
        let caller = state.turn, rival = (caller + 3) % 4
        let seated = try #require(TrucoRules.seating([rival, caller], in: state)?.after(.raise))
        // O próximo a jogar é do computador, então quem responde é a pessoa do mesmo lado.
        #expect(TrucoRules.seatToMove(in: seated) == Seat(rival))
        let alone = try #require(TrucoRules.seating([caller], in: state)?.after(.raise))
        #expect(TrucoRules.seatToMove(in: alone) == Seat((caller + 1) % 4))
    }
}
