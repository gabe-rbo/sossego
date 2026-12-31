@_spi(Tuning) import BuracoRules
import CardCore
import Foundation
import SuiteCore
import Testing

enum Arena {
    /// Diferença de pontos por rodada a favor de `strong`, jogando cada distribuição duas vezes com os
    /// lugares trocados.
    static func duel(
        _ strong: BuracoComputer, _ weak: BuracoComputer, options: Options, deals: Range<UInt64>
    ) async throws -> (mean: Double, error: Double) {
        // Quatro por vez: o torneio não pode tomar o computador inteiro.
        let lanes = 4
        let differences = try await withThrowingTaskGroup(of: [Double].self) { group in
            for lane in 0..<lanes {
                group.addTask {
                    try deals.filter { Int($0) % lanes == lane }.map { seed in
                        var sum = 0
                        for side in 0..<2 {
                            let state = try playHand(options: options, seed: seed) { $0 % 2 == side ? strong : weak }
                            sum += state.scores[side] - state.scores[1 - side]
                        }
                        return Double(sum) / 2
                    }
                }
            }
            return try await group.reduce(into: []) { $0 += $1 }
        }
        let count = Double(differences.count)
        let mean = differences.reduce(0, +) / count
        let variance = differences.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / (count - 1)
        return (mean, (variance / count).squareRoot())
    }

    static func playHand(
        options: Options, seed: UInt64, player: (Int) -> BuracoComputer, each: (State, Move) throws -> Void = { _, _ in }
    ) throws -> State {
        var state = try BuracoRules.newGame(options: options, seed: seed)
        var random = SeededGenerator(seed: seed &* 31 &+ 7)
        var moves = 0
        while state.phase != .over {
            let seat = BuracoRules.seatToMove(in: state)!
            let move = try player(seat.index).chooseMove(
                from: BuracoRules.observation(of: state, for: seat), seat: seat, random: &random)
            try each(state, move)
            state = try #require(BuracoRules.applying(move, to: state), "jogada ilegal: \(move)")
            moves += 1
            // No lixo aberto dá para trocar cartas para sempre; o computador não pode cair nisso.
            try #require(moves < 2_000)
        }
        return state
    }
}

/// Em série: cada duelo já usa quatro núcleos.
@Suite(.serialized) struct ComputerTests {
    /// Mesmas distribuições e lugares trocados: a diferença vem do nível, não das cartas.
    @Test(arguments: zip(ComputerLevel.allCases, ComputerLevel.allCases.dropFirst()))
    func eachLevelBeatsThePrevious(weak: ComputerLevel, strong: ComputerLevel) async throws {
        let result = try await Arena.duel(
            BuracoComputer(level: strong), BuracoComputer(level: weak),
            options: Options(target: .singleHand), deals: 0..<140)
        #expect(result.mean > result.error, "\(strong) x \(weak): \(result.mean) ± \(result.error)")
    }

    @Test(arguments: [Options.open, .stbl, .withoutJokers, Options(table: .pairs)])
    func theMasterBeatsTheBeginnerInTheOtherVariants(base: Options) async throws {
        var options = base
        options.target = .singleHand
        let result = try await Arena.duel(
            BuracoComputer(level: .mestre), BuracoComputer(level: .iniciante), options: options, deals: 0..<24)
        #expect(result.mean > 2 * result.error, "\(result.mean) ± \(result.error)")
    }

    /// Em todas as regras, joga rodadas inteiras só com jogadas aceitas e sem dar voltas para sempre.
    @Test(arguments: everyVariant) func finishesEveryVariant(options: Options) throws {
        for (index, level) in ComputerLevel.allCases.enumerated() {
            let end = try Arena.playHand(options: options, seed: UInt64(index)) { _ in BuracoComputer(level: level) }
            #expect(end.phase == .over)
        }
    }

    /// Trocar tudo o que o lugar não vê (monte, mortos, mãos dos adversários e do parceiro) não muda a jogada.
    @Test(arguments: [Options.closed, .open, .withoutJokers, Options(table: .pairs)])
    func doesNotPeek(options: Options) throws {
        var random = SeededGenerator(seed: 99)
        var compared = 0
        _ = try Arena.playHand(options: options, seed: 5, player: { _ in BuracoComputer(level: .casual) }) { state, _ in
            let seat = BuracoRules.seatToMove(in: state)!
            let seen = BuracoRules.observation(of: state, for: seat)
            let other = State(imagining: seen, random: &random)
            guard other.hands != state.hands || other.stock != state.stock else { return }
            var first = SeededGenerator(seed: 3), second = first
            let computer = BuracoComputer(level: .mestre)
            let real = try computer.chooseMove(from: seen, seat: seat, random: &first)
            let swapped = try computer.chooseMove(
                from: BuracoRules.observation(of: other, for: seat), seat: seat, random: &second)
            #expect(real == swapped)
            compared += 1
        }
        #expect(compared > 20)
    }

    @Test func stopsWhenCancelled() async throws {
        let state = try BuracoRules.newGame(options: .closed, seed: 1)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            var random = SeededGenerator(seed: 1)
            return try BuracoComputer(level: .mestre).chooseMove(
                from: BuracoRules.observation(of: state, for: Seat(state.turn)), seat: Seat(state.turn), random: &random)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
