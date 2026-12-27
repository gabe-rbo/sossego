import SuiteCore
import Testing
@testable @_spi(Tuning) import CorreioRules

private enum Arena {
    static func play(_ options: Options, seed: UInt64, _ levels: [ComputerLevel],
                     each: (State, Move) throws -> Void = { _, _ in }) throws -> [Int] {
        var state = try CorreioRules.newGame(options: options, seed: seed)
        var random = SeededGenerator(seed: seed &* 31 &+ 7)
        while let seat = CorreioRules.seatToMove(in: state) {
            let move = try state.phase == .roundOver ? .nextRound : CorreioComputer(level: levels[seat.index]).chooseMove(
                from: CorreioRules.observation(of: state, for: seat), seat: seat, random: &random)
            try each(state, move)
            state = try #require(CorreioRules.applying(move, to: state), "jogada ilegal: \(move)")
        }
        return state.wins
    }

    /// Rodadas que `a` vence contra `b`, trocando de lugar com as mesmas cartas.
    static func rate(_ a: ComputerLevel, _ b: ComputerLevel, rounds: Int) async throws -> Double {
        let lanes = 4
        let wins = try await withThrowingTaskGroup(of: Int.self) { group in
            for lane in 0..<lanes {
                group.addTask {
                    try stride(from: lane, to: rounds, by: lanes).reduce(0) { sum, round in
                        let side = round % 2
                        return try sum + play(Options(players: 2, length: .single), seed: UInt64(round / 2),
                                              side == 0 ? [a, b] : [b, a])[side]
                    }
                }
            }
            return try await group.reduce(0, +)
        }
        return Double(wins) / Double(rounds)
    }
}

@Suite(.serialized) struct ComputerTests {
    /// A sorte pesa muito em uma rodada, então a escala só aparece em muitas.
    @Test func levelsClimb() async throws {
        for (strong, weak, rounds) in [
            (ComputerLevel.casual, ComputerLevel.iniciante, 4000), (.intermediario, .casual, 4000),
            (.forte, .casual, 2000), (.mestre, .casual, 500),
        ] {
            let rate = try await Arena.rate(strong, weak, rounds: rounds)
            let error = 0.5 / Double(rounds).squareRoot()
            print("ESCALA \(strong) x \(weak): \(rate) ± \(error)")
            #expect(rate > 0.5 + 2 * error, "\(strong) x \(weak): \(rate)")
        }
    }

    @Test(arguments: everyVariant) func finishesEveryVariant(options: Options) throws {
        let levels: [ComputerLevel] = [.casual, .iniciante, .intermediario, .forte]
        #expect(try Arena.play(options, seed: 9, levels).max() == options.goal)
    }

    /// Trocar o que o lugar não vê não muda a decisão de nenhum nível.
    @Test(arguments: ComputerLevel.allCases) func doesNotPeek(level: ComputerLevel) throws {
        var shuffler = SeededGenerator(seed: 4), checked = 0
        _ = try Arena.play(Options(players: 4), seed: 21, Array(repeating: .casual, count: 4)) { state, _ in
            guard state.phase == .play else { return }
            let me = state.turn
            var other = state, pool = other.deck + [other.aside]
            let hidden = other.hands.indices.filter { $0 != me && other.isIn($0) && other.known(by: me, of: $0) == nil }
            for seat in hidden { pool.append(other.hands[seat]) }
            shuffler.shuffle(&pool)
            for seat in hidden { other.hands[seat] = pool.removeLast() }
            other.aside = pool.removeLast()
            other.deck = pool
            other.random = SeededGenerator(seed: 99)
            let moves = try [state, other].map {
                var random = SeededGenerator(seed: 77)
                return try CorreioComputer(level: level).chooseMove(
                    from: CorreioRules.observation(of: $0, for: Seat(me)), seat: Seat(me), random: &random)
            }
            #expect(moves[0] == moves[1])
            checked += 1
        }
        #expect(checked > 10)
    }

    /// Quem viu a carta a derruba na primeira chance.
    @Test(arguments: [ComputerLevel.intermediario, .forte, .mestre]) func usesWhatItSaw(level: ComputerLevel) throws {
        var state = table([.gossip, .courier], drawn: .godmother, deck: [.gossip, .gossip, .bully, .neighbor])
        state.known[1] = 6
        var random = SeededGenerator(seed: 5)
        let move = try CorreioComputer(level: level).chooseMove(
            from: CorreioRules.observation(of: state, for: Seat(0)), seat: Seat(0), random: &random)
        #expect(move == .play(.gossip, on: 1, guess: .courier))
    }
}
