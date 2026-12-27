import Foundation
import NetRules
import SuiteCore
import Testing

private let allOptions = NetSize.allCases.flatMap { size in
    NetDifficulty.allCases.map { NetOptions(size: size, difficulty: $0) }
}

@Suite struct NetGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: NetOptions) throws {
        for seed in UInt64(0)..<8 {
            let state = try NetRules.newGame(options: options, seed: seed)
            let board = state.board
            #expect(board.size == GridSize(rows: options.size.rawValue, columns: options.size.rawValue))
            #expect(!state.locks.contains(true))
            #expect(NetRules.status(of: state) == .playing)
            #expect(try NetRules.newGame(options: options, seed: seed) == state)
            #expect(board.kinds.allSatisfy { $0.armCount < 4 }, "uma cruz não gira, então não seria jogo")

            let solution = try #require(uniqueSolution(of: board))
            #expect(NetRules.status(of: NetState(size: board.size, pieces: solution)!) == .finished(.solved))
            // A definição da dificuldade: este nível resolve e o anterior não.
            for difficulty in NetDifficulty.allCases {
                let outcome = NetSolver.deduce(board, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(solution) : .stuck), "\(state.rows)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let state = try NetRules.newGame(options: NetOptions(size: .small, difficulty: .hard), seed: 42)
        #expect(state.rows == ["26146", "cdde9", "931e9", "875e8", "4d291"])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<40).map {
            try NetRules.newGame(options: NetOptions(size: .small, difficulty: .easy), seed: $0).board
        }
        #expect(Set(boards).count == 40)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try NetRules.newGame(options: NetOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `NET_SAMPLES=100 scripts/jogos rules Net generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["NET_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var steps: [NetTechnique: Int] = [:]
            let times = try (0..<samples).map { seed in
                var state: NetState?
                let time = try ContinuousClock().measure {
                    state = try NetRules.newGame(options: options, seed: 1000 + UInt64(seed))
                }
                for step in NetSolver.deduce(state!.board, upTo: .hard).steps { steps[step.technique, default: 0] += 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            let used = NetTechnique.allCases.map { "\($0) \(steps[$0, default: 0] / samples)" }.joined(separator: ", ")
            print("Net \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms,",
                  "p95 \(percentile(0.95)) ms, máx \(percentile(1)) ms; \(used)")
        }
    }
}
