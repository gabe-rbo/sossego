import Foundation
import SlantRules
import SuiteCore
import Testing

private let allOptions = SlantSize.allCases.flatMap { size in
    SlantDifficulty.allCases.map { SlantOptions(size: size, difficulty: $0) }
}

@Suite struct SlantGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: SlantOptions) throws {
        for seed in UInt64(0)..<6 {
            let state = try SlantRules.newGame(options: options, seed: seed)
            let board = state.board
            #expect(board.size == GridSize(rows: options.size.rawValue, columns: options.size.rawValue))
            #expect(state == SlantState(board: board), "a partida começa vazia")
            #expect(try SlantRules.newGame(options: options, seed: seed) == state)

            let slopes = try #require(uniqueSolution(of: board))
            #expect(SlantRules.status(of: SlantState(board: board, slopes: slopes)!) == .finished(.solved))
            // A definição da dificuldade: este nível resolve e o anterior não.
            for difficulty in SlantDifficulty.allCases {
                let outcome = SlantSolver.deduce(from: state, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(slopes) : .stuck), "\(board.rows)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try SlantRules.newGame(options: SlantOptions(size: .small, difficulty: .hard), seed: 42).board
        #expect(board.rows == ["..1....", "22...12", ".31.1.1", "..22.1.", "1.2...1", "....1..", ".2.110."])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<40).map {
            try SlantRules.newGame(options: SlantOptions(size: .small, difficulty: .easy), seed: $0).board
        }
        #expect(Set(boards).count == 40)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try SlantRules.newGame(options: SlantOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `SLANT_SAMPLES=100 scripts/jogos rules Slant generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["SLANT_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var clues = 0
            let times = try (0..<samples).map { seed in
                var board: SlantBoard?
                let time = try ContinuousClock().measure {
                    board = try SlantRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                clues += board!.clues.count { $0 != nil }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            print("Slant \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms,",
                  "p95 \(percentile(0.95)) ms, máx \(percentile(1)) ms, números \(clues / samples)")
        }
    }
}
