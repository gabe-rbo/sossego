import BridgesRules
import Foundation
import SuiteCore
import Testing

private let allOptions = BridgesSize.allCases.flatMap { size in
    BridgesDifficulty.allCases.map { BridgesOptions(size: size, difficulty: $0) }
}

@Suite struct BridgesGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: BridgesOptions) throws {
        for seed in UInt64(0)..<10 {
            let state = try BridgesRules.newGame(options: options, seed: seed)
            let board = state.board
            #expect(board.size == GridSize(rows: options.size.rawValue, columns: options.size.rawValue))
            #expect(state == BridgesState(board: board), "a partida começa vazia")
            #expect(try BridgesRules.newGame(options: options, seed: seed) == state)
            #expect(board.links.allSatisfy { !$0.water.isEmpty }, "ilhas nunca encostam")

            let bridges = try #require(uniqueSolution(of: board))
            let solved = BridgesState(board: board, marks: bridges.map(BridgesMark.init))!
            #expect(BridgesRules.status(of: solved) == .finished(.solved))
            // A definição da dificuldade: este nível resolve e o anterior não.
            for difficulty in BridgesDifficulty.allCases {
                let outcome = BridgesSolver.deduce(from: state, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(bridges) : .stuck), "\(board.rows)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try BridgesRules.newGame(options: BridgesOptions(size: .small, difficulty: .hard), seed: 42).board
        #expect(board.rows == ["1...1.2", ".......", "2...3..", ".......", ".3..3.3", ".......", ".4..3.1"])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<40).map {
            try BridgesRules.newGame(options: BridgesOptions(size: .small, difficulty: .easy), seed: $0).board
        }
        #expect(Set(boards).count == 40)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try BridgesRules.newGame(options: BridgesOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `BRIDGES_SAMPLES=100 scripts/jogos rules Bridges generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["BRIDGES_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var steps: [BridgesTechnique: Int] = [:]
            var islands = 0
            let times = try (0..<samples).map { seed in
                var state: BridgesState?
                let time = try ContinuousClock().measure {
                    state = try BridgesRules.newGame(options: options, seed: 1000 + UInt64(seed))
                }
                islands += state!.board.islands.count
                for step in BridgesSolver.deduce(from: state!, upTo: .hard).steps { steps[step.technique, default: 0] += 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let used = BridgesTechnique.allCases.map { "\($0) \(steps[$0, default: 0] / samples)" }.joined(separator: ", ")
            print("Bridges \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms,",
                  "p95 \(percentile(0.95)) ms, máx \(percentile(1)) ms; \(islands / samples) ilhas; \(used)")
        }
    }
}
