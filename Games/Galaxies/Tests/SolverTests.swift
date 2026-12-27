import GalaxiesRules
import SuiteCore
import Testing

@Suite struct GalaxiesSearchTests {
    @Test func countsMatchBruteForce() {
        var boards = RandomBoards(seed: 1)
        var classes = [0, 0, 0]
        for round in 0..<4000 {
            let (board, expected) = round % 2 == 0 ? boards.next() : boards.nextTricky()
            switch GalaxiesSolver.solutions(of: board, nodeBudget: .max) {
            case .impossible: #expect(expected.isEmpty, "\(board.rows)")
            case .unique(let owners): #expect(expected == [owners], "\(board.rows)")
            case .multiple: #expect(expected.count >= 2, "\(board.rows)")
            case .unproven: Issue.record("Sem limite de nós, sempre há prova: \(board.rows)")
            }
            classes[min(expected.count, 2)] += 1
        }
        print("Galaxies, força bruta: 0/1/2+ soluções =", classes)
        #expect(classes.allSatisfy { $0 >= 300 })
    }

    /// Com poucos nós a resposta pode ser "sem prova", mas nunca errada.
    @Test func smallBudgetNeverLies() {
        var boards = RandomBoards(seed: 3, shapes: [(3, 4), (4, 4)])
        var unproven = 0
        for _ in 0..<800 {
            let (board, _) = boards.next()
            let truth = GalaxiesSolver.solutions(of: board, nodeBudget: .max)
            for budget in [0, 1, 2] {
                let answer = GalaxiesSolver.solutions(of: board, nodeBudget: budget)
                if answer == .unproven { unproven += 1 } else { #expect(answer == truth, "\(board.rows)") }
            }
        }
        #expect(unproven > 800)
    }

    @Test func boardsRefuseDisputedCells() {
        #expect(GalaxiesBoard(rows: ["o.o"]) != nil)
        #expect(GalaxiesBoard(rows: ["oo."]) == nil, "os dois pontos disputam a primeira casa")
        #expect(GalaxiesBoard(rows: ["..."]) == nil)
        #expect(GalaxiesBoard(rows: ["o."]) == nil)
        #expect(GalaxiesBoard(rows: ["x.."]) == nil)
        #expect(GalaxiesBoard(size: GridSize(rows: 2, columns: 2), dots: [GridPoint(3, 0)]) == nil)
        #expect(GalaxiesBoard(size: GridSize(rows: 2, columns: 16), dots: [GridPoint(0, 0)]) == nil)
    }
}

@Suite struct GalaxiesDeductionTests {
    /// Cada passo precisa valer em todas as soluções compatíveis com as casas de partida,
    /// inclusive em tabuleiros com várias soluções ou nenhuma.
    @Test func everyStepHoldsInEverySolution() {
        var boards = RandomBoards(seed: 4)
        var used: [GalaxiesTechnique: Int] = [:]
        var classes = [0, 0, 0]
        for round in 0..<1500 {
            let (board, all) = switch round % 10 {
            case 0...2: boards.next()
            case 3: boards.nextDemanding()
            default: boards.nextTricky()
            }
            // Uma parte sai do tabuleiro vazio, outra de um pedaço de uma solução.
            var state = GalaxiesState(board: board)
            if let solution = boards.random.element(of: all), boards.random.chance(1, in: 3) {
                for (cell, owner) in zip(board.size.points, solution) where boards.random.chance(1, in: 5) {
                    state = GalaxiesRules.applying(GalaxiesMove(owner, cells: [cell]), to: state) ?? state
                }
            }
            let compatible = all.filter { owners in zip(state.owners, owners).allSatisfy { $0 == nil || $0 == $1 } }
            classes[min(compatible.count, 2)] += 1

            for difficulty in GalaxiesDifficulty.allCases {
                let (steps, outcome) = GalaxiesSolver.deduce(from: state, upTo: difficulty)
                for step in steps {
                    #expect(step.technique.difficulty <= difficulty)
                    #expect(!step.cells.isEmpty)
                    #expect((step.technique == .refuted) == (step.absurdity != nil))
                    #expect(compatible.allSatisfy { owners in
                        step.cells.allSatisfy { owners[board.size.index($0)] == step.galaxy }
                    }, "\(step) em \(board.rows)")
                    if !compatible.isEmpty { used[step.technique, default: 0] += 1 }
                }
                switch outcome {
                case .solved(let owners): #expect(compatible == [owners], "\(board.rows)")
                case .contradiction: #expect(compatible.isEmpty, "\(board.rows)")
                case .stuck: break
                }
            }
        }
        print("Galaxies, deduções conferidas:", used, "0/1/2+ soluções =", classes)
        for technique in GalaxiesTechnique.allCases { #expect(used[technique, default: 0] >= 50, "\(technique)") }
        #expect(classes.allSatisfy { $0 >= 80 })
    }

    /// `difficulty(of:)` usa um caminho mais rápido que o passo a passo; os dois precisam concordar.
    @Test func gradeAgreesWithStepByStep() throws {
        var boards = RandomBoards(seed: 5)
        var grades: [GalaxiesDifficulty?: Int] = [:]
        func check(_ board: GalaxiesBoard) {
            let grade = GalaxiesSolver.difficulty(of: board)
            grades[grade, default: 0] += 1
            for difficulty in GalaxiesDifficulty.allCases {
                let solved = if case .solved = GalaxiesSolver.deduce(from: GalaxiesState(board: board), upTo: difficulty).outcome {
                    true
                } else { false }
                #expect(solved == (grade.map { $0 <= difficulty } ?? false), "\(board.rows)")
            }
        }
        for _ in 0..<3000 { check(boards.next().board) }
        for difficulty in GalaxiesDifficulty.allCases {
            for seed in UInt64(0)..<15 {
                check(try GalaxiesRules.newGame(options: GalaxiesOptions(size: .small, difficulty: difficulty), seed: seed).board)
            }
        }
        print("Galaxies, níveis:", grades)
        for difficulty in GalaxiesDifficulty.allCases { #expect(grades[difficulty, default: 0] >= 15) }
    }
}
