import CardCore
import Foundation
import SuiteCore
import Testing
@testable @_spi(Tuning) import TrucoRules

/// Quem joga em um lugar: um nível ou um jogador com um vício.
protocol Player: Sendable {
    func move(_ observation: TrucoObservation, _ random: inout SeededGenerator) throws -> Move
}

extension TrucoComputer: Player {
    func move(_ observation: TrucoObservation, _ random: inout SeededGenerator) throws -> Move {
        try chooseMove(from: observation, seat: Seat(observation.seat), random: &random)
    }
}

/// Joga as cartas como o nível forte, mas aposta sempre do mesmo jeito.
struct Stubborn: Player {
    enum Habit: String, CaseIterable, Sendable { case alwaysAccepts, alwaysRuns, alwaysRaises }
    let habit: Habit
    private let cards = TrucoComputer(level: .forte)

    init(_ habit: Habit) { self.habit = habit }

    func move(_ observation: TrucoObservation, _ random: inout SeededGenerator) throws -> Move {
        switch (habit, observation.phase) {
        case (.alwaysAccepts, .answer), (.alwaysRaises, .answer): return .accept
        case (.alwaysRuns, .answer): return .run
        case (.alwaysRaises, .play) where observation.canRaise: return .raise
        default:
            let move = try cards.move(observation, &random)
            guard move == .raise else { return move }
            var skill = TrucoSkill.of(.forte)
            // Sem aumentar por conta própria: aposta como se nunca valesse a pena.
            (skill.depth, skill.idleBluff, skill.noise) = (0, 0, 0)
            let quiet = try TrucoComputer(skill: skill).move(observation, &random)
            return quiet == .raise ? .play(0) : quiet
        }
    }
}

enum Arena {
    /// Fração de partidas vencidas por `a`. Cada semente é jogada duas vezes, trocando os lados.
    static func duel(
        _ a: any Player, _ b: any Player, options: Options = Options(table: .duel), matches: Int
    ) async throws -> (rate: Double, error: Double) {
        let lanes = 4
        let wins = try await withThrowingTaskGroup(of: [Double].self) { group in
            for lane in 0..<lanes {
                group.addTask {
                    try stride(from: lane, to: matches, by: lanes).map { seed in
                        var wins = 0.0
                        for side in 0..<2 {
                            let end = try play(options: options, seed: UInt64(seed)) { $0 % 2 == side ? a : b }
                            if end.winner == side { wins += 0.5 }
                        }
                        return wins
                    }
                }
            }
            return try await group.reduce(into: []) { $0 += $1 }
        }
        let mean = wins.reduce(0, +) / Double(wins.count)
        let variance = wins.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(wins.count - 1)
        return (mean, (variance / Double(wins.count)).squareRoot())
    }

    @discardableResult static func play(
        options: Options, seed: UInt64, player: (Int) -> any Player, each: (State, Move) throws -> Void = { _, _ in }
    ) throws -> State {
        var state = try TrucoRules.newGame(options: options, seed: seed)
        var random = SeededGenerator(seed: seed &* 31 &+ 7)
        while let seat = TrucoRules.seatToMove(in: state) {
            let move = try player(seat.index).move(TrucoRules.observation(of: state, for: seat), &random)
            try each(state, move)
            state = try #require(TrucoRules.applying(move, to: state), "jogada ilegal: \(move)")
            try #require(state.handNumber < 500)
        }
        return state
    }
}

/// Em série: cada duelo já usa quatro núcleos.
@Suite(.serialized) struct ComputerTests {
    /// O solucionador e as regras contam a mesma história, conferido por força bruta.
    @Test(arguments: everyVariant) func solverMatchesTheRules(options: Options) throws {
        func value(_ state: State) -> Int {
            if state.phase == .over { return state.result!.team.map { $0 == 0 ? 1 : -1 } ?? 0 }
            let values = state.hands[state.turn].indices.map { value(TrucoRules.applying(.play($0), to: state)!) }
            return state.turn % 2 == 0 ? values.max()! : values.min()!
        }
        for seed in 0..<(options.table == .duel ? 200 : 12) as Range<UInt64> {
            var state = try TrucoRules.newGame(options: options, seed: seed)
            var random = SeededGenerator(seed: seed)
            for _ in 0..<random.int(below: 3) where state.phase == .play {
                state = TrucoRules.applying(.play(random.int(below: state.hands[state.turn].count)), to: state)!
            }
            guard state.phase == .play else { continue }
            var skill = TrucoSkill.of(.mestre)
            skill.worlds = 1
            var position = TrucoSolver.Position()
            for (seat, hand) in state.hands.enumerated() { position.setHand(seat, hand.map(state.strength)) }
            position.turn = state.turn
            for trick in state.tricks {
                for play in trick.plays { TrucoSolver.add(state.strength(play.card), seat: play.seat, to: &position) }
                if trick.plays.count == options.seatCount {
                    position.firstTrick = position.topTeams == 3 ? 2 : position.topTeams - 1
                    (position.played, position.top, position.topTeams) = (0, -2, 0)
                } else {
                    position.opener = trick.leader
                }
            }
            #expect(TrucoSolver(options: options, starter: state.starter).value(position) == value(state))
        }
    }

    @Test(arguments: zip(ComputerLevel.allCases, ComputerLevel.allCases.dropFirst()))
    func eachLevelBeatsThePrevious(weak: ComputerLevel, strong: ComputerLevel) async throws {
        let result = try await Arena.duel(TrucoComputer(level: strong), TrucoComputer(level: weak), matches: 400)
        print("ESCALA \(strong) x \(weak): \(result.rate) ± \(result.error)")
        #expect(result.rate - 0.5 > 2 * result.error, "\(strong) x \(weak): \(result.rate) ± \(result.error)")
    }

    @Test(arguments: [Options.mineiro, .paulista])
    func theMasterBeatsTheBeginnerInPairs(options: Options) async throws {
        let result = try await Arena.duel(
            TrucoComputer(level: .mestre), TrucoComputer(level: .iniciante), options: options, matches: 120)
        print("DUPLAS mestre x iniciante: \(result.rate) ± \(result.error)")
        #expect(result.rate - 0.5 > 2 * result.error, "\(result.rate) ± \(result.error)")
    }

    /// Com as regras da casa trocadas, jogar melhor continua valendo a pena.
    @Test(arguments: [
        Options(table: .duel, hasSpecialHand: false), Options(table: .duel, ladder: .mineiraNoveOito, threeAndHalf: true),
        Options(table: .duel, tieLead: .firstTier, length: .bestOfThree),
    ])
    func theMasterPlaysTheHouseRules(options: Options) async throws {
        let result = try await Arena.duel(
            TrucoComputer(level: .mestre), TrucoComputer(level: .casual), options: options, matches: 100)
        print("REGRAS DA CASA mestre x casual: \(result.rate) ± \(result.error)")
        #expect(result.rate - 0.5 > 2 * result.error, "\(result.rate) ± \(result.error)")
    }

    /// Quem aposta sempre igual perde para o mestre.
    @Test(arguments: Stubborn.Habit.allCases) func punishesHabits(habit: Stubborn.Habit) async throws {
        let result = try await Arena.duel(TrucoComputer(level: .mestre), Stubborn(habit), matches: 100)
        print("VÍCIO \(habit): \(result.rate) ± \(result.error)")
        #expect(result.rate - 0.5 > 2 * result.error, "\(habit): \(result.rate) ± \(result.error)")
    }

    /// O mestre blefa: pede com mão fraca às vezes, mas bem menos do que com mão forte.
    @Test func bluffsInModeration() throws {
        var raised = [0, 0], seen = [0, 0]
        let options = Options(table: .duel)
        for seed in 0..<300 as Range<UInt64> {
            try Arena.play(options: options, seed: seed, player: { _ in TrucoComputer(level: .mestre) }) { state, move in
                guard state.phase == .play, state.step == 0, state.lastRaiser == nil, state.hands[state.turn].count == 3,
                      state.raiseStep(for: state.turn) != nil else { return }
                let strengths = state.hands[state.turn].map(state.strength).sorted()
                // Fraca: nada acima de um rei. Forte: uma manilha e um três ou mais.
                let kind = strengths[2] <= 6 ? 0 : strengths[2] >= 11 && strengths[1] >= 9 ? 1 : nil
                guard let kind else { return }
                seen[kind] += 1
                if move == .raise { raised[kind] += 1 }
            }
        }
        let (weak, strong) = (Double(raised[0]) / Double(seen[0]), Double(raised[1]) / Double(seen[1]))
        print("BLEFE fraca \(raised[0])/\(seen[0]) forte \(raised[1])/\(seen[1])")
        #expect(weak > 0.03 && weak < 0.35, "\(weak)")
        #expect(strong > 0.4 && strong > weak * 2, "\(strong)")
    }

    @Test(arguments: everyVariant) func finishesEveryVariant(options: Options) throws {
        for (index, level) in ComputerLevel.allCases.enumerated() {
            #expect(try Arena.play(options: options, seed: UInt64(index)) { _ in TrucoComputer(level: level) }.isMatchOver)
        }
    }

    /// Trocar tudo o que o lugar não vê não muda a decisão, em nenhuma fase.
    @Test(arguments: everyVariant) func doesNotPeek(options: Options) throws {
        var random = SeededGenerator(seed: 99)
        var phases: [TrucoRules.Phase: Int] = [:]
        for seed in 0..<12 as Range<UInt64> {
            try Arena.play(options: options, seed: seed, player: { _ in TrucoComputer(level: .intermediario) }) { state, _ in
                guard state.phase != .over else { return }
                let seat = TrucoRules.seatToMove(in: state)!
                let seen = TrucoRules.observation(of: state, for: seat)
                let other = State(imagining: seen, random: &random)
                #expect(TrucoRules.observation(of: other, for: seat) == seen)
                var first = SeededGenerator(seed: 3), second = first
                let computer = TrucoComputer(level: .mestre)
                let real = try computer.chooseMove(from: seen, seat: seat, random: &first)
                let swapped = try computer.chooseMove(
                    from: TrucoRules.observation(of: other, for: seat), seat: seat, random: &second)
                #expect(real == swapped)
                if other.hands != state.hands { phases[state.phase, default: 0] += 1 }
            }
        }
        // Sem a mão especial não há decisão antes da primeira carta.
        #expect(phases.keys.count == (options.hasSpecialHand ? 3 : 2), "\(phases)")
    }

    @Test func stopsWhenCancelled() async throws {
        let state = try TrucoRules.newGame(options: .mineiro, seed: 1)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            var random = SeededGenerator(seed: 1)
            let seat = TrucoRules.seatToMove(in: state)!
            return try TrucoComputer(level: .mestre).chooseMove(
                from: TrucoRules.observation(of: state, for: seat), seat: seat, random: &random)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
