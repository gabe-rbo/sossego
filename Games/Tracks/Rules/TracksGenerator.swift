import SuiteCore

enum TracksGenerator {
    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: TracksOptions, seed: UInt64) throws -> TracksBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options: options, random: &random) { return board }
        }
    }

    private static func attempt(options: TracksOptions, random: inout SeededGenerator) throws -> TracksBoard? {
        let side = options.size.rawValue, difficulty = options.difficulty
        guard let full = line(GridSize(rows: side, columns: side), random: &random) else { return nil }
        var givens = full.givens
        func undecided(_ level: TracksDifficulty) -> Int { TracksSolver.undecided(full.with(givens: givens), upTo: level)! }

        // Apaga os trechos que não fazem falta. Continuar dedutível já prova que a solução é única, porque cada dedução
        // vale em todas as soluções. No difícil, para quando o raciocínio médio já deixa um terço das passagens em aberto:
        // ir até o mínimo pediria suposições demais, uma atrás da outra.
        for cell in random.shuffled(givens.indices) where givens[cell] != nil {
            try Task.checkCancellation()
            if difficulty == .hard, undecided(.medium) * 3 >= full.edgeCount { break }
            let piece = givens[cell]
            givens[cell] = nil
            if undecided(difficulty) > 0 { givens[cell] = piece }
        }

        // O nível anterior precisa parar cedo o bastante para que o raciocínio novo faça diferença.
        if let easier = TracksDifficulty(rawValue: difficulty.rawValue - 1), undecided(easier) * 6 < full.edgeCount { return nil }
        // Conferência final: a busca completa, que não usa as técnicas dos níveis médio e difícil.
        let board = full.with(givens: givens)
        guard case .unique = TracksSolver.solutions(of: board) else { return nil }
        return board
    }

    /// Uma linha sinuosa da esquerda até o alto, com todos os trechos à vista.
    ///
    /// Começa com um caminho em L e abre desvios: troca um passo por três, dando a volta por duas casas livres.
    private static func line(_ size: GridSize, random: inout SeededGenerator) -> TracksBoard? {
        let entryRow = size.rows / 3 + random.int(below: size.rows - size.rows / 3)
        let exitColumn = size.columns / 3 + random.int(below: size.columns - size.columns / 3)
        var path = (0...exitColumn).map { GridPoint(entryRow, $0) } + (0..<entryRow).reversed().map { GridPoint($0, exitColumn) }
        var used = Set(path)
        let target = size.count * (45 + random.int(below: 15)) / 100
        for _ in 0..<size.count * 30 where path.count < target {
            let index = random.int(below: path.count - 1)
            let (a, b) = (path[index], path[index + 1])
            // Para um dos dois lados do passo.
            let side: GridDirection = a.row == b.row ? (random.chance(1, in: 2) ? .up : .down) : (random.chance(1, in: 2) ? .left : .right)
            let detour = [a.moved(side), b.moved(side)]
            guard detour.allSatisfy({ size.contains($0) && !used.contains($0) }) else { continue }
            path.insert(contentsOf: detour, at: index + 1)
            used.formUnion(detour)
        }
        guard path.count >= target else { return nil }
        let rowClues = (0..<size.rows).map { row in path.count { $0.row == row } }
        let columnClues = (0..<size.columns).map { column in path.count { $0.column == column } }
        // Uma fileira vazia não dá o que pensar.
        guard !rowClues.contains(0), !columnClues.contains(0) else { return nil }

        var givens: [TracksPiece?] = Array(repeating: nil, count: size.count)
        let route = [GridPoint(entryRow, -1)] + path + [GridPoint(-1, exitColumn)]
        for (index, cell) in path.enumerated() {
            givens[size.index(cell)] = TracksPiece(Set(GridDirection.allCases.filter {
                [route[index], route[index + 2]].contains(cell.moved($0))
            }))
        }
        return TracksBoard(
            size: size, rowClues: rowClues, columnClues: columnClues, entryRow: entryRow, exitColumn: exitColumn, givens: givens)
    }
}
