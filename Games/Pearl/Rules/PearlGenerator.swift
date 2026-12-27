import SuiteCore

enum PearlGenerator {
    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: PearlOptions, seed: UInt64) throws -> PearlBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options: options, random: &random) { return board }
        }
    }

    private static func attempt(options: PearlOptions, random: inout SeededGenerator) throws -> PearlBoard? {
        let side = options.size.rawValue
        let size = GridSize(rows: side, columns: side)
        guard let contour = try fittedContour(size, random: &random) else { return nil }
        let loop = contour.loop
        var pearls = contour.pearls

        // Apaga pérolas enquanto o tabuleiro continuar solúvel. Os níveis mais simples vão primeiro, porque são
        // rápidos e já tiram a maior parte.
        for level in PearlDifficulty.allCases where level <= options.difficulty {
            guard isSolvable(size, pearls, upTo: level) else { continue }
            for cell in random.shuffled(pearls.indices) where pearls[cell] != nil {
                try Task.checkCancellation()
                let pearl = pearls[cell]
                pearls[cell] = nil
                if !isSolvable(size, pearls, upTo: level) { pearls[cell] = pearl }
            }
        }

        // Tudo deduzido já prova que a solução é única. A busca completa precisa concordar e achar o laço sorteado.
        let board = PearlBoard(size: size, pearls: pearls)!
        guard isDemanding(board, options.difficulty),
              PearlSolver.difficulty(of: board) == options.difficulty,
              PearlSolver.solutions(of: board) == .unique(loop)
        else { return nil }
        return board
    }

    private static func isSolvable(_ size: GridSize, _ pearls: [Pearl?], upTo difficulty: PearlDifficulty) -> Bool {
        var position = PearlPosition(PearlBoard(size: size, pearls: pearls)!)
        return position.deduceAll(upTo: difficulty) && position.isComplete
    }

    /// O nível anterior precisa deixar em aberto ao menos um sexto dos traços.
    private static func isDemanding(_ board: PearlBoard, _ difficulty: PearlDifficulty) -> Bool {
        guard let easier = PearlDifficulty(rawValue: difficulty.rawValue - 1) else { return true }
        var position = PearlPosition(board)
        return position.deduceAll(upTo: easier) && position.undecided * 6 >= board.edgeCount
    }

    // MARK: O laço

    /// O laço é o contorno de uma região dos espaços entre quatro casas. Cada casa é um canto possível desse contorno.
    private struct Contour {
        let blank: PearlBoard
        let spaces: GridSize
        var inside: [Bool]

        private func isInside(_ row: Int, _ column: Int) -> Bool {
            let p = GridPoint(row, column)
            return spaces.contains(p) && inside[spaces.index(p)]
        }

        var loop: Set<Int> {
            Set((0..<blank.edgeCount).filter { edge in
                let (a, b) = blank.ends(of: edge)
                return isInside(a.row, a.column)
                    != (a.row == b.row ? isInside(a.row - 1, a.column) : isInside(a.row, a.column - 1))
            })
        }

        /// Todas as pérolas que o laço admite.
        var pearls: [Pearl?] {
            let loop = loop
            let exits = blank.size.points.map { cell in
                GridDirection.allCases.filter { blank.edge(from: cell, $0).map(loop.contains) == true }
            }
            func isStraight(_ exits: [GridDirection]) -> Bool { exits.count == 2 && exits[0] == exits[1].opposite }
            return blank.size.points.map { cell in
                let ways = exits[blank.size.index(cell)]
                guard ways.count == 2 else { return nil }
                let straight = ways.count { isStraight(exits[blank.size.index(cell.moved($0))]) }
                return isStraight(ways) ? (straight < 2 ? .white : nil) : straight == 2 ? .black : nil
            }
        }

        /// Se trocar o espaço de lado mantém a região inteira e sem buracos: há um só trecho dela em volta.
        func canFlip(_ space: GridPoint) -> Bool {
            let ring = PearlGenerator.ring(space, spaces, inside)
            return [0, 2, 4, 6].contains { ring[$0] } && (0..<8).count { ring[$0] != ring[($0 + 1) % 8] } == 2
        }
    }

    /// Muda o contorno aos poucos até que as pérolas dele, todas à vista, resolvam o tabuleiro pelo raciocínio fácil.
    /// Sortear contornos até acertar levaria muito mais tempo nos tabuleiros grandes.
    private static func fittedContour(_ size: GridSize, random: inout SeededGenerator) throws -> Contour? {
        let spaces = GridSize(rows: size.rows - 1, columns: size.columns - 1)
        var contour = Contour(
            blank: PearlBoard(size: size, pearls: Array(repeating: nil, count: size.count))!, spaces: spaces,
            inside: region(spaces, random: &random))

        func undecided(_ contour: Contour) -> [Int] {
            var position = PearlPosition(PearlBoard(size: size, pearls: contour.pearls)!)
            guard position.deduceAll(upTo: .easy) else { return [] }
            return (0..<contour.blank.edgeCount).filter(position.isOpen)
        }
        var open = undecided(contour)
        var patience = 0
        while let edge = random.element(of: open) {
            try Task.checkCancellation()
            guard patience < 200 else { return nil }
            // Mexe perto de um traço em aberto.
            let (cell, _) = contour.blank.ends(of: edge)
            let space = GridPoint(cell.row - 2 + random.int(below: 4), cell.column - 2 + random.int(below: 4))
            guard spaces.contains(space), contour.canFlip(space) else { continue }
            var next = contour
            next.inside[spaces.index(space)].toggle()
            let rest = undecided(next)
            patience = rest.count < open.count ? 0 : patience + 1
            if rest.count <= open.count { (contour, open) = (next, rest) }
        }
        return contour
    }

    /// Os oito espaços em volta, em ordem.
    private static func ring(_ p: GridPoint, _ size: GridSize, _ inside: [Bool]) -> [Bool] {
        [(-1, 0), (-1, 1), (0, 1), (1, 1), (1, 0), (1, -1), (0, -1), (-1, -1)].map { row, column in
            let next = GridPoint(p.row + row, p.column + column)
            return size.contains(next) && inside[size.index(next)]
        }
    }

    /// Cresce uma região sem buracos e sem pedaços que se toquem só pela quina. O contorno dela é um único laço.
    private static func region(_ size: GridSize, random: inout SeededGenerator) -> [Bool] {
        var inside = Array(repeating: false, count: size.count)
        inside[size.index(random.element(of: size.points)!)] = true
        var area = 1
        let target = size.count * (50 + random.int(below: 11)) / 100

        while area < target {
            var grew = false
            for cell in random.shuffled(size.points) where area < target && !inside[size.index(cell)] {
                let ring = ring(cell, size, inside)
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
