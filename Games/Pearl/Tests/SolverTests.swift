import PearlRules
import SuiteCore
import Testing

@Suite struct PearlSearchTests {
    /// Laços simples em uma grade de n × n espaços, sequência A140517 da OEIS.
    @Test func referenceFindsEveryPearl() {
        let squares = references.filter { $0.size.rows == $0.size.columns }
        #expect(squares.map(\.loops.count) == [1, 13, 213, 9349])
    }

    @Test func countsMatchBruteForce() {
        var boards = RandomBoards(seed: 1)
        var classes = [0, 0, 0]
        for _ in 0..<6000 {
            let (board, expected) = boards.next()
            switch PearlSolver.solutions(of: board, nodeBudget: .max) {
            case .impossible: #expect(expected.isEmpty, "\(board.rows)")
            case .unique(let lines): #expect(expected == [lines], "\(board.rows)")
            case .multiple: #expect(expected.count >= 2, "\(board.rows)")
            case .unproven: Issue.record("Sem limite de nós, sempre há prova: \(board.rows)")
            }
            classes[min(expected.count, 2)] += 1
        }
        print("Pearl, força bruta: 0/1/2+ soluções =", classes)
        #expect(classes.allSatisfy { $0 >= 500 })
    }

    /// O contador que anda pelo laço também precisa concordar com a força bruta antes de servir de juiz.
    @Test func walkMatchesBruteForce() {
        var boards = RandomBoards(seed: 2)
        for _ in 0..<1500 {
            let (board, expected) = boards.next()
            guard board.pearls.contains(where: { $0 != nil }) else { continue }
            #expect(WalkCounter.count(board) == expected.count, "\(board.rows)")
        }
    }

    @Test func handlesDegenerateBoards() {
        func solutions(_ rows: String...) -> PearlSolver.Solutions { PearlSolver.solutions(of: PearlBoard(rows: rows)!) }
        #expect(solutions(".") == .impossible, "sem lugar para um laço")
        #expect(solutions("o..") == .impossible)
        #expect(solutions("..", "..") == .unique([0, 1, 2, 3]))
        #expect(solutions("..", "o.") == .impossible)
        #expect(solutions("...", "...", "...") == .multiple)
        #expect(solutions(".o.", "...", "...") == .multiple)
        #expect(solutions("*..", "...", "..*") == .unique([0, 1, 4, 5, 6, 8, 9, 11]))
        #expect(solutions("*..", ".*.", "...") == .impossible)
        #expect(solutions(".o.", "o.o", ".o.") == .unique([0, 1, 4, 5, 6, 8, 9, 11]))
    }

    /// Com poucos nós a resposta pode ser "sem prova", mas nunca errada.
    @Test func smallBudgetNeverLies() {
        var boards = RandomBoards(seed: 3)
        var unproven = 0
        for _ in 0..<2000 {
            let (board, _) = boards.next()
            let truth = PearlSolver.solutions(of: board, nodeBudget: .max)
            for budget in [0, 1, 2, 3, 5] {
                let answer = PearlSolver.solutions(of: board, nodeBudget: budget)
                if answer == .unproven { unproven += 1 } else { #expect(answer == truth, "\(board.rows)") }
            }
        }
        #expect(unproven > 2000)
    }
}

@Suite struct PearlDeductionTests {
    /// Cada passo precisa valer em todas as soluções compatíveis com as marcas de partida, inclusive em
    /// tabuleiros com várias soluções ou nenhuma. A segunda metade usa tabuleiros com o mínimo de pérolas.
    @Test(arguments: 0..<4)
    func everyStepHoldsInEverySolution(part: Int) {
        var boards = RandomBoards(seed: 40 + UInt64(part))
        var used: [PearlTechnique: Int] = [:]
        var classes = [0, 0, 0]
        for _ in 0..<(part < 2 ? 2500 : 500) {
            let (board, all) = part < 2 ? boards.next() : boards.nextMinimal()
            let state = boards.start(board, all)
            let compatible = all.filter { lines in
                state.marks.enumerated().allSatisfy { $1 == .empty || ($1 == .line) == lines.contains($0) }
            }
            classes[min(compatible.count, 2)] += 1
            for difficulty in PearlDifficulty.allCases {
                let (steps, outcome) = PearlSolver.deduce(from: state, upTo: difficulty)
                for step in steps {
                    #expect(step.technique.difficulty <= difficulty)
                    #expect(!step.changes.isEmpty)
                    #expect(compatible.allSatisfy { lines in
                        step.changes.allSatisfy { ($0.mark == .line) == lines.contains($0.edge) }
                    }, "\(step) em \(board.rows)")
                    if !compatible.isEmpty { used[step.technique, default: 0] += 1 }
                }
                switch outcome {
                case .solved(let lines): #expect(compatible == [lines], "\(board.rows)")
                case .contradiction: #expect(compatible.isEmpty, "\(board.rows)")
                case .stuck: break
                }
            }
        }
        print("Pearl, deduções conferidas:", used.map { "\($0) \($1)" }.sorted(), "0/1/2+ soluções =", classes)
        for technique in PearlTechnique.allCases { #expect(used[technique, default: 0] >= (part < 2 ? 5 : 50), "\(technique)") }
        if part < 2 { #expect(classes.allSatisfy { $0 >= 150 }) }
    }

    /// Uma linha só pode, ao mesmo tempo, fechar o laço e passar errado por uma pérola. Isso não é uma solução.
    @Test func closingLineCannotBreakAPearl() {
        var boards = RandomBoards(seed: 11)
        for _ in 0..<3000 {
            let (board, all) = boards.next()
            guard let loop = boards.random.element(of: references.first { $0.size == board.size }!.loops),
                  !all.contains(loop.edges), let last = loop.edges.sorted().last else { continue }
            let path = loop.edges.subtracting([last])
            let compatible = all.filter(path.isSubset)
            switch PearlSolver.deduce(from: solvedState(board, path), upTo: .hard).outcome {
            case .solved(let lines): #expect(compatible == [lines], "\(board.rows)")
            case .contradiction: #expect(compatible.isEmpty, "\(board.rows)")
            case .stuck: #expect(compatible.count > 1, "\(board.rows)")
            }
            #expect(PearlSolver.deduce(from: solvedState(board, loop.edges), upTo: .hard).outcome == .contradiction)
        }
    }

    /// `difficulty(of:)` usa um caminho mais rápido que o passo a passo; os dois precisam concordar.
    @Test func gradeAgreesWithStepByStep() {
        var boards = RandomBoards(seed: 5)
        var grades: [PearlDifficulty?: Int] = [:]
        for round in 0..<2400 {
            let board = round % 8 == 0 ? boards.nextMinimal().board : boards.next().board
            let grade = PearlSolver.difficulty(of: board)
            grades[grade, default: 0] += 1
            for difficulty in PearlDifficulty.allCases {
                let solved = if case .solved = PearlSolver.deduce(from: PearlState(board: board), upTo: difficulty).outcome {
                    true
                } else { false }
                #expect(solved == (grade.map { $0 <= difficulty } ?? false), "\(board.rows)")
            }
        }
        print("Pearl, níveis de tabuleiros ao acaso:", grades)
        for difficulty in PearlDifficulty.allCases { #expect(grades[difficulty, default: 0] > 20) }
    }

    /// Exemplos feitos à mão.
    @Test func techniquesOnKnownPositions() {
        func first(_ rows: [String]) -> (PearlBoard, PearlDeduction?) {
            let board = PearlBoard(rows: rows)!
            return (board, PearlSolver.deduce(from: PearlState(board: board), upTo: .hard).steps.first)
        }
        // Uma preta no canto tem as quatro linhas decididas.
        let (corner, black) = first(["*....", ".....", ".....", ".....", "....."])
        #expect(black?.technique == .pearl && black?.pearl == GridPoint(0, 0))
        let expected: [PearlMove.Change] = [
            .init(edge: corner.edge(from: GridPoint(0, 0), .right)!, mark: .line),
            .init(edge: corner.edge(from: GridPoint(0, 1), .right)!, mark: .line),
            .init(edge: corner.edge(from: GridPoint(0, 0), .down)!, mark: .line),
            .init(edge: corner.edge(from: GridPoint(1, 0), .down)!, mark: .line),
        ]
        #expect(black?.changes.count == 4 && expected.allSatisfy { black?.changes.contains($0) == true })
        // Uma branca na borda passa rente a ela.
        let (side, white) = first(["..o..", ".....", ".....", ".....", "....."])
        #expect(white?.technique == .pearl)
        #expect(white?.changes.contains(.init(edge: side.edge(from: GridPoint(0, 2), .right)!, mark: .line)) == true)
        #expect(white?.changes.contains(.init(edge: side.edge(from: GridPoint(0, 2), .down)!, mark: .blocked)) == true)
        // Duas pretas vizinhas não se ligam: cada uma pede que o laço siga reto na outra.
        let (pair, both) = first([".......", ".......", ".......", "..**...", ".......", ".......", "......."])
        #expect(both?.technique == .pearlAndNeighbors)
        #expect(both?.changes.contains(.init(edge: pair.edge(from: GridPoint(3, 2), .right)!, mark: .blocked)) == true)
    }
}
