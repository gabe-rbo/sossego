import BridgesRules
import SuiteCore
import Testing

@Suite struct BridgesSearchTests {
    @Test func countsMatchBruteForce() {
        var boards = RandomBoards(seed: 1)
        var classes = [0, 0, 0]
        for _ in 0..<8000 {
            let (board, expected) = boards.next()
            switch BridgesSolver.solutions(of: board, nodeBudget: .max) {
            case .impossible: #expect(expected.isEmpty, "\(board.rows)")
            case .unique(let bridges): #expect(expected == [bridges], "\(board.rows)")
            case .multiple: #expect(expected.count >= 2, "\(board.rows)")
            case .unproven: Issue.record("Sem limite de nós, sempre há prova: \(board.rows)")
            }
            classes[min(expected.count, 2)] += 1
        }
        print("Bridges, força bruta: 0/1/2+ soluções =", classes)
        #expect(classes.allSatisfy { $0 >= 500 })
    }

    @Test func handlesDegenerateBoards() {
        func solutions(_ rows: String...) -> BridgesSolver.Solutions { BridgesSolver.solutions(of: BridgesBoard(rows: rows)!) }
        #expect(solutions("1.1") == .unique([1]))
        #expect(solutions("22") == .unique([2]))
        #expect(solutions("3.3") == .impossible)
        // Duas ilhas que não se veem.
        #expect(solutions("1.", ".1") == .impossible)
        // Os números batem, mas ficariam dois pares separados.
        #expect(solutions("1.1", "...", "1.1") == .impossible)
        #expect(solutions("2.2", "...", "2.2") == .unique([1, 1, 1, 1]))
        // As duas únicas ligações se cruzam.
        #expect(solutions(".1.", "1.1", ".1.") == .impossible)
    }

    /// Com poucos nós a resposta pode ser "sem prova", mas nunca errada.
    @Test func smallBudgetNeverLies() {
        var boards = RandomBoards(seed: 3)
        var unproven = 0
        for _ in 0..<2000 {
            let (board, _) = boards.next()
            let truth = BridgesSolver.solutions(of: board, nodeBudget: .max)
            for budget in [0, 1, 2, 3, 5] {
                let answer = BridgesSolver.solutions(of: board, nodeBudget: budget)
                if answer == .unproven { unproven += 1 } else { #expect(answer == truth, "\(board.rows)") }
            }
        }
        #expect(unproven > 2000)
    }
}

@Suite struct BridgesDeductionTests {
    /// Confere cada passo contra todas as soluções compatíveis com as marcas de partida, inclusive em tabuleiros
    /// com várias soluções ou nenhuma. Devolve quantas vezes cada técnica apareceu e quantas soluções havia.
    private func check(
        _ board: BridgesBoard, _ all: [[Int]], marks: [BridgesMark]
    ) -> (used: [BridgesTechnique: Int], solutions: Int) {
        let compatible = all.filter { bridges in
            zip(marks, bridges).allSatisfy { mark, value in mark == .blocked ? value == 0 : mark.bridges <= value }
        }
        var used: [BridgesTechnique: Int] = [:]
        let state = BridgesState(board: board, marks: marks)!
        for difficulty in BridgesDifficulty.allCases {
            let (steps, outcome) = BridgesSolver.deduce(from: state, upTo: difficulty)
            for step in steps {
                #expect(step.technique.difficulty <= difficulty)
                #expect(!step.limits.isEmpty && !step.evidence.isEmpty)
                #expect(compatible.allSatisfy { bridges in
                    step.limits.allSatisfy { $0.range.contains(bridges[$0.link]) }
                }, "\(step) em \(board.rows)")
                if !compatible.isEmpty { used[step.technique, default: 0] += 1 }
            }
            switch outcome {
            case .solved(let bridges): #expect(compatible == [bridges], "\(board.rows)")
            case .contradiction: #expect(compatible.isEmpty, "\(board.rows)")
            case .stuck: break
            }
        }
        return (used, compatible.count)
    }

    /// Metade das vezes o tabuleiro vazio, metade um pedaço de uma solução.
    private func start(_ board: BridgesBoard, _ all: [[Int]], _ random: inout SeededGenerator) -> [BridgesMark] {
        var marks = Array(repeating: BridgesMark.empty, count: board.links.count)
        guard let solution = random.element(of: all), random.chance(1, in: 2) else { return marks }
        for link in marks.indices where random.chance(1, in: 3) {
            marks[link] = solution[link] == 0 ? .blocked : BridgesMark(bridges: 1 + random.int(below: solution[link]))
        }
        return marks
    }

    @Test func everyStepHoldsInEverySolution() {
        var boards = RandomBoards(seed: 4)
        var used: [BridgesTechnique: Int] = [:]
        var classes = [0, 0, 0]
        for _ in 0..<10_000 {
            let (board, all) = boards.next()
            let result = check(board, all, marks: start(board, all, &boards.random))
            used.merge(result.used, uniquingKeysWith: +)
            classes[min(result.solutions, 2)] += 1
        }
        print("Bridges, deduções conferidas:", used, "0/1/2+ soluções =", classes)
        for technique in [BridgesTechnique.islandNeeds, .islandLimits, .wouldIsolate] {
            #expect(used[technique, default: 0] >= 50, "\(technique)")
        }
        #expect(classes.allSatisfy { $0 >= 500 })
    }

    @Test(arguments: 0..<4)
    func suppositionsHold(part: Int) {
        var boards = RandomBoards(seed: 40 + UInt64(part))
        var used: [BridgesTechnique: Int] = [:]
        for _ in 0..<40 {
            let (board, all) = boards.nextHard()
            #expect(all.count == 1, "\(board.rows)")
            used.merge(check(board, all, marks: start(board, all, &boards.random)).used, uniquingKeysWith: +)
        }
        #expect(used[.refuted, default: 0] >= 25)
    }

    /// A única saída de um grupo é rara em tabuleiros ao acaso. Estes vieram do gerador.
    @Test(arguments: [
        ["....3.3", ".......", "2..1...", ".......", "3..1..2", ".......", "2...5.2"],
        ["1..1...", ".......", "3..4..2", ".2...2.", "1......", "......1", ".3.3.3."],
        ["2...5.2", "...1...", "......2", "3..3...", "....4.3", "1..1...", "....1.."],
        ["2.2..3.", ".......", "4....3.", ".......", "4...3.1", ".......", "3.2.1.."],
        ["4.2.2.2", ".......", "4.3...3", ".......", "..2....", ".......", "2.3.4.3"],
    ])
    func onlyExitHolds(rows: [String]) {
        let board = BridgesBoard(rows: rows)!
        let result = check(board, BruteForce.solutions(of: board), marks: board.links.map { _ in .empty })
        #expect(result.solutions == 1)
        #expect(result.used[.onlyExit, default: 0] > 0)
    }

    /// `difficulty(of:)` usa um caminho mais rápido que o passo a passo; os dois precisam concordar.
    @Test func gradeAgreesWithStepByStep() {
        var boards = RandomBoards(seed: 5)
        var grades: [BridgesDifficulty?: Int] = [:]
        for round in 0..<6000 {
            let board = round % 100 == 0 ? boards.nextHard().board : boards.next().board
            let grade = BridgesSolver.difficulty(of: board)
            grades[grade, default: 0] += 1
            for difficulty in BridgesDifficulty.allCases {
                let solved = if case .solved = BridgesSolver.deduce(from: BridgesState(board: board), upTo: difficulty).outcome {
                    true
                } else { false }
                #expect(solved == (grade.map { $0 <= difficulty } ?? false), "\(board.rows)")
            }
        }
        print("Bridges, níveis de tabuleiros ao acaso:", grades)
        for difficulty in BridgesDifficulty.allCases { #expect(grades[difficulty, default: 0] > 20) }
    }

    /// Exemplos feitos à mão.
    @Test func techniquesOnKnownPositions() {
        func first(_ rows: String...) -> BridgesDeduction? {
            BridgesSolver.deduce(from: BridgesState(board: BridgesBoard(rows: rows)!), upTo: .hard).steps.first
        }
        // Um 4 no canto usa tudo.
        let four = first("4.2", "...", "3.1")
        #expect(four?.technique == .islandNeeds)
        #expect(four?.limits.map(\.range) == [2...2, 2...2])
        #expect(four?.evidence == [GridPoint(0, 0)])

        // Um 3 no canto usa ao menos uma de cada lado.
        #expect(first("3.2", "...", "3.2")?.limits.map(\.range) == [1...2, 1...2])

        // Os 1 da ponta não podem se ligar entre si. A conta sozinha não vê isso.
        let ones = BridgesBoard(rows: ["1.1", "...", "2.2"])!
        let steps = BridgesSolver.deduce(from: BridgesState(board: ones), upTo: .medium)
        #expect(steps.steps.contains { $0.technique == .wouldIsolate })
        #expect(steps.outcome == .solved([0, 1, 1, 1]))
        #expect(BridgesSolver.difficulty(of: ones) == .medium)
    }
}
