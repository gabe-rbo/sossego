import SudokuRules
import SuiteCore
import Testing

private let allOptions = SudokuSize.allCases.flatMap { size in
    SudokuDifficulty.allCases.flatMap { difficulty in
        [false, true].map { SudokuOptions(size: size, difficulty: difficulty, diagonals: $0) }
    }
}

@Suite struct SudokuGeneratorTests {
    @Test(arguments: allOptions)
    func puzzlesKeepTheirPromise(options: SudokuOptions) throws {
        let judge = ExactCover(side: options.size.rawValue, diagonals: options.diagonals)
        for seed in UInt64(0)..<8 {
            let state = try SudokuRules.newGame(options: options, seed: seed)
            #expect(try SudokuRules.newGame(options: options, seed: seed) == state)
            #expect(state.values == state.givens)
            #expect(state.side == options.size.rawValue && state.hasDiagonals == options.diagonals)
            let count = state.givens.count
            #expect((0..<count).allSatisfy { (state.givens[$0] == 0) == (state.givens[count - 1 - $0] == 0) },
                    "os números dados são simétricos")

            // Solução única, segundo um algoritmo que não divide código com o solucionador.
            let solutions = judge.solutions(of: state.givens, limit: 2)
            #expect(solutions.count == 1)

            // A definição do nível: ele resolve e o anterior deixa ao menos um sexto em aberto.
            var solved = SudokuCandidates(grid: state.grid, values: state.givens)
            solved.solve(upTo: options.difficulty)
            #expect(solved.values == solutions.first)
            if let previous = SudokuDifficulty(rawValue: options.difficulty.rawValue - 1) {
                var stuck = SudokuCandidates(grid: state.grid, values: state.givens)
                stuck.solve(upTo: previous)
                #expect(stuck.openCount * 6 >= count)
            }
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital, e aumente `rulesVersion`.
    @Test func seedIsStableForever() throws {
        let state = try SudokuRules.newGame(options: SudokuOptions(difficulty: .hard), seed: 42)
        #expect(state.givens.map(String.init).joined() == "400093001010008000003700006000070290040109070087030000700001800000400010800960002")
    }

    @Test func differentSeedsGiveDifferentPuzzles() throws {
        let puzzles = try (UInt64(0)..<20).map { try SudokuRules.newGame(options: .init(), seed: $0).givens }
        #expect(Set(puzzles).count == 20)
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try SudokuRules.newGame(options: SudokuOptions(difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
