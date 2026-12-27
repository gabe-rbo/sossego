import LoopRules
import SuiteCore

/// Referência independente do solucionador: enumera uma vez todos os laços de um tamanho e depois só filtra pelos
/// números. Um laço é o contorno de um conjunto de casas, então basta passar por todos os conjuntos.
struct BruteForce {
    struct Loop {
        let edges: Set<Int>
        let counts: [Int]
    }

    let size: GridSize
    let loops: [Loop]

    init(rows: Int, columns: Int) {
        precondition(rows * columns <= 16)
        let size = GridSize(rows: rows, columns: columns)
        let board = LoopBoard(size: size, clues: Array(repeating: nil, count: size.count))!
        self.size = size
        loops = (1..<UInt32(1) << UInt32(size.count)).compactMap { mask in
            func isInside(_ row: Int, _ column: Int) -> Bool {
                row >= 0 && row < rows && column >= 0 && column < columns && mask >> UInt32(row * columns + column) & 1 == 1
            }
            var links: [(GridPoint, GridPoint)] = []
            for row in 0...rows {
                for column in 0...columns {
                    if column < columns, isInside(row - 1, column) != isInside(row, column) {
                        links.append((GridPoint(row, column), GridPoint(row, column + 1)))
                    }
                    if row < rows, isInside(row, column - 1) != isInside(row, column) {
                        links.append((GridPoint(row, column), GridPoint(row + 1, column)))
                    }
                }
            }
            guard Self.isSingleLoop(links) else { return nil }
            let counts = (0..<rows * columns).map { index in
                let (row, column) = (index / columns, index % columns)
                return [(row - 1, column), (row, column + 1), (row + 1, column), (row, column - 1)]
                    .count { isInside($0.0, $0.1) != isInside(row, column) }
            }
            let edges = links.map { a, b in board.edge(from: a, a.row == b.row ? .right : .down)! }
            return Loop(edges: Set(edges), counts: counts)
        }
    }

    /// Caminha de canto em canto até voltar ao começo e confere se passou por tudo.
    private static func isSingleLoop(_ links: [(GridPoint, GridPoint)]) -> Bool {
        var neighbors: [GridPoint: [GridPoint]] = [:]
        for (a, b) in links {
            neighbors[a, default: []].append(b)
            neighbors[b, default: []].append(a)
        }
        guard let start = links.first?.0, neighbors.values.allSatisfy({ $0.count == 2 }) else { return false }
        var (previous, current, steps) = (start, neighbors[start]![0], 1)
        while current != start {
            let next = neighbors[current]!.first { $0 != previous }!
            (previous, current, steps) = (current, next, steps + 1)
        }
        return steps == links.count
    }

    func solutions(of board: LoopBoard) -> [Set<Int>] {
        loops.filter { loop in zip(board.clues, loop.counts).allSatisfy { $0 == nil || $0 == $1 } }.map(\.edges)
    }
}

/// Os laços de cada tamanho usado nos testes, calculados uma vez só.
let references = [(1, 1), (1, 4), (2, 2), (2, 3), (3, 2), (3, 3), (3, 4), (4, 3), (4, 4)].map(BruteForce.init)

/// A solução única segundo o solucionador, ou `nil` se não houver exatamente uma.
func uniqueSolution(of board: LoopBoard) -> Set<Int>? {
    if case .unique(let lines) = LoopSolver.solutions(of: board) { lines } else { nil }
}

func solvedState(_ board: LoopBoard, _ lines: Set<Int>) -> LoopState {
    LoopState(board: board, marks: (0..<board.edgeCount).map { lines.contains($0) ? .line : .empty })!
}

/// Tabuleiros ao acaso, sem nenhuma preocupação de serem bons ou possíveis.
struct RandomBoards {
    var random: SeededGenerator

    init(seed: UInt64) { random = SeededGenerator(seed: seed) }

    /// Parte dos números de um laço e apaga alguns. Em um terço das vezes também estraga um ou dois números,
    /// o que costuma tornar o tabuleiro impossível.
    mutating func next() -> (board: LoopBoard, solutions: [Set<Int>]) {
        let reference = random.element(of: references)!
        let loop = random.element(of: reference.loops)!
        let share = 20 + random.int(below: 81)
        // Um 4 só aparece em volta de uma casa sozinha, e o tabuleiro não o aceita.
        var clues = loop.counts.map { $0 < 4 && random.chance(share, in: 100) ? $0 : nil }
        if random.chance(1, in: 3) {
            for _ in 0...random.int(below: 2) { clues[random.int(below: clues.count)] = random.int(below: 4) }
        }
        let board = LoopBoard(size: reference.size, clues: clues)!
        return (board, reference.solutions(of: board))
    }

    /// Um tabuleiro 4 × 4 de solução única do qual nenhum número pode sair. É onde aparecem os casos difíceis.
    mutating func nextMinimal() -> (board: LoopBoard, solutions: [Set<Int>]) {
        let reference = references.last!
        while true {
            var clues: [Int?] = random.element(of: reference.loops)!.counts
            guard !clues.contains(4) else { continue }
            var solutions = reference.solutions(of: LoopBoard(size: reference.size, clues: clues)!)
            guard solutions.count == 1 else { continue }
            for cell in random.shuffled(clues.indices) {
                let clue = clues[cell]
                clues[cell] = nil
                let rest = reference.solutions(of: LoopBoard(size: reference.size, clues: clues)!)
                if rest.count > 1 { clues[cell] = clue } else { solutions = rest }
            }
            return (LoopBoard(size: reference.size, clues: clues)!, solutions)
        }
    }

    /// Metade das vezes nenhuma marca, metade um pedaço de uma solução.
    mutating func start(_ board: LoopBoard, _ solutions: [Set<Int>]) -> LoopState {
        guard let solution = random.element(of: solutions), random.chance(1, in: 2) else { return LoopState(board: board) }
        return LoopState(board: board, marks: (0..<board.edgeCount).map { edge in
            random.chance(1, in: 4) ? (solution.contains(edge) ? .line : .blocked) : .empty
        })!
    }
}
