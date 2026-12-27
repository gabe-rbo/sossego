@testable import CampoMinadoRules
import SuiteCore
import Testing

private let allOptions = MineSize.allCases.flatMap { size in
    MineDifficulty.allCases.map { MineOptions(size: size, difficulty: $0) }
}

@Suite struct MineGeneratorTests {
    @Test(arguments: allOptions)
    func fieldsKeepTheirPromise(options: MineOptions) throws {
        for seed in UInt64(0)..<(options.size == .large ? 2 : 6) {
            let state = try CampoMinadoRules.newGame(options: options, seed: seed)
            #expect(try CampoMinadoRules.newGame(options: options, seed: seed) == state)
            #expect(state.field.rows == options.size.rows && state.field.columns == options.size.columns)
            #expect(state.mineCount == options.mineCount)
            #expect(state.flagCount == 0)
            #expect(CampoMinadoRules.status(of: state) == .playing)
            // A abertura inicial é uma casa sem minas em volta, com as vizinhas já abertas.
            #expect(state.opened.indices.contains { i in
                state.opened[i] && state.number(i) == 0 && state.field.neighbors(of: i).allSatisfy { state.opened[$0] }
            })

            // O nível anterior não chega perto: deixa ao menos um sexto das casas sem mina fechadas.
            if let previous = MineDifficulty(rawValue: options.difficulty.rawValue - 1) {
                let left = MineGenerator.closedSafeCells(try MineGenerator.play(state, upTo: previous))
                #expect(6 * left >= state.field.count - state.mineCount, "semente \(seed)")
            }

            // Sem chute: o juiz, que só abre o que é seguro em toda disposição possível, limpa o campo.
            let judge = Judge(rows: state.field.rows, columns: state.field.columns)
            var current = state
            while !current.isCleared {
                let safe = judge.certainlySafe(numbers: current.view.numbers, total: current.mineCount)
                try #require(!safe.isEmpty, "precisaria chutar: semente \(seed)")
                for i in safe where !current.opened[i] {
                    current = try #require(CampoMinadoRules.applying(.open(i), to: current))
                }
            }
            #expect(CampoMinadoRules.status(of: current) == .finished(.solved))

            // Seguir as dicas limpa o campo, e a dica mais difícil é do nível pedido.
            var hinted = state
            var hardest = MineDifficulty.easy
            while CampoMinadoRules.status(of: hinted) == .playing {
                let hint = try #require(CampoMinadoRules.hint(for: hinted))
                guard case .deduction(let technique) = hint.reason else {
                    Issue.record("Só deduções: \(hint)")
                    return
                }
                hardest = max(hardest, technique.difficulty)
                hinted = try #require(CampoMinadoRules.applying(hint.move, to: hinted))
            }
            #expect(CampoMinadoRules.status(of: hinted) == .finished(.solved))
            #expect(hardest == options.difficulty, "semente \(seed)")
        }
    }

    /// Trava o resultado entre execuções, versões do sistema e do compilador.
    /// Só atualize o valor se a mudança no gerador for proposital, e aumente `rulesVersion`.
    @Test func seedIsStableForever() throws {
        let state = try CampoMinadoRules.newGame(options: MineOptions(difficulty: .medium), seed: 42)
        #expect(state.mines.indices.filter { state.mines[$0] } == [1, 4, 15, 31, 42, 49, 53, 55, 63, 71])
    }

    @Test func stopsWhenCancelled() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try CampoMinadoRules.newGame(options: MineOptions(size: .large, difficulty: .hard), seed: 1)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
