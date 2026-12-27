import Foundation
import LoopRules
import SuiteCore
import Testing

private let allOptions = LoopSize.allCases.flatMap { size in
    LoopDifficulty.allCases.map { LoopOptions(size: size, difficulty: $0) }
}

@Suite struct LoopGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: LoopOptions) throws {
        for seed in UInt64(0)..<6 {
            let state = try LoopRules.newGame(options: options, seed: seed)
            let board = state.board
            #expect(board.size == GridSize(rows: options.size.rawValue, columns: options.size.rawValue))
            #expect(state == LoopState(board: board), "a partida começa vazia")
            #expect(try LoopRules.newGame(options: options, seed: seed) == state)

            let lines = try #require(uniqueSolution(of: board))
            #expect(LoopRules.status(of: solvedState(board, lines)) == .finished(.solved))
            // Outro algoritmo, que não divide código com o solucionador, também conta uma solução só.
            if options.size == .small || options.size == .medium && seed < 2 { #expect(SweepCounter.count(board) == 1, "\(board.rows)") }
            // A definição da dificuldade: este nível resolve e o anterior não.
            for difficulty in LoopDifficulty.allCases {
                let outcome = LoopSolver.deduce(from: state, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(lines) : .stuck), "\(board.rows)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try LoopRules.newGame(options: LoopOptions(size: .small, difficulty: .hard), seed: 42).board
        #expect(board.rows == [".2.....", "....200", "2.12..1", "12.3...", "...1.1.", "1....20", "..3.2.."])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<40).map {
            try LoopRules.newGame(options: LoopOptions(size: .small, difficulty: .easy), seed: $0).board
        }
        #expect(Set(boards).count == 40)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try LoopRules.newGame(options: LoopOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `LOOP_SAMPLES=100 scripts/jogos rules Loop generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["LOOP_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var clues = 0
            var steps: [LoopTechnique: Int] = [:]
            let times = try (0..<samples).map { seed in
                var state: LoopState?
                let time = try ContinuousClock().measure {
                    state = try LoopRules.newGame(options: options, seed: 1000 + UInt64(seed))
                }
                clues += state!.board.clues.count { $0 != nil }
                for step in LoopSolver.deduce(from: state!, upTo: .hard).steps { steps[step.technique, default: 0] += 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let used = LoopTechnique.allCases.map { "\($0) \(steps[$0, default: 0] / samples)" }.joined(separator: ", ")
            print("Loop \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms,",
                  "p95 \(percentile(0.95)) ms, máx \(percentile(1)) ms; \(clues / samples) números; \(used)")
        }
    }
}
