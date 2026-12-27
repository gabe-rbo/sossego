import CardCore
import Foundation
import SuiteCore
import Testing
@testable @_spi(Tuning) import CopasRules

enum Arena {
    /// Pontos que `strong` faz a menos que a média dos três `weak`. As mesmas quatro rodadas (uma de cada
    /// troca) são jogadas quatro vezes, com o forte em cada lugar, para a sorte das cartas se cancelar.
    static func advantage(
        _ strong: CopasComputer, _ weak: CopasComputer, options: Options = .standard, deals: Int
    ) async throws -> (points: Double, error: Double) {
        let lanes = 4
        let results = try await withThrowingTaskGroup(of: [Double].self) { group in
            for lane in 0..<lanes {
                group.addTask {
                    try stride(from: lane, to: deals, by: lanes).map { seed in
                        var total = 0.0
                        for place in 0..<4 {
                            var state = try CopasRules.newGame(options: options, seed: UInt64(seed))
                            // Cada semente usa um tipo de troca; todas aparecem por igual.
                            state.handNumber = seed / lanes % 4 + 1
                            state.deal()
                            try play(&state, seed: UInt64(seed)) { $0 == place ? strong : weak }
                            let points = state.results[0].points
                            total += Double(points.reduce(0, +) - points[place]) / 3 - Double(points[place])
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

    /// Joga até o fim da rodada.
    static func play(
        _ state: inout State, seed: UInt64, player: (Int) -> CopasComputer, each: (State) throws -> Void = { _ in }
    ) throws {
        var random = SeededGenerator(seed: seed &* 31 &+ 7)
        while state.phase != .over {
            try each(state)
            let seat = CopasRules.seatToMove(in: state)!
            let move = try player(seat.index).chooseMove(
                from: CopasRules.observation(of: state, for: seat), seat: seat, random: &random)
            state = try #require(state.after(move), "jogada ilegal: \(move)")
        }
    }
}

/// Em série: cada comparação já usa quatro núcleos.
@Suite(.serialized) struct ComputerTests {
    @Test(arguments: zip(ComputerLevel.allCases, ComputerLevel.allCases.dropFirst()))
    func eachLevelBeatsThePrevious(weak: ComputerLevel, strong: ComputerLevel) async throws {
        let result = try await Arena.advantage(CopasComputer(level: strong), CopasComputer(level: weak), deals: 800)
        print("ESCALA \(strong) x \(weak): \(result.points) ± \(result.error)")
        #expect(result.points > 2 * result.error, "\(strong) x \(weak): \(result.points) ± \(result.error)")
    }

    @Test func theMasterWinsWithTheJackToo() async throws {
        let options = Options(jackOfDiamonds: true)
        let result = try await Arena.advantage(
            CopasComputer(level: .mestre), CopasComputer(level: .casual), options: options, deals: 80)
        print("VALETE \(result.points) ± \(result.error)")
        #expect(result.points > 2 * result.error, "\(result.points) ± \(result.error)")
    }

    @Test(arguments: everyVariant) func finishesEveryVariant(options: Options) throws {
        for (index, level) in ComputerLevel.allCases.enumerated() {
            var state = try CopasRules.newGame(options: options, seed: UInt64(index))
            try Arena.play(&state, seed: 1) { _ in CopasComputer(level: level) }
            #expect(state.phase == .over)
        }
    }

    /// Trocar tudo o que o lugar não vê não muda a decisão, nem na troca nem no jogo.
    @Test(arguments: ComputerLevel.allCases) func doesNotPeek(level: ComputerLevel) throws {
        var random = SeededGenerator(seed: 99)
        var changed: [CopasRules.Phase: Int] = [:]
        for seed in 0..<4 as Range<UInt64> {
            var state = try CopasRules.newGame(options: .standard, seed: seed)
            try Arena.play(&state, seed: seed, player: { _ in CopasComputer(level: .casual) }) { state in
                let seat = CopasRules.seatToMove(in: state)!
                let seen = CopasRules.observation(of: state, for: seat)
                let other = state.disguised(for: seat.index, random: &random)
                #expect(CopasRules.observation(of: other, for: seat) == seen)
                var first = SeededGenerator(seed: 3), second = first
                let computer = CopasComputer(level: level)
                let real = try computer.chooseMove(from: seen, seat: seat, random: &first)
                let swapped = try computer.chooseMove(
                    from: CopasRules.observation(of: other, for: seat), seat: seat, random: &second)
                #expect(real == swapped)
                if other.hands != state.hands { changed[state.phase, default: 0] += 1 }
            }
        }
        #expect(changed[.pass, default: 0] > 0 && changed[.play, default: 0] > 100, "\(changed)")
    }

    /// Lembrando, as mãos imaginadas respeitam os naipes que faltam e as cartas que passei.
    @Test func imaginesOnlyPossibleHands() throws {
        var random = SeededGenerator(seed: 5)
        for seed in 0..<20 as Range<UInt64> {
            var state = try CopasRules.newGame(options: .standard, seed: seed)
            try Arena.play(&state, seed: seed, player: { _ in CopasComputer(level: .casual) }) { state in
                guard state.phase == .play else { return }
                let seat = state.turn
                let table = CopasTable(CopasRules.observation(of: state, for: Seat(seat)))
                var engine = table.engine
                table.fill(&engine, remembering: true, random: &random)
                #expect((0..<4).allSatisfy { engine.hands[$0].nonzeroBitCount == state.hands[$0].count })
                #expect((0..<4).reduce(0 as UInt64) { $0 ^ engine.hands[$1] } == CopasEngine.mask(state.hands.flatMap { $0 }))
                let receiver = (seat + state.passOffset) % 4
                let kept = CopasEngine.mask(state.passed[seat]!.filter(state.hands[receiver].contains))
                #expect(engine.hands[receiver] & kept == kept)
                for trick in state.tricks {
                    guard let lead = trick.plays.first?.card.suit else { continue }
                    for play in trick.plays where play.seat != seat && play.card.suit != lead {
                        #expect(engine.hands[play.seat] & CopasEngine.suitMask(lead.rawValue) == 0)
                    }
                }
            }
        }
    }

    @Test func stopsWhenCancelled() async throws {
        let state = try CopasRules.newGame(options: .standard, seed: 1)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            var random = SeededGenerator(seed: 1)
            return try CopasComputer(level: .mestre).chooseMove(
                from: CopasRules.observation(of: state, for: Seat(0)), seat: Seat(0), random: &random)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
