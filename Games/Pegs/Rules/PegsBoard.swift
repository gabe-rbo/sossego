import SuiteCore

/// Um pino pula o vizinho e cai no furo vazio logo depois dele. O pulado sai do tabuleiro.
public struct PegsJump: Hashable, Sendable {
    /// Furos, contados na ordem de `PegsBoard.holes`.
    public let from: Int
    public let over: Int
    public let to: Int

    /// Os três furos.
    var mask: UInt64 { 1 << from | 1 << over | 1 << to }
    /// Os dois pinos que o salto pede.
    var pegs: UInt64 { 1 << from | 1 << over }

    public func isLegal(_ position: UInt64) -> Bool { position & mask == pegs }
}

/// Os furos do tabuleiro, no máximo 64. Não muda durante a partida.
public struct PegsBoard: Hashable, Sendable {
    public let size: GridSize
    /// As casas da grade que têm furo, linha por linha.
    public let holes: [Int]
    /// Para cada casa da grade, o número do furo.
    public let holeAt: [Int?]
    /// Todos os saltos que a forma do tabuleiro permite, com ou sem pinos.
    public let jumps: [PegsJump]

    public init?(size: GridSize, holes: [Int]) {
        guard (1...9).contains(size.rows), (1...9).contains(size.columns), (2...64).contains(holes.count),
              holes.allSatisfy((0..<size.count).contains), zip(holes, holes.dropFirst()).allSatisfy(<)
        else { return nil }
        self.size = size
        self.holes = holes
        var holeAt = [Int?](repeating: nil, count: size.count)
        for (hole, cell) in holes.enumerated() { holeAt[cell] = hole }
        self.holeAt = holeAt
        func hole(_ point: GridPoint) -> Int? { size.contains(point) ? holeAt[size.index(point)] : nil }
        jumps = holes.flatMap { cell in
            GridDirection.allCases.compactMap { direction in
                let point = size.point(cell)
                guard let from = holeAt[cell], let over = hole(point.moved(direction)), let to = hole(point.moved(direction, by: 2)) else { return nil }
                return PegsJump(from: from, over: over, to: to)
            }
        }
    }

    public static func == (a: Self, b: Self) -> Bool { a.size == b.size && a.holes == b.holes }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(size)
        hasher.combine(holes)
    }

    public func hole(at point: GridPoint) -> Int? { size.contains(point) ? holeAt[size.index(point)] : nil }
    public func point(_ hole: Int) -> GridPoint { size.point(holes[hole]) }
    public func jump(from: Int, to: Int) -> PegsJump? { jumps.first { $0.from == from && $0.to == to } }

    /// Todos os furos com pinos.
    public var full: UInt64 { holes.count == 64 ? .max : 1 << holes.count - 1 }

    /// Uma linha de texto por fileira: `o` é um pino, `.` é um furo vazio, e um espaço não tem furo.
    public static func parse(_ rows: [String]) -> (board: PegsBoard, pegs: UInt64)? {
        guard let columns = rows.first?.count, columns > 0, rows.allSatisfy({ $0.count == columns }) else { return nil }
        let cells = Array(rows.joined())
        guard cells.allSatisfy({ "o. ".contains($0) }),
              let board = PegsBoard(size: GridSize(rows: rows.count, columns: columns), holes: cells.indices.filter { cells[$0] != " " })
        else { return nil }
        return (board, board.holes.enumerated().reduce(0) { cells[$1.element] == "o" ? $0 | 1 << $1.offset : $0 })
    }

    public func rows(_ pegs: UInt64) -> [String] {
        (0..<size.rows).map { row in
            String((0..<size.columns).map { column -> Character in
                holeAt[row * size.columns + column].map { pegs >> $0 & 1 == 1 ? "o" : "." } ?? " "
            })
        }
    }
}
