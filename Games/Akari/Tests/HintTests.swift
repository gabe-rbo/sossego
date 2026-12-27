import AkariRules
import SuiteCore
import Testing

@Suite struct AkariHintTests {
    /// Segue as dicas até o fim e devolve quantas foram.
    private func follow(from start: AkariState, solution: Set<GridPoint>) throws -> [AkariHint] {
        var state = start
        var hints: [AkariHint] = []
        while !AkariRules.status(of: state).isFinished {
            let hint = try #require(AkariRules.hint(for: state))
            #expect(!hint.explanation.isEmpty)
            for change in hint.move.changes {
                switch change.mark {
                case .lamp: #expect(solution.contains(change.cell))
                case .cross: #expect(!solution.contains(change.cell))
                case .empty: #expect(hint.reason == .mistake)
                }
            }
            state = try #require(AkariRules.applying(hint.move, to: state))
            hints.append(hint)
            // Cada dica apaga um erro ou decide uma casa nova, e uma casa muda no máximo duas vezes.
            try #require(hints.count <= 2 * state.marks.count)
        }
        #expect(Set(state.lamps) == solution)
        #expect(AkariRules.hint(for: state) == nil)
        return hints
    }

    @Test(arguments: AkariSize.allCases, AkariDifficulty.allCases)
    func hintsLeadToTheSolution(size: AkariSize, difficulty: AkariDifficulty) throws {
        var random = SeededGenerator(seed: 7)
        for seed in UInt64(20)..<23 {
            let start = try AkariRules.newGame(options: AkariOptions(size: size, difficulty: difficulty), seed: seed)
            let solution = Set(try #require(uniqueSolution(of: start.board)))

            let hardest = try follow(from: start, solution: solution).compactMap { hint -> AkariDifficulty? in
                guard case .deduction(let technique) = hint.reason else {
                    Issue.record("Do tabuleiro vazio, toda dica é uma dedução: \(hint)")
                    return nil
                }
                return technique.difficulty
            }.max()
            #expect(hardest == difficulty)

            // Marcas ao acaso, certas e erradas.
            let white = random.shuffled(start.board.size.points.filter(start.board.isWhite))
            let messy = AkariState(board: start.board, lamps: Array(white[0..<6]), crosses: Array(white[6..<20]))
            let wrong = messy.board.size.points.count {
                messy[$0] == .lamp && !solution.contains($0) || messy[$0] == .cross && solution.contains($0)
            }
            let hints = try follow(from: messy, solution: solution)
            #expect(hints.prefix(wrong).allSatisfy { $0.reason == .mistake })
            #expect(hints.dropFirst(wrong).allSatisfy { if case .deduction = $0.reason { true } else { false } })
        }
    }

    @Test func pointsOutASingleWrongMark() throws {
        let start = try AkariRules.newGame(options: AkariOptions(size: .small, difficulty: .medium), seed: 5)
        let solution = Set(try #require(uniqueSolution(of: start.board)))
        for cell in start.board.size.points where start.board.isWhite(cell) {
            let state = solution.contains(cell)
                ? AkariState(board: start.board, crosses: [cell])
                : AkariState(board: start.board, lamps: [cell])
            let hint = try #require(AkariRules.hint(for: state))
            #expect(hint.reason == .mistake)
            #expect(hint.move == AkariMove(.empty, at: [cell]))
        }
    }

    /// Fora do gerador pode haver tabuleiros únicos que as técnicas não resolvem.
    @Test func worksOnAnyUniqueBoard() throws {
        var boards = RandomBoards(seed: 8)
        var unique = 0
        for _ in 0..<1500 {
            let board = boards.next(rows: 2...6, columns: 2...7, maxWhite: 26)
            if let lamps = uniqueSolution(of: board) {
                unique += 1
                _ = try follow(from: AkariState(board: board), solution: Set(lamps))
            } else {
                #expect(AkariRules.hint(for: AkariState(board: board)) == nil)
            }
        }
        #expect(unique > 100)
    }
}
