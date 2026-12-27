import NetRules
import SuiteCore
import Testing

@Suite struct NetHintTests {
    /// Segue as dicas até o fim e as devolve.
    private func follow(from start: NetState, solution: [NetPiece]) throws -> [NetHint] {
        var state = start
        var hints: [NetHint] = []
        while !NetRules.status(of: state).isFinished {
            let hint = try #require(NetRules.hint(for: state))
            #expect(!hint.explanation.isEmpty)
            #expect(hint.target == solution[state.board.size.index(hint.cell)])
            #expect(state[hint.cell] != hint.target, "a dica sempre aponta uma peça fora do lugar")
            let wasLocked = state.isLocked(hint.cell)
            state = try #require(NetRules.applying(hint.move, to: state))
            #expect(!state.isLocked(hint.cell))
            #expect(wasLocked || state[hint.cell] == hint.target)
            hints.append(hint)
            try #require(hints.count <= 2 * state.pieces.count)
        }
        #expect(state.pieces == solution)
        #expect(NetRules.hint(for: state) == nil)
        return hints
    }

    @Test(arguments: NetSize.allCases, NetDifficulty.allCases)
    func hintsLeadToTheSolution(size: NetSize, difficulty: NetDifficulty) throws {
        var random = SeededGenerator(seed: 7)
        for seed in UInt64(20)..<23 {
            var state = try NetRules.newGame(options: NetOptions(size: size, difficulty: difficulty), seed: seed)
            let solution = try #require(uniqueSolution(of: state.board))
            for cell in state.board.size.points where random.chance(1, in: 4) {
                state = try #require(NetRules.applying(.lock([cell], true), to: state))
            }
            for hint in try follow(from: state, solution: solution) {
                guard case .deduction(let techniques) = hint.reason else {
                    Issue.record("Em um tabuleiro do gerador, toda dica é uma dedução: \(hint)")
                    continue
                }
                #expect(techniques.allSatisfy { $0.difficulty <= difficulty })
            }
        }
    }

    /// Fora do gerador pode haver tabuleiros únicos que as técnicas não resolvem.
    @Test func worksOnAnyUniqueBoard() throws {
        var boards = RandomBoards(seed: 8)
        var unique = 0
        for _ in 0..<2000 {
            let (board, solutions) = boards.next()
            let state = NetState(size: board.size, pieces: board.kinds.map { $0.turned(boards.random.int(below: 4)) })!
            if solutions.count == 1 {
                unique += 1
                _ = try follow(from: state, solution: solutions[0].map(NetPiece.init))
            } else if !NetRules.status(of: state).isFinished {
                #expect(NetRules.hint(for: state) == nil)
            }
        }
        #expect(unique > 100)
    }
}
