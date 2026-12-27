import SlantRules
import SuiteCore

/// Referência independente do solucionador: enumera uma vez todos os preenchimentos sem laço de um tamanho e
/// depois só filtra pelos números. O bit `i` ligado quer dizer `/` na casa `i`.
struct BruteForce {
    struct Filling {
        let mask: UInt32
        /// Diagonais que tocam cada canto, linha por linha.
        let counts: [Int]
    }

    let rows: Int
    let columns: Int
    let fillings: [Filling]

    init(rows: Int, columns: Int) {
        precondition(rows * columns <= 16)
        self.rows = rows
        self.columns = columns
        fillings = (0..<UInt32(1) << UInt32(rows * columns)).compactMap { mask in
            let links = Self.links(mask, rows, columns)
            guard Self.isForest(links, pointCount: (rows + 1) * (columns + 1)) else { return nil }
            var counts = Array(repeating: 0, count: (rows + 1) * (columns + 1))
            for (a, b) in links {
                counts[a] += 1
                counts[b] += 1
            }
            return Filling(mask: mask, counts: counts)
        }
    }

    private static func links(_ mask: UInt32, _ rows: Int, _ columns: Int) -> [(Int, Int)] {
        (0..<rows * columns).map { i in
            let corner = i / columns * (columns + 1) + i % columns
            return mask >> UInt32(i) & 1 == 1 ? (corner + 1, corner + columns + 1) : (corner, corner + columns + 2)
        }
    }

    /// Arranca folhas até não sobrar nenhuma. Só um laço sobrevive.
    private static func isForest(_ links: [(Int, Int)], pointCount: Int) -> Bool {
        var links = links
        while true {
            var degree = Array(repeating: 0, count: pointCount)
            for (a, b) in links {
                degree[a] += 1
                degree[b] += 1
            }
            let rest = links.filter { degree[$0.0] > 1 && degree[$0.1] > 1 }
            if rest.count == links.count { return links.isEmpty }
            links = rest
        }
    }

    func solutions(of board: SlantBoard) -> [UInt32] {
        fillings.filter { filling in
            zip(board.clues, filling.counts).allSatisfy { clue, count in clue == nil || clue == count }
        }.map(\.mask)
    }

    static func mask(_ slopes: [SlantSlope]) -> UInt32 {
        slopes.enumerated().reduce(0) { $0 | ($1.element == .rising ? 1 << UInt32($1.offset) : 0) }
    }

    static func slope(_ mask: UInt32, _ cell: Int) -> SlantSlope { mask >> UInt32(cell) & 1 == 1 ? .rising : .falling }
}

/// A solução única segundo o solucionador, ou `nil` se não houver exatamente uma.
func uniqueSolution(of board: SlantBoard) -> [SlantSlope]? {
    if case .unique(let slopes) = SlantSolver.solutions(of: board) { slopes } else { nil }
}

/// Tabuleiros ao acaso, sem nenhuma preocupação de serem bons ou possíveis.
struct RandomBoards {
    var random: SeededGenerator
    let references: [BruteForce]

    init(seed: UInt64, shapes: [(Int, Int)] = [(1, 1), (1, 4), (2, 2), (2, 3), (3, 2), (3, 3), (3, 4), (4, 3), (4, 4)]) {
        random = SeededGenerator(seed: seed)
        references = shapes.map(BruteForce.init)
    }

    /// Parte dos números de um preenchimento válido e apaga alguns. Em um terço das vezes também estraga um ou
    /// dois números, o que costuma tornar o tabuleiro impossível.
    mutating func next() -> (board: SlantBoard, solutions: [UInt32]) {
        let reference = random.element(of: references)!
        let filling = random.element(of: reference.fillings)!
        let share = 20 + random.int(below: 81)
        var clues = filling.counts.map { random.chance(share, in: 100) ? $0 : nil }
        if random.chance(1, in: 3) {
            for _ in 0...random.int(below: 2) { clues[random.int(below: clues.count)] = random.int(below: 5) }
        }
        let board = SlantBoard(size: GridSize(rows: reference.rows, columns: reference.columns), clues: clues)!
        return (board, reference.solutions(of: board))
    }

    /// Um tabuleiro de solução única do qual nenhum número pode sair. É onde aparecem os casos difíceis.
    mutating func nextMinimal() -> SlantBoard {
        while true {
            let reference = random.element(of: references)!
            var clues: [Int?] = random.element(of: reference.fillings)!.counts
            let size = GridSize(rows: reference.rows, columns: reference.columns)
            var candidates = reference.solutions(of: SlantBoard(size: size, clues: clues)!)
            guard candidates.count == 1 else { continue }
            for corner in random.shuffled(clues.indices) {
                let clue = clues[corner]
                clues[corner] = nil
                candidates = reference.solutions(of: SlantBoard(size: size, clues: clues)!)
                if candidates.count > 1 { clues[corner] = clue }
            }
            return SlantBoard(size: size, clues: clues)!
        }
    }
}
