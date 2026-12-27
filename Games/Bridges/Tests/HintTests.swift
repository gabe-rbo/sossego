import BridgesRules
import SuiteCore
import Testing

@Suite struct BridgesHintTests {
    /// Segue as dicas até o fim e as devolve.
    private func follow(from start: BridgesState, solution: [Int]) throws -> [BridgesHint] {
        var state = start
        var hints: [BridgesHint] = []
        while !BridgesRules.status(of: state).isFinished {
            let hint = try #require(BridgesRules.hint(for: state))
            #expect(!hint.explanation.isEmpty)
            #expect(hint.explanation.contains("tracejada") == !hint.limited.isEmpty)
            #expect(hint.limited.allSatisfy { solution[$0] < 2 })
            for change in hint.move.changes {
                let (old, new, right) = (state.marks[change.link], change.mark, solution[change.link])
                if hint.reason == .mistake {
                    #expect(new.bridges == (old == .blocked ? 0 : right) && new != .blocked)
                } else {
                    #expect(new == .blocked ? right == 0 : new.bridges > old.bridges && new.bridges <= right)
                }
            }
            state = try #require(BridgesRules.applying(hint.move, to: state))
            hints.append(hint)
            // Uma ligação muda no máximo três vezes: um conserto e duas pontes.
            try #require(hints.count <= 3 * state.marks.count)
        }
        #expect(state.marks.map(\.bridges) == solution)
        #expect(BridgesRules.hint(for: state) == nil)
        return hints
    }

    @Test(arguments: BridgesSize.allCases, BridgesDifficulty.allCases)
    func hintsLeadToTheSolution(size: BridgesSize, difficulty: BridgesDifficulty) throws {
        var random = SeededGenerator(seed: 7)
        for seed in UInt64(20)..<25 {
            let start = try BridgesRules.newGame(options: BridgesOptions(size: size, difficulty: difficulty), seed: seed)
            let solution = try #require(uniqueSolution(of: start.board))
            for hint in try follow(from: start, solution: solution) {
                guard case .deduction(let technique) = hint.reason else {
                    Issue.record("Do tabuleiro vazio, toda dica é uma dedução: \(hint)")
                    continue
                }
                #expect(technique.difficulty <= difficulty)
                #expect(!hint.islands.isEmpty)
            }

            // Marcas ao acaso, certas e erradas, sem cruzar pontes.
            var messy = start
            for link in random.shuffled(start.marks.indices) {
                let mark = random.element(of: [BridgesMark.empty, .single, .double, .blocked])!
                messy = BridgesRules.applying(BridgesMove(mark, at: link), to: messy) ?? messy
            }
            let wrong = zip(messy.marks, solution).count { $0 == .blocked ? $1 > 0 : $0.bridges > $1 }
            let hints = try follow(from: messy, solution: solution)
            #expect(hints.prefix(wrong).allSatisfy { $0.reason == .mistake })
            #expect(hints.dropFirst(wrong).allSatisfy { if case .deduction = $0.reason { true } else { false } })
        }
    }

    /// Fora do gerador pode haver tabuleiros únicos que as técnicas não resolvem.
    @Test func worksOnAnyUniqueBoard() throws {
        var boards = RandomBoards(seed: 8)
        var explanations: Set<String> = []
        var unique = 0
        for _ in 0..<2000 {
            let (board, solutions) = boards.next()
            if solutions.count == 1 {
                unique += 1
                let hints = try follow(from: BridgesState(board: board), solution: solutions[0])
                // Uma frase de cada feitio, para leitura.
                explanations.formUnion(hints.map { $0.explanation.replacing(/\d/, with: "N") })
            } else {
                #expect(BridgesRules.hint(for: BridgesState(board: board)) == nil)
            }
        }
        print("Bridges, frases das dicas:\n" + explanations.sorted().joined(separator: "\n"))
        #expect(unique > 300)
    }
}
