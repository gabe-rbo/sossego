import CardCore
import Foundation
import SuiteCore
import Testing
@testable @_spi(Tuning) import CachetaRules

enum Arena {
    /// Fração das rodadas que `strong` ganha contra três `weak`, menos o quarto que a sorte daria. A mesma
    /// distribuição é jogada quatro vezes, com o forte em cada lugar.
    static func advantage(
        _ strong: CachetaComputer, _ weak: CachetaComputer, options: Options = .standard, deals: Int
    ) async throws -> (rate: Double, error: Double) {
        let lanes = 4
        let results = try await withThrowingTaskGroup(of: [Double].self) { group in
            for lane in 0..<lanes {
                group.addTask {
                    try stride(from: lane, to: deals, by: lanes).map { seed in
                        var total = 0.0
                        for place in 0..<4 {
                            let end = try play(options: options, seed: UInt64(seed)) { $0 == place ? strong : weak }
                            if let winner = end.result!.winner { total += winner == place ? 0.75 : -0.25 }
                        }
                        return total / 4
                    }
                }
            }
            return try await group.reduce(into: []) { $0 += $1 }
        }
        let mean = results.reduce(0, +) / Double(results.count)
        let variance = results.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(results.count - 1)
        return (mean, (variance / Double(results.count)).squareRoot())
    }

    /// Joga uma rodada.
    @discardableResult static func play(
        options: Options, seed: UInt64, player: (Int) -> CachetaComputer, each: (State) throws -> Void = { _ in }
    ) throws -> State {
        var state = try CachetaRules.newGame(options: options, seed: seed)
        var random = SeededGenerator(seed: seed &* 31 &+ 7)
        while state.phase != .over {
            try each(state)
            let seat = CachetaRules.seatToMove(in: state)!
            let move = try player(seat.index).chooseMove(
                from: CachetaRules.observation(of: state, for: seat), seat: seat, random: &random)
            state = try #require(state.after(move), "jogada ilegal: \(move)")
        }
        return state
    }
}

/// Em série: cada comparação já usa quatro núcleos.
@Suite(.serialized) struct ComputerTests {
    @Test(arguments: zip(ComputerLevel.allCases, ComputerLevel.allCases.dropFirst()))
    func eachLevelBeatsThePrevious(weak: ComputerLevel, strong: ComputerLevel) async throws {
        let result = try await Arena.advantage(CachetaComputer(level: strong), CachetaComputer(level: weak), deals: 500)
        print("ESCALA \(strong) x \(weak): \(result.rate) ± \(result.error)")
        #expect(result.rate > 2 * result.error, "\(strong) x \(weak): \(result.rate) ± \(result.error)")
    }

    @Test(arguments: everyVariant) func finishesEveryVariant(options: Options) throws {
        for (index, level) in ComputerLevel.allCases.enumerated() {
            #expect(try Arena.play(options: options, seed: UInt64(index)) { _ in CachetaComputer(level: level) }.phase == .over)
        }
    }

    /// Trocar tudo o que o lugar não vê não muda a decisão.
    @Test(arguments: ComputerLevel.allCases) func doesNotPeek(level: ComputerLevel) throws {
        var random = SeededGenerator(seed: 99)
        var changed = 0
        for seed in 0..<3 as Range<UInt64> {
            try Arena.play(options: .standard, seed: seed, player: { _ in CachetaComputer(level: .casual) }) { state in
                let seat = CachetaRules.seatToMove(in: state)!
                let seen = CachetaRules.observation(of: state, for: seat)
                var other = state
                // Todos viram o que saiu do lixo; o resto das outras mãos e o monte se misturam.
                var hidden = state.stock
                for index in 0..<state.seatCount where index != seat.index {
                    hidden += state.hands[index].filter { !state.pickups[index].contains($0) }
                }
                random.shuffle(&hidden)
                for index in 0..<state.seatCount where index != seat.index {
                    let missing = state.hands[index].count - state.pickups[index].count
                    other.hands[index] = state.pickups[index] + hidden.prefix(missing)
                    hidden.removeFirst(missing)
                }
                other.stock = hidden
                #expect(CachetaRules.observation(of: other, for: seat) == seen)
                var first = SeededGenerator(seed: 3), second = first
                let computer = CachetaComputer(level: level)
                let real = try computer.chooseMove(from: seen, seat: seat, random: &first)
                #expect(try real == computer.chooseMove(
                    from: CachetaRules.observation(of: other, for: seat), seat: seat, random: &second))
                if other.hands != state.hands { changed += 1 }
            }
        }
        #expect(changed > 30, "\(changed)")
    }

    /// Uma decisão do mestre cabe folgada na pausa entre as jogadas.
    @Test func theMasterIsQuick() throws {
        var slowest = Duration.zero
        for seed in 0..<3 as Range<UInt64> {
            try Arena.play(options: .standard, seed: seed, player: { _ in CachetaComputer(level: .casual) }) { state in
                let seat = CachetaRules.seatToMove(in: state)!
                var random = SeededGenerator(seed: 1)
                let time = try ContinuousClock().measure {
                    _ = try CachetaComputer(level: .mestre).chooseMove(
                        from: CachetaRules.observation(of: state, for: seat), seat: seat, random: &random)
                }
                slowest = max(slowest, time)
            }
        }
        print("TEMPO \(slowest)")
        #expect(slowest < .seconds(3))
    }

    @Test func stopsWhenCancelled() async throws {
        let state = try CachetaRules.newGame(options: .standard, seed: 1)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            var random = SeededGenerator(seed: 1)
            let seat = CachetaRules.seatToMove(in: state)!
            return try CachetaComputer(level: .mestre).chooseMove(
                from: CachetaRules.observation(of: state, for: seat), seat: seat, random: &random)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
