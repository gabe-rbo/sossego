@_spi(Tuning) import BuracoRules
import CardCore
import Foundation
import SuiteCore
import Testing

struct Arena {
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

@Suite struct Report {
    @Test(arguments: 0..<3) func levels(variant: Int) async throws {
        let (name, base) = [("fechado", Options.closed), ("aberto", .open), ("duplas", Options(table: .pairs))][variant]
        do {
            var options = base
            options.target = .singleHand
            for (weak, strong) in zip(ComputerLevel.allCases, ComputerLevel.allCases.dropFirst()) {
                let clock = ContinuousClock.now
                let result = try await Arena.duel(BuracoComputer(level: strong), BuracoComputer(level: weak), options: options, deals: 0..<80)
                print("REPORT", name, strong.name, "x", weak.name, Int(result.mean), "±", Int(result.error), ContinuousClock.now - clock)
            }
        }
    }

    @Test func style() throws {
        for level in ComputerLevel.allCases {
            var turns = 0, outs = 0, scores = 0, clean = 0, dirty = 0
            var slowest = Duration.zero
            for seed in 100..<130 as Range<UInt64> {
                var last = ContinuousClock.now
                let end = try Arena.playHand(options: Options(target: .singleHand), seed: seed, player: { _ in BuracoComputer(level: level) }) { _, move in
                    slowest = max(slowest, ContinuousClock.now - last); last = .now
                    if case .discard = move { turns += 1 }
                }
                if end.results[0].wentOut != nil { outs += 1 }
                scores += end.scores[0] + end.scores[1]
                for meld in end.melds.flatMap({ $0 }) where meld.isCanastra { if meld.isClean { clean += 1 } else { dirty += 1 } }
            }
            print("REPORT", level.name, "vezes", turns / 30, "batidas", outs, "de 30, média", scores / 60, "limpas", clean, "sujas", dirty, "pior jogada", slowest)
        }
    }
}
