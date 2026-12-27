import CardCore
import Foundation
import SuiteCore
import Testing
@testable @_spi(Tuning) import PoquerRules

/// Um adversário bobo, para medir: põe tudo sempre, ou paga tudo sempre.
struct Simple: ComputerPlayer {
    typealias Rules = PoquerRules
    let isShover: Bool

    func chooseMove(from seen: PoquerObservation, seat: Seat, random: inout SeededGenerator) throws -> Move {
        if isShover, let range = seen.raiseRange { return .raise(to: range.upperBound) }
        return seen.cost == 0 ? .check : .call
    }
}

enum Arena {
    /// Quanto `strong` ganha por mão, em big blinds, contra `weak` em todos os outros lugares. Cada baralho é jogado uma
    /// vez com o forte em cada lugar, sempre com as fichas iniciais; só a memória de como cada um joga passa adiante.
    static func advantage(
        _ strong: any ComputerPlayer<PoquerRules>, _ weak: any ComputerPlayer<PoquerRules>, options: Options = .standard, deals: Int
    ) async throws -> (blinds: Double, error: Double) {
        let lanes = 3, players = options.players
        let results = try await withThrowingTaskGroup(of: [Double].self) { group in
            for lane in 0..<lanes {
                group.addTask {
                    var habits = (0..<players).map { _ in [PoquerRules.Habits](repeating: .init(), count: players) }
                    return try stride(from: lane, to: deals, by: lanes).map { seed in
                        var total = 0
                        for place in 0..<players {
                            var state = try PoquerRules.newGame(options: options, seed: UInt64(seed))
                            for seat in 0..<players {
                                state.players[seat].habits = habits[place][seat]
                                state.players[seat].habits.hands += 1
                            }
                            let end = try play(state, seed: UInt64(seed)) { $0 == place ? strong : weak }
                            habits[place] = end.players.map(\.habits)
                            total += end.players[place].chips - options.stack
                        }
                        return Double(total) / Double(players) / Double(options.bigBlind(hand: 1))
                    }
                }
            }
            return try await group.reduce(into: []) { $0 += $1 }
        }
        let mean = results.reduce(0, +) / Double(results.count)
        let variance = results.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(results.count - 1)
        return (mean, (variance / Double(results.count)).squareRoot())
    }

    /// Joga até o fim da mão ou, com `isMatch`, da partida.
    @discardableResult static func play(
        _ start: State, seed: UInt64, isMatch: Bool = false, player: (Int) -> any ComputerPlayer<PoquerRules>,
        each: (State) throws -> Void = { _ in }
    ) throws -> State {
        var state = start
        state.people = Array(0..<start.seatCount)
        var random = SeededGenerator(seed: seed &* 31 &+ 7)
        while isMatch || !state.isOver, let seat = PoquerRules.seatToMove(in: state) {
            try each(state)
            let move = try player(seat.index).chooseMove(
                from: PoquerRules.observation(of: state, for: seat), seat: seat, random: &random)
            state = try #require(state.after(move), "jogada ilegal: \(move)")
        }
        return state
    }
}

/// Em série: cada comparação já usa vários núcleos.
@Suite(.serialized) struct ComputerTests {
    @Test(arguments: zip(ComputerLevel.allCases, ComputerLevel.allCases.dropFirst()))
    func eachLevelBeatsThePrevious(weak: ComputerLevel, strong: ComputerLevel) async throws {
        for players in [2, 4, 6] {
            let result = try await Arena.advantage(
                PoquerComputer(level: strong), PoquerComputer(level: weak), options: Options(players: players), deals: 3000)
            print("ESCALA \(strong) x \(weak), \(players): \(result.blinds) ± \(result.error)")
            #expect(result.blinds > 2 * result.error, "\(strong) x \(weak), \(players): \(result.blinds) ± \(result.error)")
        }
    }

    /// Quem põe tudo ou paga tudo não pode dar lucro contra os níveis altos.
    @Test(arguments: [ComputerLevel.forte, .mestre], [true, false])
    func punishesSimpleOpponents(level: ComputerLevel, isShover: Bool) async throws {
        for players in [2, 4] {
            let result = try await Arena.advantage(
                PoquerComputer(level: level), Simple(isShover: isShover), options: Options(players: players), deals: 2000)
            print("CONTRA \(isShover ? "all-in" : "paga tudo") \(level) \(players): \(result.blinds) ± \(result.error)")
            #expect(result.blinds > 2 * result.error, "\(level) \(isShover) \(players): \(result.blinds) ± \(result.error)")
        }
    }

    @Test(arguments: everyVariant) func finishesEveryVariant(options: Options) throws {
        for (index, level) in ComputerLevel.allCases.enumerated() {
            let start = try PoquerRules.newGame(options: options, seed: UInt64(index))
            let end = try Arena.play(start, seed: UInt64(index), isMatch: true) { _ in PoquerComputer(level: level) }
            #expect(end.isMatchOver && end.leaders.count == 1)
        }
    }

    /// Antes do flop, a tabela põe os ases no topo e um 7 com 2 perto do fundo.
    @Test func preflopTable() {
        func place(_ text: String) -> Double {
            PoquerCombos.preflop[PoquerCombos.masks.firstIndex(of: cards(text).reduce(0) { $0 | $1.bit })!]
        }
        #expect(place("A♠ A♥") > 0.99 && place("K♠ K♥") > 0.98 && place("7♠ 2♥") < 0.1)
        #expect(place("A♠ K♠") > place("A♠ K♥") && place("J♠ 10♠") > place("J♠ 4♥") && place("A♠ K♠") == place("A♦ K♦"))
    }

    @Test func powers() {
        for base in [0.0, 0.01, 0.2, 0.5, 0.99, 1] {
            for power in [0.0, 0.25, 1.0 / 3, 1, 1.4, 1.6, 2.2] {
                #expect(abs(PoquerMath.pow(base, power) - Foundation.pow(base, power)) < 1e-5)
            }
        }
    }

    /// Trocar as cartas que o lugar não vê não muda a decisão.
    @Test(arguments: ComputerLevel.allCases) func doesNotPeek(level: ComputerLevel) throws {
        var random = SeededGenerator(seed: 99)
        for seed in 0..<12 as Range<UInt64> {
            let start = try PoquerRules.newGame(options: .standard, seed: seed)
            try Arena.play(start, seed: seed, player: { _ in PoquerComputer(level: .casual) }) { state in
                let seat = PoquerRules.seatToMove(in: state)!
                let seen = PoquerRules.observation(of: state, for: seat), other = state.reimagined(for: seat.index, &random)
                #expect(other.isWhole && other.players[seat.index] == state.players[seat.index] && other != state)
                var first = SeededGenerator(seed: 3), second = first
                let computer = PoquerComputer(level: level)
                let real = try computer.chooseMove(from: seen, seat: seat, random: &first)
                #expect(try real == computer.chooseMove(
                    from: PoquerRules.observation(of: other, for: seat), seat: seat, random: &second))
            }
        }
    }

    @Test func theMasterIsQuick() throws {
        var slowest = Duration.zero
        for seed in 0..<10 as Range<UInt64> {
            let start = try PoquerRules.newGame(options: Options(players: 6), seed: seed)
            try Arena.play(start, seed: seed, player: { _ in PoquerComputer(level: .casual) }) { state in
                let seat = PoquerRules.seatToMove(in: state)!
                var random = SeededGenerator(seed: 1)
                let time = try ContinuousClock().measure {
                    _ = try PoquerComputer(level: .mestre).chooseMove(
                        from: PoquerRules.observation(of: state, for: seat), seat: seat, random: &random)
                }
                slowest = max(slowest, time)
            }
        }
        print("TEMPO \(slowest)")
        #expect(slowest < .seconds(2))
    }

    @Test func stopsWhenCancelled() async throws {
        let state = try PoquerRules.newGame(options: .standard, seed: 1)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            var random = SeededGenerator(seed: 1)
            let seat = PoquerRules.seatToMove(in: state)!
            return try PoquerComputer(level: .mestre).chooseMove(
                from: PoquerRules.observation(of: state, for: seat), seat: seat, random: &random)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
