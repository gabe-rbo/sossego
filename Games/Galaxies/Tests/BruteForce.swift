import GalaxiesRules
import SuiteCore

/// Referência independente do solucionador: para cada ponto, testa todos os conjuntos simétricos de casas e guarda os
/// que ficam em um só pedaço. Depois combina um conjunto por ponto até cobrir o tabuleiro sem sobreposição.
enum BruteForce {
    /// Todas as soluções, cada uma com a galáxia de cada casa.
    static func solutions(of board: GalaxiesBoard) -> [[Int]] {
        precondition(board.size.count <= 25)
        let shapes = board.dots.map { shapes(around: $0, board.size) }
        let everything = UInt32(1) << UInt32(board.size.count) &- 1
        var found: [[Int]] = []

        func combine(_ chosen: [UInt32], _ covered: UInt32) {
            guard chosen.count < shapes.count else {
                if covered == everything {
                    found.append((0..<board.size.count).map { cell in chosen.firstIndex { $0 >> UInt32(cell) & 1 == 1 }! })
                }
                return
            }
            for shape in shapes[chosen.count] where shape & covered == 0 { combine(chosen + [shape], covered | shape) }
        }
        combine([], 0)
        return found
    }

    /// Os conjuntos simétricos e inteiros que contêm todas as casas tocadas pelo ponto.
    private static func shapes(around dot: GridPoint, _ size: GridSize) -> [UInt32] {
        // Cada par de casas opostas entra ou sai junto.
        var pairs: Set<UInt32> = []
        var needed: UInt32 = 0
        for cell in size.points {
            let other = GridPoint(dot.row - cell.row, dot.column - cell.column)
            guard size.contains(other) else { continue }
            let pair = UInt32(1) << UInt32(size.index(cell)) | UInt32(1) << UInt32(size.index(other))
            pairs.insert(pair)
            let touches = abs(2 * cell.row - dot.row) <= 1 && abs(2 * cell.column - dot.column) <= 1
            if touches { needed |= pair }
        }
        let list = pairs.sorted()
        return (0..<1 << list.count).compactMap { choice in
            let shape = list.indices.reduce(UInt32(0)) { choice >> $1 & 1 == 1 ? $0 | list[$1] : $0 }
            return shape & needed == needed && isWhole(shape, size) ? shape : nil
        }
    }

    /// Espalha a partir da primeira casa, sem deixar passar de uma linha para a outra pela borda.
    private static func isWhole(_ shape: UInt32, _ size: GridSize) -> Bool {
        let columns = UInt32(size.columns)
        let leftEdge = (0..<size.rows).reduce(UInt32(0)) { $0 | 1 << (UInt32($1) * columns) }
        var reached = shape & (~shape + 1)
        while true {
            let toRight = reached << 1 & ~leftEdge, toLeft = (reached & ~leftEdge) >> 1
            let next = (reached | toRight | toLeft | reached << columns | reached >> columns) & shape
            if next == reached { return reached == shape }
            reached = next
        }
    }
}

/// Tabuleiros pequenos ao acaso com todas as suas soluções. Pontos soltos quase nunca têm solução, então a maioria
/// nasce de uma divisão válida, às vezes com um ponto fora do lugar.
struct RandomBoards {
    var random: SeededGenerator
    var shapes = [(1, 4), (2, 3), (3, 3), (3, 4), (4, 3), (4, 4), (4, 5), (5, 4), (5, 5)]

    init(seed: UInt64, shapes: [(Int, Int)]? = nil) {
        random = SeededGenerator(seed: seed)
        if let shapes { self.shapes = shapes }
    }

    mutating func next() -> (board: GalaxiesBoard, solutions: [[Int]]) {
        let board = draw()
        return (board, BruteForce.solutions(of: board))
    }

    private mutating func draw() -> GalaxiesBoard {
        while true {
            let (rows, columns) = random.element(of: shapes)!
            let size = GridSize(rows: rows, columns: columns)
            var dots = partition(size)
            if random.chance(1, in: 3) {
                let index = random.int(below: dots.count)
                dots[index].row += random.int(below: 3) - 1
                dots[index].column += random.int(below: 3) - 1
            }
            if let board = GalaxiesBoard(size: size, dots: dots) { return board }
        }
    }

    /// Um tabuleiro que o nível fácil não resolve. São poucos.
    mutating func nextTricky() -> (board: GalaxiesBoard, solutions: [[Int]]) {
        while true {
            let board = draw()
            if GalaxiesSolver.difficulty(of: board) != .easy { return (board, BruteForce.solutions(of: board)) }
        }
    }

    /// Um tabuleiro médio ou difícil. São raros neste tamanho.
    mutating func nextDemanding() -> (board: GalaxiesBoard, solutions: [[Int]]) {
        while true {
            let board = draw()
            if let grade = GalaxiesSolver.difficulty(of: board), grade > .easy {
                return (board, BruteForce.solutions(of: board))
            }
        }
    }

    /// Cresce um conjunto simétrico qualquer por vez, até cobrir tudo.
    private mutating func partition(_ size: GridSize) -> [GridPoint] {
        var free = Set(size.points)
        var dots: [GridPoint] = []
        while let start = free.min() {
            let dot = GridPoint(2 * start.row + random.int(below: 3), 2 * start.column + random.int(below: 4) - 1)
            func opposite(_ p: GridPoint) -> GridPoint { GridPoint(dot.row - p.row, dot.column - p.column) }
            let core = GalaxiesBoard.core(of: dot)
            guard core.allSatisfy(free.contains) else { continue }
            var cells = Set(core)
            for _ in 0..<random.int(below: 8) {
                let border = cells.flatMap(size.neighbors).filter {
                    free.contains($0) && !cells.contains($0) && free.contains(opposite($0))
                }.sorted()
                guard let next = random.element(of: border) else { break }
                cells.formUnion([next, opposite(next)])
            }
            dots.append(dot)
            free.subtract(cells)
        }
        return dots
    }
}

func uniqueSolution(of board: GalaxiesBoard) -> [Int]? {
    if case .unique(let owners) = GalaxiesSolver.solutions(of: board) { owners } else { nil }
}
