import Foundation
import PearlRules
import SuiteCore
import Testing

private let allOptions = PearlSize.allCases.flatMap { size in
    PearlDifficulty.allCases.map { PearlOptions(size: size, difficulty: $0) }
}

@Suite struct PearlGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: PearlOptions) throws {
        for seed in UInt64(0)..<6 {
            let state = try PearlRules.newGame(options: options, seed: seed)
            let board = state.board
            #expect(board.size == GridSize(rows: options.size.rawValue, columns: options.size.rawValue))
            #expect(state == PearlState(board: board), "a partida começa vazia")
            #expect(try PearlRules.newGame(options: options, seed: seed) == state)

            let lines = try #require(uniqueSolution(of: board))
            #expect(PearlRules.status(of: solvedState(board, lines)) == .finished(.solved))
            // Outro algoritmo, que não divide código com o solucionador, também conta uma solução só.
            if options.size == .small { #expect(WalkCounter.count(board) == 1, "\(board.rows)") }
            // A definição da dificuldade: este nível resolve e o anterior não.
            for difficulty in PearlDifficulty.allCases {
                let outcome = PearlSolver.deduce(from: state, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(lines) : .stuck), "\(board.rows)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try PearlRules.newGame(options: PearlOptions(size: .small, difficulty: .hard), seed: 42).board
        #expect(board.rows == ["......", ".*.o..", "..*...", "....o.", "...o..", "*....."])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<40).map {
            try PearlRules.newGame(options: PearlOptions(size: .small, difficulty: .easy), seed: $0).board
        }
        #expect(Set(boards).count == 40)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try PearlRules.newGame(options: PearlOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `PEARL_SAMPLES=100 scripts/jogos rules Pearl generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["PEARL_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var pearls = 0
            var steps: [PearlTechnique: Int] = [:]
            let times = try (0..<samples).map { seed in
                var state: PearlState?
                let time = try ContinuousClock().measure {
                    state = try PearlRules.newGame(options: options, seed: 1000 + UInt64(seed))
                }
                pearls += state!.board.pearls.count { $0 != nil }
                for step in PearlSolver.deduce(from: state!, upTo: .hard).steps { steps[step.technique, default: 0] += 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let used = PearlTechnique.allCases.map { "\($0) \(steps[$0, default: 0] / samples)" }.joined(separator: ", ")
            print("Pearl \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms,",
                  "p95 \(percentile(0.95)) ms, máx \(percentile(1)) ms; \(pearls / samples) pérolas; \(used)")
        }
    }
}
