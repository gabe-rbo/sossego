import CampoMinadoRules
import SuiteCore
import Testing

@Suite struct MineSolverTests {
    /// Em campos minúsculos, cada conclusão vale em todas as disposições compatíveis com o que se vê.
    @Test func everyStepHoldsInEveryLayout() {
        var random = SeededGenerator(seed: 1)
        var used: [MineStep.Technique: Int] = [:]
        for _ in 0..<2500 {
            let rows = 3 + random.int(below: 3), columns = 3 + random.int(below: 4)
            let field = MineField(rows: rows, columns: columns)
            let total = 1 + random.int(below: field.count / 3)
            let mines = Array(random.shuffled(0..<field.count).prefix(total))
            let safe = (0..<field.count).filter { !mines.contains($0) }
            let opened = Array(random.shuffled(safe).prefix(1 + random.int(below: safe.count)))
            let state = MineState(field: field, mines: mines, opened: opened)!
            guard field.count - opened.count <= 20 else { continue }

            let judge = Judge(rows: rows, columns: columns)
            let view = state.view
            let layouts = judge.layouts(numbers: view.numbers, total: total)
            #expect(layouts.contains(Set(mines)))
            guard let step = MineSolver.nextStep(from: view) else { continue }
            used[step.technique, default: 0] += 1
            #expect(!step.safe.isEmpty || !step.mines.isEmpty)
            for i in step.safe { #expect(layouts.allSatisfy { !$0.contains(i) }, "\(step)") }
            for i in step.mines { #expect(layouts.allSatisfy { $0.contains(i) }, "\(step)") }
            // As duas referências do juiz concordam: é ela que confere os campos grandes.
            let certain = (0..<field.count).filter { i in view.numbers[i] == nil && layouts.allSatisfy { !$0.contains(i) } }
            #expect(judge.certainlySafe(numbers: view.numbers, total: total) == certain)
        }
        print("Campo minado, técnicas conferidas:", used.map { "\($0.key)=\($0.value)" }.sorted())
        #expect(used.count >= 4, "\(used)")
    }

    /// O total de minas sozinho decide quando todas as casas fechadas têm mina.
    @Test func theMineTotalAloneCanDecide() throws {
        let view = MineView(field: MineField(rows: 1, columns: 3), mineCount: 3, numbers: [nil, nil, nil])
        let step = try #require(MineSolver.nextStep(from: view))
        #expect(step.technique == .total && step.mines == [0, 1, 2] && step.safe.isEmpty)
    }

    @Test func aSymmetricChoiceNeedsAGuess() {
        // Uma mina em uma de duas casas, sem nada que as distinga.
        let state = MineState(field: MineField(rows: 2, columns: 3), mines: [2], opened: [0, 1, 3, 4])!
        #expect(MineSolver.nextStep(from: state.view) == nil)
    }
}
