import GraphKit
import SuiteCore

enum PalisadeGenerator {
    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: PalisadeOptions, seed: UInt64) throws -> PalisadeBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options: options, random: &random) { return board }
        }
    }

    private static func attempt(options: PalisadeOptions, random: inout SeededGenerator) throws -> PalisadeBoard? {
        let side = options.size.rawValue, difficulty = options.difficulty
        guard let full = try fittedBoard(GridSize(rows: side, columns: side), regionSize: side, random: &random) else { return nil }
        let edges = side * (side - 1) * 2
        var clues = full.clues
        func undecided(_ level: PalisadeDifficulty) -> Int { PalisadeSolver.undecided(full.with(clues: clues), upTo: level)!.count }

        // Apaga os números que não fazem falta. Continuar dedutível já prova que a solução é única, porque cada dedução
        // vale em todas as soluções. No difícil, enxuga primeiro com o raciocínio médio e para quando ele já deixa um
        // terço dos traços em aberto: ir até o mínimo pediria suposições demais, uma atrás da outra.
        for level in difficulty == .hard ? [.medium, .hard] : [difficulty] {
            for cell in random.shuffled(clues.indices) where clues[cell] != nil {
                try Task.checkCancellation()
                if level == .hard, undecided(.medium) * 3 >= edges { break }
                let clue = clues[cell]
                clues[cell] = nil
                if undecided(level) > 0 { clues[cell] = clue }
            }
        }

        // O nível anterior precisa parar cedo o bastante para que o raciocínio novo faça diferença.
        if let easier = PalisadeDifficulty(rawValue: difficulty.rawValue - 1), undecided(easier) * 6 < edges { return nil }
        // Conferência final: a busca completa, que não usa as técnicas dos níveis médio e difícil.
        let board = full.with(clues: clues)
        guard case .unique = PalisadeSolver.solutions(of: board) else { return nil }
        return board
    }

    // MARK: As regiões

    /// Mexe nas regiões aos poucos até que os números delas, todos à vista, resolvam o tabuleiro pelo raciocínio fácil.
    private static func fittedBoard(_ size: GridSize, regionSize: Int, random: inout SeededGenerator) throws -> PalisadeBoard? {
        let blank = PalisadeBoard(size: size, regionSize: regionSize, clues: Array(repeating: nil, count: size.count))!
        func board(_ regions: [Int]) -> PalisadeBoard {
            blank.with(clues: size.points.map { cell in
                blank.edges(around: cell).count { edge in
                    blank.cells(beside: edge).map { regions[size.index($0.0)] != regions[size.index($0.1)] } ?? true
                }
            })
        }
        /// As duas regiões de um traço, se forem duas.
        func pair(_ edge: Int, _ regions: [Int]) -> (Int, Int)? {
            guard let (a, b) = blank.cells(beside: edge) else { return nil }
            let (first, second) = (regions[size.index(a)], regions[size.index(b)])
            return first == second ? nil : (first, second)
        }

        // Começa com as casas em fila e mistura.
        var regions = (0..<size.count).map { $0 / regionSize }
        for _ in 0..<size.count * 2 {
            if let (a, b) = pair(random.int(below: blank.edgeCount), regions) { regions = recombined(regions, a, b, size, &random) }
        }
        var open = PalisadeSolver.undecided(board(regions), upTo: .easy)!
        var patience = 0
        while let edge = random.element(of: open) {
            try Task.checkCancellation()
            patience += 1
            guard patience < 150 else { return nil }
            // Mexe em duas regiões vizinhas perto de um traço em aberto.
            let (corner, _) = blank.ends(of: edge)
            let near = GridPoint(corner.row - 1 + random.int(below: 3), corner.column - 1 + random.int(below: 3))
            guard size.contains(near), let side = random.element(of: blank.edges(around: near)), let (a, b) = pair(side, regions)
            else { continue }
            let next = recombined(regions, a, b, size, &random)
            let rest = PalisadeSolver.undecided(board(next), upTo: .easy)!
            if rest.count < open.count { patience = 0 }
            if rest.count <= open.count { (regions, open) = (next, rest) }
        }
        return board(regions)
    }

    /// Junta duas regiões vizinhas e as separa de novo: sorteia uma árvore que liga todas as casas e corta o ramo que deixa
    /// metade de cada lado. Se a árvore não tem esse corte, nada muda.
    private static func recombined(_ regions: [Int], _ a: Int, _ b: Int, _ size: GridSize, _ random: inout SeededGenerator) -> [Int] {
        let cells = regions.indices.filter { regions[$0] == a || regions[$0] == b }
        let links = cells.flatMap { cell in
            [GridDirection.right, .down].compactMap { direction -> (Int, Int)? in
                let next = size.point(cell).moved(direction)
                guard size.contains(next), [a, b].contains(regions[size.index(next)]) else { return nil }
                return (cell, size.index(next))
            }
        }
        var groups = DisjointSets(count: size.count), tree: [Int: [Int]] = [:]
        for (x, y) in random.shuffled(links) where groups.join(x, y) {
            tree[x, default: []].append(y)
            tree[y, default: []].append(x)
        }
        // Percorre a árvore da primeira casa para fora e soma os ramos na volta.
        var order = [cells[0]], parent = [cells[0]: cells[0]], next = 0
        while next < order.count {
            for other in tree[order[next]]! where parent[other] == nil {
                parent[other] = order[next]
                order.append(other)
            }
            next += 1
        }
        var weight: [Int: Int] = [:]
        for cell in order.reversed() {
            weight[cell, default: 0] += 1
            if parent[cell]! != cell { weight[parent[cell]!, default: 0] += weight[cell]! }
        }
        guard let cut = random.element(of: order.filter { weight[$0] == cells.count / 2 }) else { return regions }
        var result = regions, branch: Set = [cut]
        for cell in order where cell != cut && branch.contains(parent[cell]!) { branch.insert(cell) }
        for cell in cells { result[cell] = branch.contains(cell) ? a : b }
        return result
    }
}
