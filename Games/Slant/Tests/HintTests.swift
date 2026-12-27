import SlantRules
import SuiteCore
import Testing

@Suite struct SlantHintTests {
    /// Segue as dicas até o fim e as devolve.
    private func follow(from start: SlantState, solution: [SlantSlope]) throws -> [SlantHint] {
        var state = start
        var hints: [SlantHint] = []
        while !SlantRules.status(of: state).isFinished {
            let hint = try #require(SlantRules.hint(for: state))
            #expect(!hint.explanation.isEmpty)
            for change in hint.move.changes {
                #expect(change.slope == (hint.reason == .mistake ? nil : solution[state.board.size.index(change.cell)]))
            }
            state = try #require(SlantRules.applying(hint.move, to: state))
            hints.append(hint)
            // Cada dica apaga um erro ou preenche uma casa vazia, e uma casa muda no máximo duas vezes.
            try #require(hints.count <= 2 * state.slopes.count)
        }
        #expect(state.slopes == solution)
        #expect(SlantRules.hint(for: state) == nil)
        return hints
    }

    @Test(arguments: SlantSize.allCases, SlantDifficulty.allCases)
    func hintsLeadToTheSolution(size: SlantSize, difficulty: SlantDifficulty) throws {
        var random = SeededGenerator(seed: 7)
        for seed in UInt64(20)..<23 {
            let start = try SlantRules.newGame(options: SlantOptions(size: size, difficulty: difficulty), seed: seed)
            let solution = try #require(uniqueSolution(of: start.board))
            let hardest = try follow(from: start, solution: solution).compactMap { hint -> SlantDifficulty? in
                guard case .deduction(let technique) = hint.reason else {
                    Issue.record("Do tabuleiro vazio, toda dica é uma dedução: \(hint)")
                    return nil
                }
                return technique.difficulty
            }.max()
            #expect(hardest == difficulty)

            // Diagonais ao acaso, certas e erradas, inclusive com laços.
            let messy = SlantState(board: start.board, slopes: solution.map { _ in
                random.element(of: [nil, nil, .falling, .rising])!
            })!
            let wrong = zip(messy.slopes, solution).count { $0 != nil && $0 != $1 }
            let hints = try follow(from: messy, solution: solution)
            #expect(hints.prefix(wrong).allSatisfy { $0.reason == .mistake })
            #expect(hints.dropFirst(wrong).allSatisfy { if case .deduction = $0.reason { true } else { false } })
        }
    }

    /// Fora do gerador pode haver tabuleiros únicos que as técnicas não resolvem.
    @Test func worksOnAnyUniqueBoard() throws {
        var boards = RandomBoards(seed: 8)
        var unique = 0
        for _ in 0..<1500 {
            let (board, solutions) = boards.next()
            if solutions.count == 1 {
                unique += 1
                let slopes = (0..<board.size.count).map { BruteForce.slope(solutions[0], $0) }
                _ = try follow(from: SlantState(board: board), solution: slopes)
            } else {
                #expect(SlantRules.hint(for: SlantState(board: board)) == nil)
            }
        }
        #expect(unique > 100)
    }
}
