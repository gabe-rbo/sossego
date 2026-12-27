import SudokuRules
import SuiteCore
import Testing

@Suite struct SudokuSolverTests {
    /// O número de grades 4 × 4 completas é conhecido.
    @Test func countsAllSmallGrids() {
        let empty = Array(repeating: 0, count: 16)
        #expect(SudokuSearch.count(grid: .shared(side: 4, diagonals: false), values: empty, limit: 1000) == 288)
        #expect(ExactCover(side: 4, diagonals: false).solutions(of: empty, limit: 1000).count == 288)
    }

    /// Em enunciados ao acaso, com zero, uma ou várias soluções, a busca concorda com o juiz.
    @Test func searchAgreesWithTheJudge() throws {
        var random = SeededGenerator(seed: 1)
        var classes = [0, 0, 0]
        for diagonals in [false, true] {
            let grid = SudokuGrid.shared(side: 6, diagonals: diagonals)
            let judge = ExactCover(side: 6, diagonals: diagonals)
            let base = try SudokuRules.newGame(options: .init(size: .six, diagonals: diagonals), seed: 3)
            let full = judge.solutions(of: base.givens, limit: 1)[0]
            for _ in 0..<600 {
                var values = full.map { random.chance(2, in: 5) ? $0 : 0 }
                // Um número trocado ao acaso torna parte dos enunciados impossível.
                if random.chance(1, in: 4) { values[random.int(below: 36)] = 1 + random.int(below: 6) }
                let expected = judge.solutions(of: values, limit: 2)
                classes[expected.count] += 1
                switch SudokuSearch.solutions(grid: grid, values: values, nodeBudget: .max) {
                case .impossible: #expect(expected.isEmpty)
                case .unique(let solution): #expect(expected == [solution])
                case .multiple: #expect(expected.count == 2)
                case .unproven: Issue.record("Sem limite de nós, sempre há prova.")
                }
            }
        }
        #expect(classes.allSatisfy { $0 > 100 }, "\(classes)")
    }

    @Test func aSmallBudgetNeverProvesAnything() throws {
        let state = try SudokuRules.newGame(options: .init(difficulty: .hard), seed: 2)
        #expect(SudokuSearch.solutions(grid: state.grid, values: state.givens, nodeBudget: 0) == .unproven)
    }

    /// Cada passo de cada técnica vale em todas as soluções, inclusive quando há várias.
    @Test func everyStepHoldsInEverySolution() {
        var random = SeededGenerator(seed: 4)
        var used: [SudokuTechnique: Int] = [:]
        for (side, diagonals, boards) in [(6, false, 300), (6, true, 300), (9, false, 500), (9, true, 250)] {
            let grid = SudokuGrid.shared(side: side, diagonals: diagonals)
            let judge = ExactCover(side: side, diagonals: diagonals)
            var full = judge.solutions(of: Array(repeating: 0, count: side * side), limit: 1)[0]
            for _ in 0..<boards {
                // Troca os números entre si para variar a grade, e apaga casas ao acaso.
                let names = random.shuffled(Array(1...side))
                full = full.map { names[$0 - 1] }
                let kept = side == 9 ? 22 + random.int(below: 12) : 7 + random.int(below: 8)
                var values = Array(repeating: 0, count: side * side)
                for i in random.shuffled(0..<side * side).prefix(kept) { values[i] = full[i] }
                let solutions = judge.solutions(of: values, limit: 60)
                // Só com a lista completa de soluções a conferência vale.
                guard solutions.count < 60 else { continue }

                var candidates = SudokuCandidates(grid: grid, values: values)
                while !candidates.isSolved, !candidates.isBroken, let step = candidates.nextStep(upTo: .hard) {
                    used[step.technique, default: 0] += 1
                    if let (cell, digit) = step.placement {
                        #expect(solutions.allSatisfy { $0[cell] == digit }, "\(step)")
                    }
                    for elimination in step.eliminations {
                        for digit in elimination.digits.digits {
                            #expect(solutions.allSatisfy { $0[elimination.cell] != digit }, "\(step)")
                        }
                    }
                    candidates.apply(step)
                }
            }
        }
        print("Sudoku, passos conferidos:", used.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" })
        for technique in SudokuTechnique.allCases { #expect(used[technique, default: 0] > 0, "\(technique) nunca testada") }
    }
}
