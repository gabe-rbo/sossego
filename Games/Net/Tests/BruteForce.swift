import NetRules
import SuiteCore

/// Referência independente do solucionador: enumera uma vez todas as árvores que passam por todas as casas de
/// uma grade pequena e as agrupa pelo tipo das peças. Cada grupo é um tabuleiro com todas as suas soluções.
struct BruteForce {
    let size: GridSize
    /// Os braços de cada casa em cada árvore, como números de 1 a 15.
    let trees: [[UInt8]]
    /// As soluções de cada tabuleiro que tem alguma, pelos tipos das peças.
    private let groups: [[UInt8]: [[UInt8]]]
    /// Os mesmos grupos em uma ordem fixa.
    let boards: [(board: NetBoard, solutions: [[UInt8]])]

    /// As quatro rotações de cada número, calculadas pela tabela dos bits: cima, direita, baixo e esquerda.
    private static let kind: [UInt8] = (0..<16).map { value in
        (0..<4).map { turns in
            (0..<4).reduce(UInt8(0)) { value >> $1 & 1 == 1 ? $0 | 1 << UInt8(($1 + turns) % 4) : $0 }
        }.min()!
    }

    init(rows: Int, columns: Int) {
        size = GridSize(rows: rows, columns: columns)
        var links: [(a: Int, b: Int, armA: UInt8, armB: UInt8)] = []
        for i in 0..<rows * columns {
            if i % columns + 1 < columns { links.append((i, i + 1, 2, 8)) }
            if i / columns + 1 < rows { links.append((i, i + columns, 4, 1)) }
        }
        var trees: [[UInt8]] = []
        /// Decide as ligações em ordem. `label` diz a que pedaço cada casa pertence.
        func visit(_ index: Int, _ label: [Int], _ arms: [UInt8], _ missing: Int) {
            if missing == 0 { return trees.append(arms) }
            guard links.count - index >= missing else { return }
            let link = links[index]
            if label[link.a] != label[link.b] {
                var next = arms
                next[link.a] |= link.armA
                next[link.b] |= link.armB
                visit(index + 1, label.map { $0 == label[link.b] ? label[link.a] : $0 }, next, missing - 1)
            }
            visit(index + 1, label, arms, missing)
        }
        let count = rows * columns
        visit(0, Array(0..<count), Array(repeating: 0, count: count), count - 1)
        self.trees = trees
        groups = Dictionary(grouping: trees) { $0.map { Self.kind[Int($0)] } }
        var seen: Set<[UInt8]> = []
        var boards: [(board: NetBoard, solutions: [[UInt8]])] = []
        for tree in trees {
            let kinds = tree.map { Self.kind[Int($0)] }
            if seen.insert(kinds).inserted {
                boards.append((NetBoard(size: size, pieces: kinds.map(NetPiece.init))!, groups[kinds]!))
            }
        }
        self.boards = boards
    }

    func solutions(of board: NetBoard) -> [[UInt8]] {
        groups[board.kinds.map { Self.kind[Int($0.rawValue)] }] ?? []
    }
}

/// Outra referência, para grades grandes demais para listar as árvores: põe as peças em ordem de leitura, só
/// olha a vizinha de cima e a da esquerda, e no fim confere se dá para chegar a todas as casas.
func scannedSolutions(of board: NetBoard) -> [[UInt8]] {
    let (rows, columns) = (board.size.rows, board.size.columns)
    let positions = board.kinds.map { kind in
        Array(Set((0..<4).map { (Int(kind.rawValue) << $0 | Int(kind.rawValue) >> (4 - $0)) & 15 })).sorted()
    }
    var placed: [Int] = []
    var found: [[UInt8]] = []
    func reachesEverything() -> Bool {
        var reached: Set = [0]
        var frontier = [0]
        while let i = frontier.popLast() {
            for (bit, step) in [(1, -columns), (2, 1), (4, columns), (8, -1)] where placed[i] & bit != 0 {
                if reached.insert(i + step).inserted { frontier.append(i + step) }
            }
        }
        return reached.count == placed.count
    }
    func visit(_ i: Int) {
        if i == rows * columns {
            if reachesEverything() { found.append(placed.map(UInt8.init)) }
            return
        }
        let up = i >= columns && placed[i - columns] & 4 != 0
        let left = i % columns > 0 && placed[i - 1] & 2 != 0
        for piece in positions[i] {
            guard (piece & 1 != 0) == up, (piece & 8 != 0) == left else { continue }
            if i % columns == columns - 1, piece & 2 != 0 { continue }
            if i / columns == rows - 1, piece & 4 != 0 { continue }
            placed.append(piece)
            visit(i + 1)
            placed.removeLast()
        }
    }
    visit(0)
    return found
}

let threeByFour = BruteForce(rows: 3, columns: 4)
let fourByFour = BruteForce(rows: 4, columns: 4)

/// A solução única segundo o solucionador, ou `nil` se não houver exatamente uma.
func uniqueSolution(of board: NetBoard) -> [NetPiece]? {
    if case .unique(let pieces) = NetSolver.solutions(of: board) { pieces } else { nil }
}

/// Tabuleiros ao acaso, sem nenhuma preocupação de terem solução única.
struct RandomBoards {
    var random: SeededGenerator
    let references: [BruteForce]

    init(seed: UInt64, shapes: [(Int, Int)] = [(1, 2), (1, 4), (2, 2), (2, 3), (3, 2), (3, 3), (3, 4), (4, 3)]) {
        random = SeededGenerator(seed: seed)
        references = shapes.map(BruteForce.init)
    }

    /// Metade sai de uma árvore. A outra metade troca peças de lugar, o que costuma não ter solução.
    mutating func next() -> (board: NetBoard, solutions: [[UInt8]]) {
        let reference = random.element(of: references)!
        var tree = random.element(of: reference.trees)!
        if random.chance(1, in: 2) { tree = random.shuffled(tree) }
        let board = NetBoard(size: reference.size, pieces: tree.map(NetPiece.init))!
        return (board, reference.solutions(of: board))
    }
}
