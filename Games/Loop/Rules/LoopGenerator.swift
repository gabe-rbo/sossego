import SuiteCore

enum LoopGenerator {
    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: LoopOptions, seed: UInt64) throws -> LoopBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options: options, random: &random) { return board }
        }
    }

    private static func attempt(options: LoopOptions, random: inout SeededGenerator) throws -> LoopBoard? {
        let size = GridSize(rows: options.size.rawValue, columns: options.size.rawValue)
        let inside = region(size, random: &random)
        func isInside(_ p: GridPoint) -> Bool { size.contains(p) && inside[size.index(p)] }
        var clues: [Int?] = size.points.map { cell in
            GridDirection.allCases.count { isInside(cell.moved($0)) != isInside(cell) }
        }

        // Apaga números enquanto o tabuleiro continuar solúvel. Os níveis mais simples vão primeiro, porque são
        // rápidos e já tiram a maior parte.
        for level in LoopDifficulty.allCases where level <= options.difficulty {
            guard isSolvable(size, clues, upTo: level) else { continue }
            for cell in random.shuffled(clues.indices) where clues[cell] != nil {
                try Task.checkCancellation()
                let clue = clues[cell]
                clues[cell] = nil
                if !isSolvable(size, clues, upTo: level) { clues[cell] = clue }
            }
        }

        let board = LoopBoard(size: size, clues: clues)!
        // Tudo deduzido já prova que a solução é única. A busca completa precisa concordar e achar o contorno sorteado.
        let contour = Set((0..<board.edgeCount).filter { edge in
            let (corner, _) = board.ends(of: edge)
            let other = corner.moved(board.isHorizontal(edge) ? .up : .left)
            return isInside(corner) != isInside(other)
        })
        guard isDemanding(board, options.difficulty),
              LoopSolver.difficulty(of: board) == options.difficulty,
              LoopSolver.solutions(of: board) == .unique(contour)
        else { return nil }
        return board
    }

    private static func isSolvable(_ size: GridSize, _ clues: [Int?], upTo difficulty: LoopDifficulty) -> Bool {
        var position = LoopPosition(LoopBoard(size: size, clues: clues)!)
        return position.deduceAll(upTo: difficulty) && position.isComplete
    }

    /// O nível anterior precisa deixar em aberto ao menos um sexto dos traços.
    private static func isDemanding(_ board: LoopBoard, _ difficulty: LoopDifficulty) -> Bool {
        guard let easier = LoopDifficulty(rawValue: difficulty.rawValue - 1) else { return true }
        var position = LoopPosition(board)
        return position.deduceAll(upTo: easier) && position.undecided * 6 >= board.edgeCount
    }

    /// Cresce uma região sem buracos e sem pedaços que se toquem só pela quina. O contorno dela é um único laço.
    private static func region(_ size: GridSize, random: inout SeededGenerator) -> [Bool] {
        var inside = Array(repeating: false, count: size.count)
        inside[size.index(random.element(of: size.points)!)] = true
        var area = 1
        let target = size.count * (50 + random.int(below: 11)) / 100

        /// As oito casas em volta, em ordem.
        func ring(_ p: GridPoint) -> [Bool] {
            [(-1, 0), (-1, 1), (0, 1), (1, 1), (1, 0), (1, -1), (0, -1), (-1, -1)].map { row, column in
                let next = GridPoint(p.row + row, p.column + column)
                return size.contains(next) && inside[size.index(next)]
            }
        }
        while area < target {
            var grew = false
            for cell in random.shuffled(size.points) where area < target && !inside[size.index(cell)] {
                let ring = ring(cell)
                let sides = [0, 2, 4, 6].count { ring[$0] }
                // Um só trecho da região em volta: juntar a casa não fecha buraco nem encosta quina com quina.
                guard sides > 0, (0..<8).count(where: { ring[$0] != ring[($0 + 1) % 8] }) == 2 else { continue }
                // Braços finos deixam o contorno mais sinuoso.
                guard sides == 1 || random.chance(1, in: 6) else { continue }
                inside[size.index(cell)] = true
                area += 1
                grew = true
            }
            if !grew { break }
        }
        return inside
    }
}
