import SuiteCore
import Testing
@testable import MutiraoRules

@Suite struct PartnerTests {
    /// Os parceiros sozinhos à mesa, com cada jogada conferida pelas regras.
    static func play(_ options: Options, seed: UInt64, each: (State, Move) -> Void = { _, _ in }) throws -> State {
        var state = try MutiraoRules.newGame(options: options, seed: seed), random = SeededGenerator(seed: seed &* 31 &+ 7), moves = 0
        while let seat = MutiraoRules.seatToMove(in: state) {
            let move = try MutiraoPartner().chooseMove(from: MutiraoRules.observation(of: state, for: seat), seat: seat, random: &random)
            each(state, move)
            state = try #require(MutiraoRules.applying(move, to: state), "jogada ilegal: \(move)")
            moves += 1
            try #require(moves < 2000, "a partida não acaba")
        }
        return state
    }

    @Test(arguments: everyVariant.indices) func playsLegalGames(index: Int) throws {
        #expect(try Self.play(everyVariant[index], seed: UInt64(index)).ending != nil)
    }

    /// Pegar a carta de uma pessoa é decisão dela.
    @Test func neverTakesFromPeople() throws {
        for seed in 0..<6 {
            _ = try Self.play(Options(players: 3), seed: UInt64(seed)) { state, move in
                guard state.decider != 0, case .take(_, let seat) = move else { return }
                #expect(!state.people.contains(seat))
            }
        }
    }

    /// Com a cura na mão e no posto, não há o que pensar.
    @Test func winsWhenItCan() throws {
        var state = State.bare([.nurse, .driver], hands: [City.all.filter { $0.disease == .blue }.prefix(5).map { Card($0) }])
        state.remedies = [.found, .found, .found, .none]
        var random = SeededGenerator(seed: 1)
        let move = try MutiraoPartner().chooseMove(from: MutiraoRules.observation(of: state, for: Seat(0)), seat: Seat(0), random: &random)
        #expect(move == .cure(.blue))
    }

    /// Mais epidemias, menos vitórias.
    @Test func levelsMatter() throws {
        func wins(_ level: ComputerLevel) throws -> Int {
            try (0..<24).count { try Self.play(Options(players: 2, level: level), seed: UInt64($0)).ending == .won }
        }
        #expect(try wins(.iniciante) > wins(.forte) + 3)
    }
}
