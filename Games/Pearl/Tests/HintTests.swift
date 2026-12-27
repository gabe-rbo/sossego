import PearlRules
import SuiteCore
import Testing

@Suite struct PearlHintTests {
    /// Segue as dicas até o fim e as devolve.
    private func follow(from start: PearlState, solution: Set<Int>) throws -> [PearlHint] {
        var state = start
        var hints: [PearlHint] = []
        while !PearlRules.status(of: state).isFinished {
            let hint = try #require(PearlRules.hint(for: state))
            #expect(!hint.explanation.isEmpty)
            for change in hint.move.changes {
                if hint.reason == .mistake {
                    #expect(change.mark == .empty)
                } else {
                    #expect(state.marks[change.edge] == .empty && change.mark != .empty)
                    #expect((change.mark == .line) == solution.contains(change.edge))
                }
            }
            state = try #require(PearlRules.applying(hint.move, to: state))
            hints.append(hint)
            // Cada dica apaga um erro ou decide um traço, e um traço muda no máximo duas vezes.
            try #require(hints.count <= 2 * state.marks.count)
        }
        #expect(Set(state.marks.indices.filter { state.marks[$0] == .line }) == solution)
        #expect(PearlRules.hint(for: state) == nil)
        return hints
    }

    @Test(arguments: PearlSize.allCases, PearlDifficulty.allCases)
    func hintsLeadToTheSolution(size: PearlSize, difficulty: PearlDifficulty) throws {
        var random = SeededGenerator(seed: 7)
        let seeds: Range<UInt64> = size == .large ? 20..<21 : 20..<23
        for seed in seeds {
            let start = try PearlRules.newGame(options: PearlOptions(size: size, difficulty: difficulty), seed: seed)
            let solution = try #require(uniqueSolution(of: start.board))
            let hardest = try follow(from: start, solution: solution).compactMap { hint -> PearlDifficulty? in
                guard case .deduction(let technique) = hint.reason else {
                    Issue.record("Do tabuleiro vazio, toda dica é uma dedução: \(hint)")
                    return nil
                }
                return technique.difficulty
            }.max()
            #expect(hardest == difficulty)

            // Marcas ao acaso, certas e erradas, inclusive com laços e casas cheias.
            let messy = PearlState(board: start.board, marks: start.marks.map { _ in
                random.element(of: [.empty, .empty, .line, .blocked])!
            })!
            let wrong = messy.marks.enumerated().count { $1 != .empty && ($1 == .line) != solution.contains($0) }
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
        for round in 0..<900 {
            let (board, solutions) = round % 6 == 0 ? boards.nextMinimal() : boards.next()
            if solutions.count == 1 {
                unique += 1
                let hints = try follow(from: PearlState(board: board), solution: solutions[0])
                // Uma frase de cada feitio, para leitura.
                explanations.formUnion(hints.map { $0.explanation.replacing(/[1-9]/, with: "N") })
            } else {
                #expect(PearlRules.hint(for: PearlState(board: board)) == nil)
            }
        }
        print("Pearl, frases das dicas:\n" + explanations.sorted().joined(separator: "\n"))
        #expect(unique > 200)
    }
}
