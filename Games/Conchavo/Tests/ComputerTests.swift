import SuiteCore
import Testing
@testable @_spi(Tuning) import ConchavoRules

private enum Arena {
    static func play(_ options: ConchavoOptions, seed: UInt64, _ players: [ConchavoSkill],
                     each: (ConchavoRules.State, ConchavoRules.Move) throws -> Void = { _, _ in }) throws -> Int {
        var state = try ConchavoRules.newGame(options: options, seed: seed)
        var random = SeededGenerator(seed: seed &* 31 &+ 7)
        while let seat = ConchavoRules.seatToMove(in: state) {
            let move = try ConchavoComputer(skill: players[seat.index]).chooseMove(
                from: ConchavoRules.observation(of: state, for: seat), seat: seat, random: &random)
            try each(state, move)
            state = try #require(ConchavoRules.applying(move, to: state), "jogada ilegal: \(move)")
        }
        return state.alive[0]
    }

    /// Vitórias de `a` contra `b`, trocando de lugar com as mesmas cartas.
    static func wins(_ a: ConchavoSkill, _ b: ConchavoSkill, games: Int) async throws -> Double {
        let lanes = 4
        let wins = try await withThrowingTaskGroup(of: Int.self) { group in
            for lane in 0..<lanes {
                group.addTask {
                    try stride(from: lane, to: games, by: lanes).count { game in
                        let side = game % 2
                        return try play(ConchavoOptions(players: 2), seed: UInt64(game / 2), side == 0 ? [a, b] : [b, a]) == side
                    }
                }
            }
            return try await group.reduce(0, +)
        }
        return Double(wins) / Double(games)
    }

    static func instinct(_ change: (inout ConchavoInstinct) -> Void) -> ConchavoSkill {
        var skill = ConchavoSkill(worlds: 0)
        change(&skill.instinct)
        return skill
    }
}

@Suite(.serialized) struct ComputerTests {
    /// O mestre ganha pouco do forte cara a cara; a vantagem dele aparece contra quem tem manias.
    @Test func levelsClimb() async throws {
        let levels = ComputerLevel.allCases.map(ConchavoSkill.of)
        for (step, games) in [(1, 6000), (2, 800), (3, 600)] {
            let rate = try await Arena.wins(levels[step], levels[step - 1], games: games)
            let error = 0.5 / Double(games).squareRoot()
            print("ESCALA \(step) x \(step - 1): \(rate) ± \(error)")
            #expect(rate > 0.5 + 2 * error, "\(step): \(rate)")
        }
        let rate = try await Arena.wins(levels[4], levels[2], games: 200)
        #expect(rate > 0.57, "mestre x intermediário: \(rate)")
    }

    /// Quem sempre faz a mesma coisa perde.
    @Test func punishesHabits() async throws {
        let habits: [(String, ConchavoSkill)] = [
            ("nunca mente", Arena.instinct { $0.bluff = 0; $0.bluffBlock = 0 }),
            ("mente sempre", Arena.instinct { $0.bluff = 3; $0.bluffBlock = 0.9 }),
            ("sempre duvida", Arena.instinct { $0.doubt = 5 }),
            ("nunca duvida", Arena.instinct { $0.doubt = -5 }),
        ]
        for (name, habit) in habits {
            let rate = try await Arena.wins(.of(.mestre), habit, games: 120)
            print("MANIA \(name): \(rate)")
            #expect(rate > 0.57, "\(name): \(rate)")
        }
    }

    /// Mente às vezes, nem sempre nem nunca, e duvida às vezes.
    @Test(arguments: [ComputerLevel.intermediario, .forte, .mestre]) func bluffsInModeration(level: ComputerLevel) throws {
        var claims = 0, lies = 0, chances = 0, doubts = 0
        for seed in 0..<12 {
            _ = try Arena.play(ConchavoOptions(players: 3), seed: UInt64(seed), Array(repeating: .of(level), count: 3)) { state, move in
                if case .act(let action, _) = move, let role = action.claim {
                    claims += 1
                    if !state.hands[state.turn].has(role) { lies += 1 }
                }
                if state.doubted != nil {
                    chances += 1
                    if move == .challenge { doubts += 1 }
                }
            }
        }
        let (lying, doubting) = (Double(lies) / Double(claims), Double(doubts) / Double(chances))
        print("BLEFE \(level): mente \(lying), duvida \(doubting)")
        #expect((0.1...0.65).contains(lying))
        #expect((0.03...0.5).contains(doubting))
    }

    /// Trocar as cartas que o lugar não vê não muda a decisão de nenhum nível.
    @Test(arguments: ComputerLevel.allCases) func doesNotPeek(level: ComputerLevel) throws {
        var shuffler = SeededGenerator(seed: 4), checked = 0
        for seed in 0..<3 {
            _ = try Arena.play(ConchavoOptions(players: 4), seed: UInt64(seed), Array(repeating: .of(.casual), count: 4)) { state, _ in
                let seat = Seat(try #require(state.decider))
                var other = state
                var pool = other.deck
                for rival in other.hands.indices where rival != seat.index {
                    for index in 0..<other.hands[rival].count { pool.append(other.hands[rival][index]) }
                }
                shuffler.shuffle(&pool)
                for rival in other.hands.indices where rival != seat.index {
                    for index in 0..<other.hands[rival].count { other.hands[rival][index] = pool.removeLast() }
                }
                other.deck = pool
                other.random = SeededGenerator(seed: 99)
                let moves = try [state, other].map {
                    var random = SeededGenerator(seed: 77)
                    return try ConchavoComputer(level: level).chooseMove(
                        from: ConchavoRules.observation(of: $0, for: seat), seat: seat, random: &random)
                }
                #expect(moves[0] == moves[1])
                checked += 1
            }
        }
        #expect(checked > 60)
    }

    @Test func finishesEveryVariant() throws {
        for players in ConchavoOptions.playerRange {
            for base in [ConchavoOptions.classic, .quick, .dry, ConchavoOptions(copies: 5, startingCoins: 0, forcedScandal: false)] {
                var options = base
                options.players = players
                let levels = (0..<players).map { ConchavoSkill.of([.casual, .iniciante, .intermediario][$0 % 3]) }
                let winner = try Arena.play(options, seed: 5, levels)
                #expect((0..<players).contains(winner))
            }
        }
    }
}
