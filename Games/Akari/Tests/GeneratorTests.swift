import AkariRules
import Foundation
import SuiteCore
import Testing

private let allOptions = AkariSize.allCases.flatMap { size in
    AkariDifficulty.allCases.map { AkariOptions(size: size, difficulty: $0) }
}

@Suite(.serialized) struct AkariGeneratorTests {
    @Test(arguments: allOptions)
    func boardsKeepTheirPromise(options: AkariOptions) throws {
        for seed in UInt64(0)..<6 {
            let state = try AkariRules.newGame(options: options, seed: seed)
            let board = state.board
            #expect(board.size == GridSize(rows: options.size.rawValue, columns: options.size.rawValue))
            #expect(state == AkariState(board: board), "a partida começa sem marcas")
            #expect(try AkariRules.newGame(options: options, seed: seed) == state)

            let lamps = try #require(uniqueSolution(of: board))
            #expect(AkariRules.status(of: AkariState(board: board, lamps: lamps)) == .finished(.solved))
            if board.cells.count <= 64 {
                let brute = BruteForce(board)
                #expect(brute.solutions(limit: 2) == [brute.mask(lamps)], "\(board.rows)")
            }

            // A definição da dificuldade: este nível resolve e o anterior não.
            for difficulty in AkariDifficulty.allCases {
                let outcome = AkariSolver.deduce(from: state, upTo: difficulty).outcome
                #expect(outcome == (difficulty >= options.difficulty ? .solved(lamps: lamps) : .stuck), "\(board.rows)")
            }
        }
    }

    @Test(arguments: allOptions)
    func layoutsAreTidy(options: AkariOptions) throws {
        for seed in UInt64(100)..<120 {
            let board = try AkariRules.newGame(options: options, seed: seed).board
            let n = board.size.rows
            let black = board.size.points.filter { !board.isWhite($0) }
            func isInvariant(_ transform: (GridPoint) -> GridPoint) -> Bool { Set(black.map(transform)) == Set(black) }
            #expect(
                isInvariant { GridPoint(n - 1 - $0.row, n - 1 - $0.column) }
                    || isInvariant { GridPoint($0.row, n - 1 - $0.column) },
                "sem simetria: \(board.rows)")
            // De 18% a 26% de pretas, mais o que faltar para fechar o último grupo simétrico de até 4.
            #expect((n * n * 18 / 100 ... n * n * 26 / 100 + 3).contains(black.count))
            for p in black {
                let block = [p, p.moved(.right), p.moved(.down), p.moved(.down).moved(.right)]
                #expect(!block.allSatisfy(black.contains), "bloco de 2 × 2: \(board.rows)")
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital.
    @Test func seedIsStableForever() throws {
        let board = try AkariRules.newGame(options: AkariOptions(size: .small, difficulty: .hard), seed: 42).board
        #expect(board.rows == ["#...1.#", ".......", "....1..", ".1.1.2.", "..#....", ".......", "2.1...0"])
    }

    @Test func differentSeedsGiveDifferentBoards() throws {
        let boards = try (UInt64(0)..<40).map {
            try AkariRules.newGame(options: AkariOptions(size: .small, difficulty: .easy), seed: $0).board
        }
        #expect(Set(boards).count == 40)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try AkariRules.newGame(options: AkariOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    /// Distribuição dos tempos. `AKARI_SAMPLES=200 scripts/jogos rules Akari generationTimes`
    @Test func generationTimes() throws {
        let samples = ProcessInfo.processInfo.environment["AKARI_SAMPLES"].flatMap(Int.init) ?? 5
        for options in allOptions {
            var board: AkariBoard?
            var clues = 0, blacks = 0
            let times = try (0..<samples).map { seed in
                let time = try ContinuousClock().measure {
                    board = try AkariRules.newGame(options: options, seed: 1000 + UInt64(seed)).board
                }
                for case .black(let clue) in board!.cells { blacks += 1; clues += clue == nil ? 0 : 1 }
                return time / .milliseconds(1)
            }.sorted()
            func percentile(_ p: Double) -> String { String(format: "%.1f", times[Int(Double(samples - 1) * p)]) }
            print("Akari \(options.size.title) \(options.difficulty.title): p50 \(percentile(0.5)) ms,",
                  "p95 \(percentile(0.95)) ms, máx \(percentile(1)) ms, pretas \(blacks / samples), pistas \(clues / samples)")
        }
    }
}
