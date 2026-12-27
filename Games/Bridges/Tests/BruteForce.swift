import BridgesRules
import SuiteCore

/// Referência independente do solucionador: acha as ligações olhando a grade e tenta 0, 1 e 2 pontes em cada
/// uma. Uma solução é a lista de pontes na ordem de `BridgesBoard.links`.
enum BruteForce {
    private struct Pair { let a: GridPoint, b: GridPoint }

    /// Pares de ilhas na mesma linha ou coluna, sem outra no meio.
    private static func pairs(_ board: BridgesBoard) -> [Pair] {
        let islands = board.size.points.filter { board.counts[board.size.index($0)] > 0 }
        return islands.flatMap { a in
            islands.compactMap { b -> Pair? in
                guard a < b, a.row == b.row || a.column == b.column else { return nil }
                let isBlocked = islands.contains { c in
                    c != a && c != b
                        && (min(a.row, b.row)...max(a.row, b.row)).contains(c.row)
                        && (min(a.column, b.column)...max(a.column, b.column)).contains(c.column)
                }
                return isBlocked ? nil : Pair(a: a, b: b)
            }
        }
    }

    private static func cross(_ p: Pair, _ q: Pair) -> Bool {
        guard (p.a.row == p.b.row) != (q.a.row == q.b.row) else { return false }
        let (h, v) = p.a.row == p.b.row ? (p, q) : (q, p)
        return h.a.column < v.a.column && v.a.column < h.b.column && v.a.row < h.a.row && h.a.row < v.b.row
    }

    static func solutions(of board: BridgesBoard) -> [[Int]] {
        let pairs = pairs(board)
        precondition(pairs.count == board.links.count)
        var left: [GridPoint: Int] = [:]
        for p in board.size.points where board.counts[board.size.index(p)] > 0 { left[p] = board.counts[board.size.index(p)] }
        var values: [Int] = []
        var found: [[Int]] = []

        func extend() {
            guard values.count < pairs.count else {
                if left.values.allSatisfy({ $0 == 0 }), isConnected(pairs, values, islands: left.count) { found.append(values) }
                return
            }
            let pair = pairs[values.count]
            for value in 0...2 where left[pair.a]! >= value && left[pair.b]! >= value {
                if value > 0, values.indices.contains(where: { values[$0] > 0 && cross(pairs[$0], pair) }) { continue }
                left[pair.a]! -= value
                left[pair.b]! -= value
                values.append(value)
                extend()
                values.removeLast()
                left[pair.a]! += value
                left[pair.b]! += value
            }
        }
        extend()

        // A ordem dos pares daqui não precisa ser a de `links`.
        let order = board.links.map { link in pairs.firstIndex { $0.a == min(link.start, link.end) && $0.b == max(link.start, link.end) }! }
        return found.map { values in order.map { values[$0] } }
    }

    /// Espalha a partir de uma ilha até não alcançar mais nenhuma.
    private static func isConnected(_ pairs: [Pair], _ values: [Int], islands: Int) -> Bool {
        var reached: Set<GridPoint> = [pairs.first!.a]
        var grew = true
        while grew {
            grew = false
            for (pair, value) in zip(pairs, values) where value > 0 && reached.contains(pair.a) != reached.contains(pair.b) {
                reached.formUnion([pair.a, pair.b])
                grew = true
            }
        }
        return reached.count == islands
    }
}

/// A solução única segundo o solucionador, ou `nil` se não houver exatamente uma.
func uniqueSolution(of board: BridgesBoard) -> [Int]? {
    if case .unique(let bridges) = BridgesSolver.solutions(of: board) { bridges } else { nil }
}

/// Tabuleiros ao acaso, sem nenhuma preocupação de serem bons ou possíveis.
struct RandomBoards {
    var random: SeededGenerator
    let mostLinks: Int

    init(seed: UInt64, mostLinks: Int = 10) {
        random = SeededGenerator(seed: seed)
        self.mostLinks = mostLinks
    }

    mutating func next() -> (board: BridgesBoard, solutions: [[Int]]) {
        while true {
            let size = GridSize(rows: 1 + random.int(below: 6), columns: 2 + random.int(below: 5))
            guard let board = candidate(size, islands: 2 + random.int(below: 8), mostLinks: mostLinks) else { continue }
            return (board, BruteForce.solutions(of: board))
        }
    }

    /// Um tabuleiro maior, de solução única, em que o nível médio não basta. São raros, então o próprio
    /// solucionador peneira os candidatos. Quem confere as respostas continua sendo a força bruta.
    mutating func nextHard() -> (board: BridgesBoard, solutions: [[Int]]) {
        while true {
            guard let board = candidate(GridSize(rows: 6, columns: 6), islands: 9 + random.int(below: 3), mostLinks: 14),
                  (BridgesSolver.difficulty(of: board) ?? .hard) == .hard, uniqueSolution(of: board) != nil
            else { continue }
            return (board, BruteForce.solutions(of: board))
        }
    }

    /// Sorteia ilhas, inclusive encostadas, e pontes que não se cruzam. Em um quinto das vezes também estraga um
    /// número, o que costuma tornar o tabuleiro impossível.
    private mutating func candidate(_ size: GridSize, islands: Int, mostLinks: Int) -> BridgesBoard? {
        var counts = Array(repeating: 0, count: size.count)
        for p in random.shuffled(size.points).prefix(islands) { counts[size.index(p)] = 1 }
        guard let layout = BridgesBoard(size: size, counts: counts), !layout.links.isEmpty,
              layout.links.count <= mostLinks else { return nil }

        var bridges = Array(repeating: 0, count: layout.links.count)
        for link in random.shuffled(bridges.indices) where layout.crossings[link].allSatisfy({ bridges[$0] == 0 }) {
            bridges[link] = random.element(of: [0, 1, 1, 2, 2])!
        }
        counts = counts.map { _ in 0 }
        for (link, value) in zip(layout.links, bridges) {
            counts[size.index(link.start)] += value
            counts[size.index(link.end)] += value
        }
        // Uma ilha sem pontes sumiria e mudaria as ligações.
        guard layout.islands.allSatisfy({ counts[size.index($0)] > 0 }) else { return nil }
        if random.chance(1, in: 5) { counts[size.index(random.element(of: layout.islands)!)] = 1 + random.int(below: 8) }
        return BridgesBoard(size: size, counts: counts)!
    }
}
