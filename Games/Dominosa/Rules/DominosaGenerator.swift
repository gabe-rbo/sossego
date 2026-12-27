import SuiteCore

enum DominosaGenerator {
    /// Quantas trocas seguidas sem melhora antes de recomeçar do zero.
    private static let patience = 150

    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: DominosaOptions, seed: UInt64) throws -> DominosaBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options: options, random: &random) { return board }
        }
    }

    /// Espalha os dominós ao acaso e troca os números de alguns enquanto o raciocínio não vai até o fim.
    private static func attempt(options: DominosaOptions, random: inout SeededGenerator) throws -> DominosaBoard? {
        let highest = options.size.rawValue
        let tiles = tiling(rows: highest + 1, columns: highest + 2, random: &random)
        let blank = DominosaBoard(highest: highest, numbers: Array(repeating: 0, count: tiles.count * 2))!
        var pairs = random.shuffled(blank.pairs).map { random.chance(1, in: 2) ? [$0.low, $0.high] : [$0.high, $0.low] }
        func board(_ pairs: [[Int]]) -> DominosaBoard {
            var numbers = blank.numbers
            for (tile, pair) in zip(tiles, pairs) { for (cell, number) in zip(tile, pair) { numbers[cell] = number } }
            return DominosaBoard(highest: highest, numbers: numbers)!
        }

        /// O que falta para virar um bom tabuleiro, e as peças em que vale a pena mexer.
        func flaws(_ board: DominosaBoard) -> (count: Int, spots: [Int]) {
            let structure = DominosaPosition.Structure(board)
            // Os números vêm de uma solução: não há absurdo a achar.
            var position = DominosaPosition(structure)
            _ = position.deduceAll(upTo: options.difficulty)
            if position.openCount > 0 {
                let decided = Set(position.marks.indices.filter { position.marks[$0] == .domino }.flatMap { structure.ends[$0] })
                return (position.openCount + board.numbers.count, tiles.indices.filter { !decided.contains(tiles[$0][0]) })
            }
            // O nível anterior precisa parar cedo o bastante para que o raciocínio novo faça diferença.
            guard let easier = DominosaDifficulty(rawValue: options.difficulty.rawValue - 1) else { return (0, []) }
            var previous = DominosaPosition(structure)
            _ = previous.deduceAll(upTo: easier)
            return (max(0, (board.numbers.count + 5) / 6 - previous.openCount), Array(tiles.indices))
        }

        var current = flaws(board(pairs)), idle = 0
        while current.count > 0 {
            try Task.checkCancellation()
            guard idle < patience else { return nil }
            var changed = pairs
            let spot = random.element(of: current.spots)!, other = random.int(below: tiles.count)
            changed.swapAt(spot, other)
            if random.chance(1, in: 2) { changed[spot].reverse() }
            if random.chance(1, in: 2) { changed[other].reverse() }
            let next = flaws(board(changed))
            idle = next.count < current.count ? 0 : idle + 1
            if next.count <= current.count { (pairs, current) = (changed, next) }
        }

        // Conferência final: a busca completa, que não usa as técnicas dos níveis médio e difícil.
        let result = board(pairs)
        guard case .unique = DominosaSolver.solutions(of: result) else { return nil }
        return result
    }

    /// Cobre o tabuleiro com peças de duas casas: começa com todas deitadas ou em pé e gira muitos pares ao acaso.
    private static func tiling(rows: Int, columns: Int, random: inout SeededGenerator) -> [[Int]] {
        // Um dos lados é sempre par.
        var partner: [Int] = (0..<rows * columns).map { cell in
            columns % 2 == 0 ? cell ^ 1 : (cell / columns) % 2 == 0 ? cell + columns : cell - columns
        }
        for _ in 0..<rows * columns * 20 {
            // Em um quadrado de quatro casas com duas peças paralelas, elas podem girar.
            let corner = random.int(below: rows - 1) * columns + random.int(below: columns - 1)
            let (right, below, across) = (corner + 1, corner + columns, corner + columns + 1)
            if partner[corner] == right, partner[below] == across {
                (partner[corner], partner[below], partner[right], partner[across]) = (below, corner, across, right)
            } else if partner[corner] == below, partner[right] == across {
                (partner[corner], partner[right], partner[below], partner[across]) = (right, corner, across, below)
            }
        }
        return partner.indices.filter { partner[$0] > $0 }.map { [$0, partner[$0]] }
    }
}
