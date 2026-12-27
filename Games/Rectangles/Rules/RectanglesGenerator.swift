import SuiteCore

enum RectanglesGenerator {
    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: RectanglesOptions, seed: UInt64) throws -> RectanglesBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options: options, random: &random) { return board }
        }
    }

    private static func attempt(options: RectanglesOptions, random: inout SeededGenerator) throws -> RectanglesBoard? {
        let side = options.size.rawValue, difficulty = options.difficulty
        let size = GridSize(rows: side, columns: side)
        guard let pieces = tiling(size, random: &random) else { return nil }
        var places = pieces.map { random.element(of: $0.points)! }
        func board() -> RectanglesBoard {
            var numbers: [Int?] = Array(repeating: nil, count: size.count)
            for (piece, place) in zip(pieces, places) { numbers[size.index(place)] = piece.area }
            return RectanglesBoard(size: size, numbers: numbers)!
        }

        // Troca de casa os números dos retângulos que o raciocínio não decide, enquanto isso não piora.
        var best = RectanglesSolver.reach(board(), upTo: difficulty)!
        var patience = 25
        while !best.isComplete {
            try Task.checkCancellation()
            guard patience > 0 else { return nil }
            patience -= 1
            let done = Set(best.placed.compactMap(\.self))
            let index = random.element(of: pieces.indices.filter { !done.contains(pieces[$0]) })!
            let old = places[index]
            places[index] = random.element(of: pieces[index].points)!
            let next = RectanglesSolver.reach(board(), upTo: difficulty)!
            if next.freeCount < best.freeCount { patience = 25 }
            if next.freeCount <= best.freeCount { best = next } else { places[index] = old }
        }

        let result = board()
        // O nível anterior precisa parar cedo o bastante para que o raciocínio novo faça diferença.
        if let easier = RectanglesDifficulty(rawValue: difficulty.rawValue - 1),
           RectanglesSolver.reach(result, upTo: easier)!.freeCount * 6 < size.count { return nil }
        // Conferência final: a busca completa, que não usa as técnicas dos níveis médio e difícil.
        guard case .unique = RectanglesSolver.solutions(of: result) else { return nil }
        return result
    }

    /// Cobre o papel com retângulos ao acaso. Falha se sobra uma casa sozinha: um 1 não tem graça.
    private static func tiling(_ size: GridSize, random: inout SeededGenerator) -> [RectanglesPiece]? {
        var pieces: [RectanglesPiece] = [], isFree = Array(repeating: true, count: size.count)
        func canHold(_ piece: RectanglesPiece) -> Bool {
            piece.fits(in: size) && piece.points.allSatisfy { isFree[size.index($0)] }
        }
        for cell in random.shuffled(size.points) where isFree[size.index(cell)] {
            var options: [RectanglesPiece] = []
            for rows in 1...6 {
                for columns in 1...6 where rows * columns > 1 && rows * columns <= size.columns + 3 {
                    for up in 0..<rows {
                        for left in 0..<columns {
                            let piece = RectanglesPiece(row: cell.row - up, column: cell.column - left, rows: rows, columns: columns)
                            if canHold(piece) { options.append(piece) }
                        }
                    }
                }
            }
            // Das opções, a maior de três sorteadas: as grandes são poucas e quase nunca sairiam.
            if let piece = (0..<3).compactMap({ _ in random.element(of: options) }).max(by: { $0.area < $1.area }) {
                pieces.append(piece)
                for point in piece.points { isFree[size.index(point)] = false }
                continue
            }
            // Casa sem saída: estica uma fila de uma casa de largura que termine nela.
            guard let index = pieces.firstIndex(where: { piece in
                let grown = RectanglesPiece(from: GridPoint(min(piece.row, cell.row), min(piece.column, cell.column)), to: GridPoint(
                    max(piece.row + piece.rows - 1, cell.row), max(piece.column + piece.columns - 1, cell.column)))
                return grown.area == piece.area + 1
            }) else { return nil }
            let piece = pieces[index]
            pieces[index] = RectanglesPiece(from: GridPoint(min(piece.row, cell.row), min(piece.column, cell.column)), to: GridPoint(
                max(piece.row + piece.rows - 1, cell.row), max(piece.column + piece.columns - 1, cell.column)))
            isFree[size.index(cell)] = false
        }
        return pieces
    }
}
