import SuiteCore

enum SudokuGenerator {
    /// Tenta até conseguir um enunciado que cumpra a definição do nível pedido.
    static func puzzle(options: SudokuOptions, seed: UInt64) throws -> SudokuState {
        // Mistura as opções para que a mesma semente não repita o desenho em outro nível.
        let salt = UInt64(options.difficulty.rawValue) << 56
            ^ UInt64(options.size.rawValue) << 48 ^ (options.diagonals ? 1 << 47 : 0)
        var seeds = SeededGenerator(seed: seed ^ salt)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let state = try attempt(options, random: &random) { return state }
        }
    }

    private static func attempt(_ options: SudokuOptions, random: inout SeededGenerator) throws -> SudokuState? {
        let grid = SudokuGrid.shared(side: options.size.rawValue, diagonals: options.diagonals)
        guard let solution = filled(grid, random: &random) else { return nil }
        let level = options.difficulty
        // No fácil sobram mais números, para o jogo não virar uma caça.
        let floor = level == .easy ? (grid.side == 9 ? 36 : 17) : 0

        var givens = solution
        var count = grid.cellCount
        // Tira os números aos pares, simétricos pelo centro, enquanto o nível ainda resolve.
        // Continuar dedutível já prova a solução única, porque cada dedução vale em todas as soluções.
        for i in random.shuffled(0..<(grid.cellCount + 1) / 2) {
            try Task.checkCancellation()
            let mirror = grid.cellCount - 1 - i
            let removed = i == mirror ? 1 : 2
            guard count - removed >= floor else { continue }
            var next = givens
            next[i] = 0
            next[mirror] = 0
            if solves(grid, next, upTo: level) {
                givens = next
                count -= removed
            }
        }

        // O nível anterior precisa deixar ao menos um sexto das casas em aberto.
        if level > .easy, let previous = SudokuDifficulty(rawValue: level.rawValue - 1) {
            var candidates = SudokuCandidates(grid: grid, values: givens)
            candidates.solve(upTo: previous)
            guard candidates.openCount * 6 >= grid.cellCount else { return nil }
        }
        // Conferência final pela busca completa, que não depende das técnicas.
        guard SudokuSearch.solutions(grid: grid, values: givens) == .unique(solution) else { return nil }
        return SudokuState(side: grid.side, diagonals: grid.hasDiagonals, givens: givens)
    }

    static func solves(_ grid: SudokuGrid, _ values: [Int], upTo level: SudokuDifficulty) -> Bool {
        var candidates = SudokuCandidates(grid: grid, values: values)
        candidates.solve(upTo: level)
        return candidates.isSolved
    }

    /// Um tabuleiro completo sorteado, ou `nil` se o sorteio se enroscar (quase nunca).
    private static func filled(_ grid: SudokuGrid, random: inout SeededGenerator) -> [Int]? {
        var budget = 20_000
        func visit(_ state: SudokuCandidates) -> [Int]? {
            budget -= 1
            guard budget > 0, !state.isBroken else { return nil }
            var best = -1
            for i in state.masks.indices where state.values[i] == 0 {
                if best < 0 || state.masks[i].nonzeroBitCount < state.masks[best].nonzeroBitCount { best = i }
            }
            if best < 0 { return state.values }
            for d in random.shuffled(state.masks[best].digits) {
                var next = state
                next.apply(SudokuStep(.nakedSingle, place: best, digit: d, pattern: [best], digits: .digit(d)))
                if let done = visit(next) { return done }
            }
            return nil
        }
        return visit(SudokuCandidates(grid: grid, values: Array(repeating: 0, count: grid.cellCount)))
    }
}
