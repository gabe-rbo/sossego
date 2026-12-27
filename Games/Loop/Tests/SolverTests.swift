import LoopRules
import SuiteCore
import Testing

@Suite struct LoopSearchTests {
    /// Laços simples em uma grade de n × n casas, sequência A140517 da OEIS.
    @Test func referenceFindsEveryLoop() {
        let squares = references.filter { $0.size.rows == $0.size.columns }
        #expect(squares.map(\.loops.count) == [1, 13, 213, 9349])
    }

    @Test func countsMatchBruteForce() {
        var boards = RandomBoards(seed: 1)
        var classes = [0, 0, 0]
        for _ in 0..<6000 {
            let (board, expected) = boards.next()
            switch LoopSolver.solutions(of: board, nodeBudget: .max) {
            case .impossible: #expect(expected.isEmpty, "\(board.rows)")
            case .unique(let lines): #expect(expected == [lines], "\(board.rows)")
            case .multiple: #expect(expected.count >= 2, "\(board.rows)")
            case .unproven: Issue.record("Sem limite de nós, sempre há prova: \(board.rows)")
            }
            classes[min(expected.count, 2)] += 1
        }
        print("Loop, força bruta: 0/1/2+ soluções =", classes)
        #expect(classes.allSatisfy { $0 >= 500 })
    }

    /// O contador por varredura também precisa concordar com a força bruta antes de servir de juiz.
    @Test func sweepMatchesBruteForce() {
        var boards = RandomBoards(seed: 2)
        for _ in 0..<1500 {
            let (board, expected) = boards.next()
            #expect(SweepCounter.count(board, limit: .max) == expected.count, "\(board.rows)")
        }
        let blank = LoopBoard(rows: Array(repeating: ".....", count: 5))!
        #expect(SweepCounter.count(blank, limit: .max) == 1_222_363, "sequência A140517 da OEIS")
    }

    @Test func handlesDegenerateBoards() {
        func solutions(_ rows: String...) -> LoopSolver.Solutions { LoopSolver.solutions(of: LoopBoard(rows: rows)!) }
        #expect(solutions(".") == .unique([0, 1, 2, 3]))
        // Nenhuma linha não é um laço.
        #expect(solutions("0") == .impossible)
        #expect(solutions("00", "00") == .impossible)
        #expect(solutions("3") == .impossible)
        #expect(solutions("..", "..") == .multiple)
        #expect(solutions("22", "22") == .unique([0, 1, 4, 5, 6, 8, 9, 11]))
    }

    /// Com poucos nós a resposta pode ser "sem prova", mas nunca errada.
    @Test func smallBudgetNeverLies() {
        var boards = RandomBoards(seed: 3)
        var unproven = 0
        for _ in 0..<2000 {
            let (board, _) = boards.next()
            let truth = LoopSolver.solutions(of: board, nodeBudget: .max)
            for budget in [0, 1, 2, 3, 5] {
                let answer = LoopSolver.solutions(of: board, nodeBudget: budget)
                if answer == .unproven { unproven += 1 } else { #expect(answer == truth, "\(board.rows)") }
            }
        }
        #expect(unproven > 2000)
    }
}

@Suite struct LoopDeductionTests {
    /// Cada passo precisa valer em todas as soluções compatíveis com as marcas de partida, inclusive em
    /// tabuleiros com várias soluções ou nenhuma. A segunda metade usa tabuleiros com o mínimo de números.
    @Test(arguments: 0..<4)
    func everyStepHoldsInEverySolution(part: Int) {
        var boards = RandomBoards(seed: 40 + UInt64(part))
        var used: [LoopTechnique: Int] = [:]
        var classes = [0, 0, 0]
        for _ in 0..<(part < 2 ? 2500 : 250) {
            let (board, all) = part < 2 ? boards.next() : boards.nextMinimal()
            let state = boards.start(board, all)
            let compatible = all.filter { lines in
                state.marks.enumerated().allSatisfy { $1 == .empty || ($1 == .line) == lines.contains($0) }
            }
            classes[min(compatible.count, 2)] += 1
            for difficulty in LoopDifficulty.allCases {
                let (steps, outcome) = LoopSolver.deduce(from: state, upTo: difficulty)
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
        print("Loop, deduções conferidas:", used.map { "\($0) \($1)" }.sorted(), "0/1/2+ soluções =", classes)
        for technique in LoopTechnique.allCases { #expect(used[technique, default: 0] >= 50, "\(technique)") }
        if part < 2 { #expect(classes.allSatisfy { $0 >= 150 }) }
    }

    /// Uma linha só pode, ao mesmo tempo, fechar o laço e estourar um número. Isso não é uma solução.
    @Test func closingLineCannotBreakAClue() {
        var boards = RandomBoards(seed: 11)
        for _ in 0..<3000 {
            let (board, all) = boards.next()
            guard let loop = boards.random.element(of: references.first { $0.size == board.size }!.loops),
                  !all.contains(loop.edges), let last = loop.edges.sorted().last else { continue }
            let path = loop.edges.subtracting([last])
            let compatible = all.filter(path.isSubset)
            switch LoopSolver.deduce(from: solvedState(board, path), upTo: .hard).outcome {
            case .solved(let lines): #expect(compatible == [lines], "\(board.rows)")
            case .contradiction: #expect(compatible.isEmpty, "\(board.rows)")
            case .stuck: #expect(compatible.count > 1, "\(board.rows)")
            }
            #expect(LoopSolver.deduce(from: solvedState(board, loop.edges), upTo: .hard).outcome == .contradiction)
        }
    }

    /// `difficulty(of:)` usa um caminho mais rápido que o passo a passo; os dois precisam concordar.
    @Test func gradeAgreesWithStepByStep() {
        var boards = RandomBoards(seed: 5)
        var grades: [LoopDifficulty?: Int] = [:]
        for round in 0..<2400 {
            let board = round % 8 == 0 ? boards.nextMinimal().board : boards.next().board
            let grade = LoopSolver.difficulty(of: board)
            grades[grade, default: 0] += 1
            for difficulty in LoopDifficulty.allCases {
                let solved = if case .solved = LoopSolver.deduce(from: LoopState(board: board), upTo: difficulty).outcome {
                    true
                } else { false }
                #expect(solved == (grade.map { $0 <= difficulty } ?? false), "\(board.rows)")
            }
        }
        print("Loop, níveis de tabuleiros ao acaso:", grades)
        for difficulty in LoopDifficulty.allCases { #expect(grades[difficulty, default: 0] > 20) }
    }

    /// Exemplos feitos à mão.
    @Test func techniquesOnKnownPositions() {
        func first(_ rows: [String], _ lines: [Int] = [], _ blocked: [Int] = []) -> LoopDeduction? {
            let board = LoopBoard(rows: rows)!
            let marks = (0..<board.edgeCount).map { lines.contains($0) ? LoopMark.line : blocked.contains($0) ? .blocked : .empty }
            return LoopSolver.deduce(from: LoopState(board: board, marks: marks)!, upTo: .hard).steps.first
        }
        // Um 0 no canto esvazia os seus quatro lados.
        let zero = first(["0..", "...", "..."])
        #expect(zero?.technique == .clueComplete)
        #expect(zero?.changes.count == 4 && zero?.cells == [GridPoint(0, 0)])

        // Um 3 no canto usa os dois lados de fora.
        let three = first(["3..", "...", "..."])
        #expect(three?.technique == .clueAndCorners)
        let board = LoopBoard(rows: ["3..", "...", "..."])!
        #expect(three?.changes.contains(.init(edge: board.edge(from: GridPoint(0, 0), .right)!, mark: .line)) == true)
        #expect(three?.changes.contains(.init(edge: board.edge(from: GridPoint(0, 0), .down)!, mark: .line)) == true)

        // Três lados de uma casa prontos e um número longe por cumprir: o quarto fecharia cedo demais.
        let open = LoopBoard(rows: ["....", "....", "....", "...2"])!
        let around = open.edges(around: GridPoint(1, 1))
        let steps = LoopSolver.deduce(
            from: LoopState(board: open, marks: (0..<open.edgeCount).map { around.dropLast().contains($0) ? .line : .empty })!,
            upTo: .easy).steps
        #expect(steps.contains { $0.technique == .wouldCloseLoop && $0.changes.map(\.edge) == [around[3]] && $0.path.count == 3 })
    }
}
