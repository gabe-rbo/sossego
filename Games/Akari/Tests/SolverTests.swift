import AkariRules
import SuiteCore
import Testing

@Suite struct AkariSearchTests {
    /// Compara a contagem do solucionador com a referência e devolve a classe: 0, 1 ou 2 soluções ou mais.
    private func compare(_ board: AkariBoard, with expected: [UInt64]) -> Int {
        let brute = BruteForce(board)
        switch AkariSolver.solutions(of: board, nodeBudget: .max) {
        case .impossible: #expect(expected.isEmpty, "\(board.rows)")
        case .unique(let lamps): #expect(expected == [brute.mask(lamps)], "\(board.rows)")
        case .multiple: #expect(expected.count >= 2, "\(board.rows)")
        case .unproven: Issue.record("Sem limite de nós, sempre há prova: \(board.rows)")
        }
        return min(expected.count, 2)
    }

    @Test func countsMatchEverySubsetOnTinyBoards() {
        var boards = RandomBoards(seed: 1)
        var classes = [0, 0, 0]
        for _ in 0..<6000 {
            let board = boards.next(rows: 1...5, columns: 1...6, maxWhite: 13)
            let brute = BruteForce(board)
            let expected = brute.solutionsBySubsets()
            // Valida também a segunda referência, usada nos tabuleiros maiores.
            #expect(brute.solutions().sorted() == expected.sorted(), "\(board.rows)")
            classes[compare(board, with: expected)] += 1
        }
        print("Akari, subconjuntos: 0/1/2+ soluções =", classes)
        #expect(classes.allSatisfy { $0 >= 500 })
    }

    @Test func countsMatchBacktrackingOnMediumBoards() {
        var boards = RandomBoards(seed: 2)
        var classes = [0, 0, 0]
        for _ in 0..<4000 {
            let board = boards.next(rows: 3...7, columns: 4...8, maxWhite: 40)
            classes[compare(board, with: BruteForce(board).solutions(limit: 2))] += 1
        }
        print("Akari, retrocesso: 0/1/2+ soluções =", classes)
        #expect(classes.allSatisfy { $0 >= 300 })
    }

    @Test func handlesDegenerateBoards() {
        func solutions(_ rows: String...) -> AkariSolver.Solutions { AkariSolver.solutions(of: AkariBoard(rows: rows)!) }
        #expect(solutions("#0") == .unique(lamps: []))
        #expect(solutions("#1") == .impossible)
        #expect(solutions(".") == .unique(lamps: [GridPoint(0, 0)]))
        #expect(solutions("..") == .multiple)
        #expect(solutions(".0") == .impossible)
    }

    /// Com poucos nós a resposta pode ser "sem prova", mas nunca errada.
    @Test func smallBudgetNeverLies() {
        var boards = RandomBoards(seed: 3)
        var unproven = 0
        for _ in 0..<1500 {
            let board = boards.next(rows: 4...7, columns: 4...7, maxWhite: 40)
            let truth = AkariSolver.solutions(of: board, nodeBudget: .max)
            for budget in [0, 1, 2, 3, 5] {
                let answer = AkariSolver.solutions(of: board, nodeBudget: budget)
                if answer == .unproven { unproven += 1 } else { #expect(answer == truth, "\(board.rows)") }
            }
        }
        #expect(unproven > 1500)
    }
}

@Suite struct AkariDeductionTests {
    /// Cada passo precisa valer em todas as soluções compatíveis com as marcas de partida,
    /// inclusive em tabuleiros com várias soluções ou nenhuma.
    @Test func everyStepHoldsInEverySolution() {
        var boards = RandomBoards(seed: 4)
        var used: [AkariTechnique: Int] = [:]
        var classes = [0, 0, 0]
        for _ in 0..<20_000 {
            let board = boards.next(rows: 2...7, columns: 3...7, maxWhite: 28)
            let brute = BruteForce(board)
            let all = brute.solutions()

            // Metade parte do tabuleiro vazio, metade de um pedaço de uma solução.
            var state = AkariState(board: board)
            if let solution = boards.random.element(of: all), boards.random.chance(1, in: 2) {
                let known = brute.cells(boards.random.next()).filter { board.isWhite($0) && boards.random.chance(1, in: 3) }
                let lamps = Set(brute.cells(solution))
                state = AkariState(
                    board: board, lamps: known.filter(lamps.contains), crosses: known.filter { !lamps.contains($0) })
            }
            let given = brute.mask(state.lamps)
            let crossed = brute.mask(board.size.points.filter { state[$0] == .cross })
            let compatible = all.filter { $0 & given == given && $0 & crossed == 0 }
            classes[min(compatible.count, 2)] += 1

            for difficulty in AkariDifficulty.allCases {
                let (steps, outcome) = AkariSolver.deduce(from: state, upTo: difficulty)
                for step in steps {
                    #expect(step.technique.difficulty <= difficulty)
                    #expect(!step.lamps.isEmpty || !step.crosses.isEmpty)
                    let lamps = brute.mask(step.lamps), crosses = brute.mask(step.crosses)
                    #expect(
                        compatible.allSatisfy { $0 & lamps == lamps && $0 & crosses == 0 },
                        "\(step) em \(board.rows)")
                    if !compatible.isEmpty { used[step.technique, default: 0] += 1 }
                }
                switch outcome {
                case .solved(let lamps): #expect(compatible == [brute.mask(lamps)], "\(board.rows)")
                case .contradiction: #expect(compatible.isEmpty, "\(board.rows)")
                case .stuck: break
                }
            }
        }
        print("Akari, deduções conferidas:", used, "0/1/2+ soluções =", classes)
        for technique in AkariTechnique.allCases { #expect(used[technique, default: 0] >= 50, "\(technique)") }
        #expect(classes.allSatisfy { $0 >= 500 })
    }

    /// `difficulty(of:)` usa um caminho mais rápido que o passo a passo; os dois precisam concordar.
    @Test func gradeAgreesWithStepByStep() {
        var boards = RandomBoards(seed: 5)
        var grades: [AkariDifficulty?: Int] = [:]
        for _ in 0..<15_000 {
            let board = boards.next(rows: 3...8, columns: 3...8, maxWhite: 45)
            let grade = AkariSolver.difficulty(of: board)
            grades[grade, default: 0] += 1
            for difficulty in AkariDifficulty.allCases {
                let solved = if case .solved = AkariSolver.deduce(from: AkariState(board: board), upTo: difficulty).outcome {
                    true
                } else { false }
                #expect(solved == (grade.map { $0 <= difficulty } ?? false), "\(board.rows)")
            }
        }
        print("Akari, níveis de tabuleiros ao acaso:", grades)
        for difficulty in AkariDifficulty.allCases { #expect(grades[difficulty, default: 0] > 20) }
    }

    /// Exemplos feitos à mão.
    @Test func techniquesOnKnownPositions() {
        func first(_ rows: [String], crosses: [GridPoint] = []) -> AkariDeduction? {
            AkariSolver.deduce(from: AkariState(board: AkariBoard(rows: rows)!, crosses: crosses), upTo: .hard).steps.first
        }
        let four = first([".....", "..4..", "....."])
        #expect(four?.technique == .clueNeedsAll)
        #expect(four?.lamps == [GridPoint(0, 2), GridPoint(1, 3), GridPoint(2, 2), GridPoint(1, 1)])

        let zero = first(["...", ".0.", "..."])
        #expect(zero?.technique == .clueComplete)
        #expect(zero?.crosses.count == 4)

        let alone = first([".#..", "##..", "...."])
        #expect(alone?.technique == .onlyLightSource)
        #expect(alone?.lamps == [GridPoint(0, 0)])

        // O 1 do canto tem duas vizinhas livres, ambas vistas de (1, 1).
        let corner = first(["1..", "...", "..."])
        #expect(corner?.technique == .wouldStarveClue)
        #expect(corner?.crosses == [GridPoint(1, 1)])

        // Marcada com ×, a casa (0, 0) só recebe luz de (0, 1) ou (1, 0), ambas vistas de (1, 1).
        let dark = first(["..#", "...", "#.."], crosses: [GridPoint(0, 0)])
        #expect(dark?.technique == .wouldBlockLight)
        #expect(dark?.crosses == [GridPoint(1, 1)])
        #expect(dark?.evidence == GridPoint(0, 0))
    }
}
