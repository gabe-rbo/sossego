import SuiteCore

enum UnrulyGenerator {
    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: UnrulyOptions, seed: UInt64) throws -> UnrulyBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        let structure = UnrulyPosition.Structure(side: options.size.rawValue)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options: options, structure, random: &random) { return board }
        }
    }

    private static func attempt(
        options: UnrulyOptions, _ structure: UnrulyPosition.Structure, random: inout SeededGenerator
    ) throws -> UnrulyBoard? {
        let difficulty = options.difficulty
        guard var givens = filled(structure, random: &random) else { return nil }
        func undecided(_ level: UnrulyDifficulty) -> Int {
            var position = UnrulyPosition(structure, givens)
            // Os algarismos vêm de um tabuleiro completo: não há absurdo a achar.
            _ = position.deduceAll(upTo: level)
            return position.openCount
        }

        // Apaga os algarismos que não fazem falta. Continuar dedutível já prova que a solução é única, porque cada dedução
        // vale em todas as soluções. No difícil, para quando o raciocínio médio já deixa um terço das casas em aberto:
        // ir até o mínimo pediria suposições demais, uma atrás da outra.
        for cell in random.shuffled(givens.indices) {
            try Task.checkCancellation()
            if difficulty == .hard, undecided(.medium) * 3 >= givens.count { break }
            let mark = givens[cell]
            givens[cell] = .empty
            if undecided(difficulty) > 0 { givens[cell] = mark }
        }

        // O nível anterior precisa parar cedo o bastante para que o raciocínio novo faça diferença.
        if let easier = UnrulyDifficulty(rawValue: difficulty.rawValue - 1), undecided(easier) * 6 < givens.count { return nil }
        // Conferência final: a busca completa, que não usa as técnicas dos níveis médio e difícil.
        let board = UnrulyBoard(side: structure.side, givens: givens)!
        guard case .unique = UnrulySolver.solutions(of: board) else { return nil }
        return board
    }

    /// Um tabuleiro completo ao acaso: sorteia uma casa, segue as regras fáceis e recomeça se der em absurdo.
    private static func filled(_ structure: UnrulyPosition.Structure, random: inout SeededGenerator) -> [UnrulyMark]? {
        var position = UnrulyPosition(structure, Array(repeating: .empty, count: structure.side * structure.side))
        while let cell = random.element(of: position.marks.indices.filter { position.marks[$0] == .empty }) {
            let first: UnrulyMark = random.chance(1, in: 2) ? .zero : .one
            var trial = position
            trial.apply([.init(cell: cell, mark: first)])
            if trial.propagate() {
                position = trial
            } else {
                position.apply([.init(cell: cell, mark: first.opposite)])
                guard position.propagate() else { return nil }
            }
        }
        return position.marks
    }
}
