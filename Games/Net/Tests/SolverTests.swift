import NetRules
import SuiteCore
import Testing

@Suite struct NetSearchTests {
    /// O número de árvores de uma grade é conhecido (OEIS A007341 nas quadradas).
    @Test func referenceFindsEveryTree() {
        #expect(BruteForce(rows: 2, columns: 2).trees.count == 4)
        #expect(BruteForce(rows: 2, columns: 3).trees.count == 15)
        #expect(BruteForce(rows: 3, columns: 3).trees.count == 192)
        #expect(fourByFour.trees.count == 100_352)
    }

    @Test func theTwoReferencesAgree() {
        for (board, solutions) in threeByFour.boards {
            #expect(scannedSolutions(of: board).sorted { $0.lexicographicallyPrecedes($1) }
                == solutions.sorted { $0.lexicographicallyPrecedes($1) })
        }
    }

    private func check(_ board: NetBoard, _ expected: [[UInt8]]) {
        switch NetSolver.solutions(of: board, nodeBudget: .max) {
        case .impossible: #expect(expected.isEmpty, "\(board)")
        case .unique(let pieces): #expect(expected == [pieces.map(\.rawValue)], "\(board)")
        case .multiple: #expect(expected.count >= 2, "\(board)")
        case .unproven: Issue.record("Sem limite de nós, sempre há prova: \(board)")
        }
    }

    /// Todos os tabuleiros com solução até 3 × 4, e em 4 × 4 todos os que têm mais de uma e um em cada dez dos outros.
    @Test func countsMatchBruteForceOnEveryBoard() {
        for (rows, columns) in [(1, 2), (1, 5), (2, 2), (2, 3), (3, 2), (2, 5), (3, 3), (4, 3)] {
            for (board, solutions) in BruteForce(rows: rows, columns: columns).boards { check(board, solutions) }
        }
        for (board, solutions) in threeByFour.boards { check(board, solutions) }
        let several = fourByFour.boards.filter { $0.solutions.count > 1 }
        for (index, entry) in fourByFour.boards.enumerated() where entry.solutions.count > 1 || index % 10 == 0 {
            check(entry.board, entry.solutions)
        }
        print("Net 4 × 4: \(fourByFour.boards.count) tabuleiros, \(several.count) com mais de uma solução")
        #expect(several.count > 100)
    }

    @Test func recognizesImpossibleBoards() {
        var boards = RandomBoards(seed: 1)
        var impossible = 0
        for _ in 0..<10_000 {
            let (board, solutions) = boards.next()
            check(board, solutions)
            impossible += solutions.isEmpty ? 1 : 0
        }
        #expect(impossible > 3000)
    }

    /// Com poucos nós a resposta pode ser "sem prova", mas nunca errada.
    @Test func smallBudgetNeverLies() {
        var boards = RandomBoards(seed: 3, shapes: [(3, 3), (3, 4)])
        var unproven = 0
        for _ in 0..<2000 {
            let (board, _) = boards.next()
            let truth = NetSolver.solutions(of: board, nodeBudget: .max)
            for budget in [0, 1, 2, 3, 5] {
                let answer = NetSolver.solutions(of: board, nodeBudget: budget)
                if answer == .unproven { unproven += 1 } else { #expect(answer == truth, "\(board)") }
            }
        }
        #expect(unproven > 2000)
    }
}

@Suite struct NetDeductionTests {
    /// Cada passo precisa valer em todas as soluções, inclusive em tabuleiros com várias ou nenhuma.
    @Test func everyStepHoldsInEverySolution() throws {
        var random = RandomBoards(seed: 4)
        var sample = threeByFour.boards + (0..<4000).map { _ in random.next() }
        // Quase todo tabuleiro pequeno é fácil. Aqui interessam os que não são.
        sample += fourByFour.boards.filter { $0.solutions.count > 1 }.prefix(300)
        sample += fourByFour.boards.filter { NetSolver.difficulty(of: $0.board) != .easy }.prefix(6000)

        // Os difíceis só aparecem a partir de 5 × 5.
        for seed in UInt64(0)..<30 {
            let board = try NetRules.newGame(options: NetOptions(size: .small, difficulty: .hard), seed: seed).board
            sample.append((board, scannedSolutions(of: board)))
        }

        var used: [NetTechnique: Int] = [:]
        var grades: [NetDifficulty?: Int] = [:]
        for (board, solutions) in sample {
            let grade = NetSolver.difficulty(of: board)
            grades[grade, default: 0] += 1
            for difficulty in NetDifficulty.allCases {
                let (steps, outcome) = NetSolver.deduce(board, upTo: difficulty)
                var remaining = board.kinds.map(\.positions)
                for step in steps {
                    let cell = board.size.index(step.cell)
                    #expect(step.technique.difficulty <= difficulty)
                    #expect(step.remaining.count < remaining[cell].count)
                    #expect(step.remaining.allSatisfy(remaining[cell].contains))
                    remaining[cell] = step.remaining
                    #expect(solutions.allSatisfy { tree in step.remaining.contains { $0.rawValue == tree[cell] } },
                            "\(step) em \(board)")
                    if !solutions.isEmpty { used[step.technique, default: 0] += 1 }
                }
                switch outcome {
                case .solved(let pieces): #expect(solutions == [pieces.map(\.rawValue)], "\(board)")
                case .contradiction: #expect(solutions.isEmpty, "\(board)")
                case .stuck: break
                }
                // `difficulty(of:)` usa um caminho mais rápido que o passo a passo; os dois precisam concordar.
                let isSolved = if case .solved = outcome { true } else { false }
                #expect(isSolved == (grade.map { $0 <= difficulty } ?? false), "\(board)")
            }
        }
        print("Net, deduções conferidas:", used, "níveis:", grades)
        for technique in NetTechnique.allCases { #expect(used[technique, default: 0] >= 30, "\(technique)") }
        for difficulty in NetDifficulty.allCases { #expect(grades[difficulty, default: 0] >= 30, "\(difficulty)") }
    }

    @Test func techniquesOnKnownPositions() {
        // Uma cruz no meio decide tudo ao redor. Os cantos precisam ser pontas.
        let cross = NetState(rows: ["555", "1f1", "111"].map { $0 })
        #expect(cross == nil, "o total de braços não é o de uma árvore")

        // Duas pontas lado a lado não podem se olhar: isolariam o par.
        let row = NetState(rows: ["11", "33"])!.board
        let (steps, outcome) = NetSolver.deduce(row, upTo: .medium)
        #expect(outcome == .solved([4, 4, 3, 9].map { NetPiece(rawValue: $0) }))
        #expect(steps.contains { $0.technique == .sides })
    }
}
