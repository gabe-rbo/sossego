import SlantRules
import SuiteCore
import Testing

@Suite struct SlantSearchTests {
    @Test func countsMatchBruteForce() {
        var boards = RandomBoards(seed: 1)
        var classes = [0, 0, 0]
        for _ in 0..<8000 {
            let (board, expected) = boards.next()
            switch SlantSolver.solutions(of: board, nodeBudget: .max) {
            case .impossible: #expect(expected.isEmpty, "\(board.rows)")
            case .unique(let slopes): #expect(expected == [BruteForce.mask(slopes)], "\(board.rows)")
            case .multiple: #expect(expected.count >= 2, "\(board.rows)")
            case .unproven: Issue.record("Sem limite de nós, sempre há prova: \(board.rows)")
            }
            classes[min(expected.count, 2)] += 1
        }
        print("Slant, força bruta: 0/1/2+ soluções =", classes)
        #expect(classes.allSatisfy { $0 >= 700 })
    }

    @Test func handlesDegenerateBoards() {
        func solutions(_ rows: String...) -> SlantSolver.Solutions { SlantSolver.solutions(of: SlantBoard(rows: rows)!) }
        #expect(solutions("..", "..") == .multiple)
        #expect(solutions("1.", "..") == .unique([.falling]))
        #expect(solutions("0.", "..") == .unique([.rising]))
        #expect(solutions("11", "..") == .impossible)
        // Um 0 no meio pediria um laço em volta dele.
        #expect(solutions("...", ".0.", "...") == .impossible)
    }

    /// Com poucos nós a resposta pode ser "sem prova", mas nunca errada.
    @Test func smallBudgetNeverLies() {
        var boards = RandomBoards(seed: 3, shapes: [(3, 4), (4, 4)])
        var unproven = 0
        for _ in 0..<1500 {
            let (board, _) = boards.next()
            let truth = SlantSolver.solutions(of: board, nodeBudget: .max)
            for budget in [0, 1, 2, 3, 5] {
                let answer = SlantSolver.solutions(of: board, nodeBudget: budget)
                if answer == .unproven { unproven += 1 } else { #expect(answer == truth, "\(board.rows)") }
            }
        }
        #expect(unproven > 1500)
    }
}

@Suite struct SlantDeductionTests {
    /// Cada passo precisa valer em todas as soluções compatíveis com as diagonais de partida,
    /// inclusive em tabuleiros com várias soluções ou nenhuma.
    @Test func everyStepHoldsInEverySolution() {
        var boards = RandomBoards(seed: 4)
        var used: [SlantTechnique: Int] = [:]
        var classes = [0, 0, 0]
        for _ in 0..<12_000 {
            let (board, all) = boards.next()
            // Metade parte do tabuleiro vazio, metade de um pedaço de uma solução.
            var slopes = [SlantSlope?](repeating: nil, count: board.size.count)
            if let solution = boards.random.element(of: all), boards.random.chance(1, in: 2) {
                for cell in slopes.indices where boards.random.chance(1, in: 3) {
                    slopes[cell] = BruteForce.slope(solution, cell)
                }
            }
            let compatible = all.filter { mask in
                slopes.indices.allSatisfy { slopes[$0] == nil || slopes[$0] == BruteForce.slope(mask, $0) }
            }
            classes[min(compatible.count, 2)] += 1

            let state = SlantState(board: board, slopes: slopes)!
            for difficulty in SlantDifficulty.allCases {
                let (steps, outcome) = SlantSolver.deduce(from: state, upTo: difficulty)
                for step in steps {
                    #expect(step.technique.difficulty <= difficulty)
                    #expect(!step.changes.isEmpty)
                    #expect(!step.corners.isEmpty || step.loop.count >= 4, "\(step) em \(board.rows)")
                    #expect(compatible.allSatisfy { mask in
                        step.changes.allSatisfy { $0.slope == BruteForce.slope(mask, board.size.index($0.cell)) }
                    }, "\(step) em \(board.rows)")
                    if !compatible.isEmpty { used[step.technique, default: 0] += 1 }
                }
                switch outcome {
                case .solved(let slopes): #expect(compatible == [BruteForce.mask(slopes)], "\(board.rows)")
                case .contradiction: #expect(compatible.isEmpty, "\(board.rows)")
                case .stuck: break
                }
            }
        }
        print("Slant, deduções conferidas:", used, "0/1/2+ soluções =", classes)
        for technique in SlantTechnique.allCases { #expect(used[technique, default: 0] >= 50, "\(technique)") }
        #expect(classes.allSatisfy { $0 >= 500 })
    }

    /// `difficulty(of:)` usa um caminho mais rápido que o passo a passo; os dois precisam concordar.
    @Test func gradeAgreesWithStepByStep() {
        var boards = RandomBoards(seed: 5, shapes: [(2, 3), (3, 3), (3, 4), (4, 3)])
        var grades: [SlantDifficulty?: Int] = [:]
        for round in 0..<6000 {
            let board = round % 3 == 0 ? boards.nextMinimal() : boards.next().board
            let grade = SlantSolver.difficulty(of: board)
            grades[grade, default: 0] += 1
            for difficulty in SlantDifficulty.allCases {
                let solved = if case .solved = SlantSolver.deduce(from: SlantState(board: board), upTo: difficulty).outcome {
                    true
                } else { false }
                #expect(solved == (grade.map { $0 <= difficulty } ?? false), "\(board.rows)")
            }
        }
        print("Slant, níveis de tabuleiros ao acaso:", grades)
        for difficulty in SlantDifficulty.allCases { #expect(grades[difficulty, default: 0] > 20) }
    }

    /// Exemplos feitos à mão.
    @Test func techniquesOnKnownPositions() {
        func first(_ rows: [String], _ slopes: [SlantSlope?]? = nil) -> SlantDeduction? {
            let board = SlantBoard(rows: rows)!
            let state = slopes.map { SlantState(board: board, slopes: $0)! } ?? SlantState(board: board)
            return SlantSolver.deduce(from: state, upTo: .hard).steps.first
        }
        let four = first(["...", ".4.", "..."])
        #expect(four?.technique == .clueNeedsAll)
        #expect(four?.changes.map(\.slope) == [.falling, .rising, .rising, .falling])

        let zero = first(["0..", "...", "..."])
        #expect(zero?.technique == .clueComplete)
        #expect(zero?.changes == [.init(cell: GridPoint(0, 0), slope: .rising)])

        // Três lados de um losango já prontos: o quarto fecharia o laço.
        let loop = first(["...", "...", "..."], [.rising, .falling, .falling, nil])
        #expect(loop?.technique == .wouldCloseLoop)
        #expect(loop?.changes == [.init(cell: GridPoint(1, 1), slope: .falling)])
        #expect(loop?.loop.count == 4)

        // Dois 1 vizinhos no meio dividem duas casas, e cada uma toca um deles. As de fora ficam de costas.
        let ones = first(["....", ".11.", "...."])
        #expect(ones?.technique == .neighboringClues)
        #expect(ones?.changes.count == 4)
    }
}
