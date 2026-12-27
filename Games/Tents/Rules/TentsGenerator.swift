import SuiteCore

enum TentsGenerator {
    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: TentsOptions, seed: UInt64) throws -> TentsBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = attempt(options: options, random: &random) { return board }
        }
    }

    private static func attempt(options: TentsOptions, random: inout SeededGenerator) -> TentsBoard? {
        let side = options.size.rawValue
        guard let board = camp(GridSize(rows: side, columns: side), random: &random) else { return nil }
        // Do mais barato para o mais caro. Resolver por dedução já prova que a solução é única.
        // O nível anterior precisa parar cedo o bastante para que o raciocínio novo faça diferença.
        if let easier = TentsDifficulty(rawValue: options.difficulty.rawValue - 1),
           TentsSolver.undecided(board, upTo: easier)! * 6 < side * side { return nil }
        guard TentsSolver.undecided(board, upTo: options.difficulty) == 0,
              // Conferência final: a busca completa, que não usa as técnicas dos níveis médio e difícil.
              case .unique = TentsSolver.solutions(of: board)
        else { return nil }
        return board
    }

    /// Uma árvore a cada cinco casas, cada uma com a sua barraca.
    private static func camp(_ size: GridSize, random: inout SeededGenerator) -> TentsBoard? {
        let blank = TentsBoard(
            size: size, trees: Array(repeating: false, count: size.count),
            rowClues: Array(repeating: 0, count: size.rows), columnClues: Array(repeating: 0, count: size.columns))!
        var tents: Set<Int> = [], trees = blank.trees, left = size.count / 5
        for cell in random.shuffled(0..<size.count) where left > 0 {
            guard !trees[cell], blank.around(cell).allSatisfy({ !tents.contains($0) }),
                  let tree = random.element(of: blank.beside(cell).filter { !trees[$0] })
            else { continue }
            tents.insert(cell)
            trees[tree] = true
            left -= 1
        }
        guard left == 0 else { return nil }
        let places = tents.map(size.point)
        return TentsBoard(
            size: size, trees: trees,
            rowClues: (0..<size.rows).map { row in places.count { $0.row == row } },
            columnClues: (0..<size.columns).map { column in places.count { $0.column == column } })
    }
}
