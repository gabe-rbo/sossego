import Foundation
import GalaxiesRules
import SuiteCore
import Testing

private let allOptions = GalaxiesSize.allCases.flatMap { size in
    GalaxiesDifficulty.allCases.map { GalaxiesOptions(size: size, difficulty: $0) }
}

@Suite struct GalaxiesGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: GalaxiesOptions) throws {
        for seed in UInt64(0)..<8 {
            let state = try GalaxiesRules.newGame(options: options, seed: seed)
            let board = state.board
            #expect(board.size == GridSize(rows: options.size.rawValue, columns: options.size.rawValue))
            #expect(state == GalaxiesState(board: board), "a partida começa só com as casas dos pontos")
            #expect(try GalaxiesRules.newGame(options: options, seed: seed) == state)

            #expect(state.owners.count { $0 == nil } * 5 >= board.size.count * 2, "começa quase pronta: \(board.rows)")
            #expect(GalaxiesSolver.deduce(from: state, upTo: options.difficulty).steps.count >= board.size.columns - 2)

            let owners = try #require(uniqueSolution(of: board))
            #expect(GalaxiesRules.status(of: GalaxiesState(board: board, owners: owners)!) == .finished(.solved))
            // A definição da dificuldade: este nível resolve e o anterior não.
            for difficulty in GalaxiesDifficulty.allCases {
                let outcome = GalaxiesSolver.deduce(from: state, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(owners) : .stuck), "\(board.rows)")
            }
        }
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<40).map {
            try GalaxiesRules.newGame(options: GalaxiesOptions(size: .small, difficulty: .easy), seed: $0).board
        }
        #expect(Set(boards).count == 40)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try GalaxiesRules.newGame(options: GalaxiesOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try GalaxiesRules.newGame(options: GalaxiesOptions(size: .small, difficulty: .hard), seed: 42).board
        #expect(board.rows == [
            "....o........", ".............", "........o....", ".............", ".......o...o.", "o..o.........",
            ".............", "......o......", ".............", ".............", ".......o..o.o", ".o..o........",
            "..........o..",
        ])
    }

    /// Distribuição dos tempos. `GALAXIES_SAMPLES=100 scripts/jogos rules Galaxies generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["GALAXIES_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var (dots, small) = (0, 0), free: [Int] = [], steps: [Int] = []
            let times = try (0..<samples).map { seed in
                var board: GalaxiesBoard?
                let time = try ContinuousClock().measure {
                    board = try GalaxiesRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                dots += board!.dots.count
                let start = GalaxiesState(board: board!)
                free.append(start.owners.count { $0 == nil })
                steps.append(GalaxiesSolver.deduce(from: start, upTo: options.difficulty).steps.count)
                small += Set(uniqueSolution(of: board!)!).count { g in uniqueSolution(of: board!)!.count { $0 == g } == 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            print("Galaxies \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms,",
                  "p95 \(percentile(0.95)) ms, máx \(percentile(1)) ms, pontos \(dots / samples), de uma casa \(small / samples)")
            func spread(_ values: [Int]) -> String {
                let sorted = values.sorted()
                return [0, 0.05, 0.25, 0.5, 1].map { "\(sorted[Int(Double(samples - 1) * $0)])" }.joined(separator: " ")
            }
            print("Galaxies \(options.size.title) \(options.difficulty.title): casas livres no começo \(spread(free)); passos \(spread(steps))",
                  "(mínimo, p5, p25, p50, máximo)")
        }
    }
}
