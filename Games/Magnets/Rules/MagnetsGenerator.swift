import SuiteCore

enum MagnetsGenerator {
    /// Quantas trocas seguidas sem melhora antes de recomeçar do zero.
    private static let patience = 60

    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: MagnetsOptions, seed: UInt64) throws -> MagnetsBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options, random: &random) { return board }
        }
    }

    private static func attempt(_ options: MagnetsOptions, random: inout SeededGenerator) throws -> MagnetsBoard? {
        let difficulty = options.difficulty
        let size = GridSize(rows: options.size.rawValue, columns: options.size.rawValue)
        let partner = tiling(size, random: &random)
        let none = [Int?](repeating: nil, count: size.rows + size.columns)
        let blank = MagnetsBoard(size: size, partner: partner, plus: none, minus: none)!
        let outsiders = blank.outsiders
        var marks = Array(repeating: MagnetsMark.neutral, count: blank.tiles.count)

        func fits(_ mark: MagnetsMark, _ tile: Int) -> Bool {
            blank.tiles[tile].cells.allSatisfy { cell in
                let pole = mark.pole(isFirst: blank.tiles[tile].first == cell)
                return pole == nil || !outsiders[cell].contains { other in
                    let index = blank.tileOf[other]
                    return marks[index].pole(isFirst: blank.tiles[index].first == other) == pole
                }
            }
        }
        /// Sorteia o conteúdo de uma peça, respeitando as vizinhas. De cada quatro, uma fica neutra de saída.
        func fill(_ tile: Int) {
            marks[tile] = .neutral
            guard !random.chance(1, in: 4) else { return }
            marks[tile] = random.shuffled([MagnetsMark.forward, .backward]).first { fits($0, tile) } ?? .neutral
        }
        func board() -> MagnetsBoard {
            let state = MagnetsState(board: blank, marks: marks)!
            func clues(_ pole: MagnetsPole) -> [Int?] {
                (0..<blank.lineCount).map { line in blank.cells(ofLine: line).count { state.pole(at: $0) == pole } }
            }
            return MagnetsBoard(size: size, partner: partner, plus: clues(.plus), minus: clues(.minus))!
        }
        func position(_ board: MagnetsBoard, _ level: MagnetsDifficulty) -> MagnetsPosition {
            // As contas vêm de uma solução: não há absurdo a achar.
            var position = MagnetsPosition(board)
            _ = position.deduceAll(upTo: level)
            return position
        }

        for tile in random.shuffled(marks.indices) { fill(tile) }
        // Sorteia de novo as peças onde o raciocínio para, até ele chegar ao fim com todas as contas à vista.
        var current = position(board(), difficulty), idle = 0
        while current.openCount > 0 {
            try Task.checkCancellation()
            guard idle < patience else { return nil }
            let before = marks
            let open = marks.indices.filter { !current.marks[$0].isDecided }
            for tile in random.shuffled(open).prefix(2) { fill(tile) }
            let next = position(board(), difficulty)
            idle = next.openCount < current.openCount ? 0 : idle + 1
            if next.openCount <= current.openCount { current = next } else { marks = before }
        }

        var result = board()
        // Do médio em diante, esconde as contas que não fazem falta. Continuar dedutível já prova que a solução é única, porque
        // cada dedução vale em todas as soluções. No difícil, para quando o raciocínio médio já deixa um terço das peças em
        // aberto: ir até o mínimo pediria suposições demais, uma atrás da outra.
        if difficulty > .easy {
            for index in random.shuffled(0..<result.lineCount * 2) {
                try Task.checkCancellation()
                if difficulty == .hard, position(result, .medium).openCount * 3 >= marks.count { break }
                var plus = result.plus, minus = result.minus
                if index < result.lineCount { plus[index] = nil } else { minus[index - result.lineCount] = nil }
                let trial = MagnetsBoard(size: size, partner: partner, plus: plus, minus: minus)!
                if position(trial, difficulty).openCount == 0 { result = trial }
            }
        }

        // Ao menos um terço das peças tem ímã, senão sobra pouco a descobrir.
        guard marks.count(where: { $0 != .neutral }) * 3 >= marks.count else { return nil }
        // O nível anterior precisa parar cedo o bastante para que o raciocínio novo faça diferença.
        if let easier = MagnetsDifficulty(rawValue: difficulty.rawValue - 1), position(result, easier).openCount * 6 < marks.count { return nil }
        // Conferência final: a busca completa, que não usa as técnicas dos níveis médio e difícil.
        guard case .unique = MagnetsSolver.solutions(of: result) else { return nil }
        return result
    }

    /// Cobre o tabuleiro com peças de duas casas: começa com todas deitadas e gira muitos pares ao acaso.
    /// Devolve, para cada casa, a outra da mesma peça.
    static func tiling(_ size: GridSize, random: inout SeededGenerator) -> [Int] {
        let columns = size.columns
        precondition(columns % 2 == 0)
        var partner = (0..<size.count).map { $0 ^ 1 }
        for _ in 0..<size.count * 20 {
            // Em um quadrado de quatro casas com duas peças paralelas, elas podem girar.
            let corner = random.int(below: size.rows - 1) * columns + random.int(below: columns - 1)
            let (right, below, across) = (corner + 1, corner + columns, corner + columns + 1)
            if partner[corner] == right, partner[below] == across {
                (partner[corner], partner[below], partner[right], partner[across]) = (below, corner, across, right)
            } else if partner[corner] == below, partner[right] == across {
                (partner[corner], partner[right], partner[below], partner[across]) = (right, corner, across, below)
            }
        }
        return partner
    }
}
