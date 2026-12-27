import PearlRules
import SuiteCore

/// Referência independente do solucionador: enumera uma vez todos os laços de um tamanho, anota que pérola caberia em
/// cada casa e depois só filtra. Um laço é o contorno de um conjunto de espaços entre quatro casas, então basta passar
/// por todos os conjuntos.
struct BruteForce {
    struct Loop {
        let edges: Set<Int>
        /// A pérola que caberia em cada casa do laço.
        let pearls: [Pearl?]
    }

    let size: GridSize
    let loops: [Loop]

    init(rows: Int, columns: Int) {
        let spaces = (rows - 1) * (columns - 1)
        precondition(spaces <= 16)
        let size = GridSize(rows: rows, columns: columns)
        let board = PearlBoard(size: size, pearls: Array(repeating: nil, count: size.count))!
        self.size = size
        loops = (1..<UInt32(1) << UInt32(spaces)).compactMap { mask in
            func isInside(_ row: Int, _ column: Int) -> Bool {
                row >= 0 && row < rows - 1 && column >= 0 && column < columns - 1
                    && mask >> UInt32(row * (columns - 1) + column) & 1 == 1
            }
            var links: [(GridPoint, GridPoint)] = []
            for row in 0..<rows {
                for column in 0..<columns {
                    if column + 1 < columns, isInside(row - 1, column) != isInside(row, column) {
                        links.append((GridPoint(row, column), GridPoint(row, column + 1)))
                    }
                    if row + 1 < rows, isInside(row, column - 1) != isInside(row, column) {
                        links.append((GridPoint(row, column), GridPoint(row + 1, column)))
                    }
                }
            }
            guard let path = Self.singleLoop(links) else { return nil }
            var pearls: [Pearl?] = Array(repeating: nil, count: size.count)
            let count = path.count
            func turns(_ i: Int) -> Bool {
                let (a, b) = (path[(i + count - 1) % count], path[(i + 1) % count])
                return a.row != b.row && a.column != b.column
            }
            for i in path.indices {
                let around = [(i + count - 1) % count, (i + 1) % count].count(where: turns)
                if turns(i), around == 0 { pearls[size.index(path[i])] = .black }
                if !turns(i), around > 0 { pearls[size.index(path[i])] = .white }
            }
            return Loop(edges: Set(links.map { a, b in board.edge(from: a, a.row == b.row ? .right : .down)! }), pearls: pearls)
        }
    }

    /// Caminha de casa em casa até voltar ao começo. `nil` se não passou por tudo.
    private static func singleLoop(_ links: [(GridPoint, GridPoint)]) -> [GridPoint]? {
        var neighbors: [GridPoint: [GridPoint]] = [:]
        for (a, b) in links {
            neighbors[a, default: []].append(b)
            neighbors[b, default: []].append(a)
        }
        guard let start = links.first?.0, neighbors.values.allSatisfy({ $0.count == 2 }) else { return nil }
        var path = [start, neighbors[start]![0]]
        while path.last != start {
            path.append(neighbors[path.last!]!.first { $0 != path[path.count - 2] }!)
        }
        path.removeLast()
        return path.count == links.count ? path : nil
    }

    func solutions(of board: PearlBoard) -> [Set<Int>] {
        loops.filter { loop in zip(board.pearls, loop.pearls).allSatisfy { $0 == nil || $0 == $1 } }.map(\.edges)
    }
}

/// Os laços de cada tamanho usado nos testes, calculados uma vez só.
let references = [(2, 2), (2, 5), (3, 3), (3, 4), (4, 3), (4, 4), (4, 5), (5, 4), (5, 5)].map(BruteForce.init)

/// A solução única segundo o solucionador, ou `nil` se não houver exatamente uma.
func uniqueSolution(of board: PearlBoard) -> Set<Int>? {
    if case .unique(let lines) = PearlSolver.solutions(of: board) { lines } else { nil }
}

func solvedState(_ board: PearlBoard, _ lines: Set<Int>) -> PearlState {
    PearlState(board: board, marks: (0..<board.edgeCount).map { lines.contains($0) ? .line : .empty })!
}

/// Tabuleiros ao acaso, sem nenhuma preocupação de serem bons ou possíveis.
struct RandomBoards {
    var random: SeededGenerator

    init(seed: UInt64) { random = SeededGenerator(seed: seed) }

    /// Parte das pérolas de um laço e apaga algumas. Em um terço das vezes também estraga uma ou duas casas,
    /// o que costuma tornar o tabuleiro impossível.
    mutating func next() -> (board: PearlBoard, solutions: [Set<Int>]) {
        let reference = random.element(of: references)!
        let loop = random.element(of: reference.loops)!
        let share = 30 + random.int(below: 71)
        var pearls = loop.pearls.map { random.chance(share, in: 100) ? $0 : nil }
        if random.chance(1, in: 3) {
            for _ in 0...random.int(below: 2) { pearls[random.int(below: pearls.count)] = random.element(of: Pearl.allCases) }
        }
        let board = PearlBoard(size: reference.size, pearls: pearls)!
        return (board, reference.solutions(of: board))
    }

    /// Um tabuleiro 5 × 5 de solução única do qual nenhuma pérola pode sair. É onde aparecem os casos difíceis.
    mutating func nextMinimal() -> (board: PearlBoard, solutions: [Set<Int>]) {
        let reference = references.last!
        while true {
            var pearls = random.element(of: reference.loops)!.pearls
            var solutions = reference.solutions(of: PearlBoard(size: reference.size, pearls: pearls)!)
            guard solutions.count == 1 else { continue }
            for cell in random.shuffled(pearls.indices) where pearls[cell] != nil {
                let pearl = pearls[cell]
                pearls[cell] = nil
                let rest = reference.solutions(of: PearlBoard(size: reference.size, pearls: pearls)!)
                if rest.count > 1 { pearls[cell] = pearl } else { solutions = rest }
            }
            return (PearlBoard(size: reference.size, pearls: pearls)!, solutions)
        }
    }

    /// Metade das vezes nenhuma marca, metade um pedaço de uma solução.
    mutating func start(_ board: PearlBoard, _ solutions: [Set<Int>]) -> PearlState {
        guard let solution = random.element(of: solutions), random.chance(1, in: 2) else { return PearlState(board: board) }
        return PearlState(board: board, marks: (0..<board.edgeCount).map { edge in
            random.chance(1, in: 4) ? (solution.contains(edge) ? .line : .blocked) : .empty
        })!
    }
}
