import SuiteCore

enum AkariGenerator {
    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: AkariOptions, seed: UInt64) throws -> AkariBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options: options, random: &random) { return board }
        }
    }

    private static func attempt(options: AkariOptions, random: inout SeededGenerator) throws -> AkariBoard? {
        guard let layout = layout(side: options.size.rawValue, random: &random) else { return nil }
        let full = numbered(layout, lamps: randomLamps(on: layout, random: &random))
        var constraints = AkariConstraints(full)
        guard AkariSolver.solves(constraints, upTo: options.difficulty) else { return nil }

        // Apaga cada pista que não faz falta. Continuar dedutível já prova que a solução é única,
        // porque cada dedução vale em todas as soluções.
        for i in random.shuffled(constraints.clues.indices.filter { constraints.clues[$0] != nil }) {
            try Task.checkCancellation()
            let clue = constraints.clues[i]
            constraints.clues[i] = nil
            if !AkariSolver.solves(constraints, upTo: options.difficulty) { constraints.clues[i] = clue }
        }

        // Conferência final: a busca completa, que não depende das técnicas médias e difíceis, confirma a unicidade.
        let cells = zip(full.cells, constraints.clues).map { $0 == .white ? $0 : .black(clue: $1) }
        guard let board = AkariBoard(size: full.size, cells: cells),
              AkariSolver.difficulty(of: board) == options.difficulty,
              case .unique = AkariSolver.solutions(of: board)
        else { return nil }
        return board
    }

    // MARK: Desenho

    /// As casas que ficam pretas junto com `p`: meia-volta, quarto de volta, espelho ou dois espelhos.
    private static func orbit(of p: GridPoint, side n: Int, symmetry: Int) -> [GridPoint] {
        let last = n - 1
        let halfTurn = GridPoint(last - p.row, last - p.column)
        switch symmetry {
        case 0: return [p, halfTurn]
        case 1: return [p, GridPoint(p.column, last - p.row), halfTurn, GridPoint(last - p.column, p.row)]
        case 2: return [p, GridPoint(p.row, last - p.column)]
        default: return [p, GridPoint(p.row, last - p.column), GridPoint(last - p.row, p.column), halfTurn]
        }
    }

    /// Casas pretas simétricas, sem blocos de 2 × 2 e com as brancas todas ligadas entre si.
    private static func layout(side: Int, random: inout SeededGenerator) -> AkariBoard? {
        let size = GridSize(rows: side, columns: side)
        let symmetry = random.int(below: 4)
        let target = size.count * (18 + random.int(below: 9)) / 100
        var black = Array(repeating: false, count: size.count)
        var count = 0

        func formsBlock(_ p: GridPoint) -> Bool {
            [(-1, -1), (-1, 0), (0, -1), (0, 0)].contains { offset in
                [(0, 0), (0, 1), (1, 0), (1, 1)].allSatisfy { corner in
                    let q = GridPoint(p.row + offset.0 + corner.0, p.column + offset.1 + corner.1)
                    return size.contains(q) && black[size.index(q)]
                }
            }
        }

        for p in random.shuffled(size.points) where count < target && !black[size.index(p)] {
            let cells = Set(orbit(of: p, side: side, symmetry: symmetry))
            for q in cells { black[size.index(q)] = true }
            if cells.contains(where: formsBlock) {
                for q in cells { black[size.index(q)] = false }
            } else {
                count += cells.count
            }
        }
        let board = AkariBoard(size: size, cells: black.map { $0 ? .black(clue: nil) : .white })
        return board.flatMap { isConnected($0) ? $0 : nil }
    }

    private static func isConnected(_ board: AkariBoard) -> Bool {
        guard let start = board.size.points.first(where: board.isWhite) else { return false }
        var reached: Set = [start]
        var frontier = [start]
        while let p = frontier.popLast() {
            for q in board.size.neighbors(of: p) where board.isWhite(q) && reached.insert(q).inserted {
                frontier.append(q)
            }
        }
        return reached.count == board.cells.count { $0 == .white }
    }

    // MARK: Solução e pistas

    /// Percorre as casas ao acaso e põe uma lâmpada em cada uma que ainda esteja sem luz.
    /// O resultado sempre ilumina tudo sem conflitos, e qualquer solução possível pode sair daqui.
    private static func randomLamps(on board: AkariBoard, random: inout SeededGenerator) -> Set<GridPoint> {
        var lamps: Set<GridPoint> = []
        var lit: Set<GridPoint> = []
        for p in random.shuffled(board.size.points) where board.isWhite(p) && !lit.contains(p) {
            lamps.insert(p)
            lit.insert(p)
            lit.formUnion(board.cellsSeen(from: p))
        }
        return lamps
    }

    private static func numbered(_ board: AkariBoard, lamps: Set<GridPoint>) -> AkariBoard {
        let cells = board.size.points.map { p -> AkariBoard.Cell in
            board.isWhite(p) ? .white : .black(clue: board.size.neighbors(of: p).count(where: lamps.contains))
        }
        return AkariBoard(size: board.size, cells: cells)!
    }
}
