/// Célula de um tabuleiro retangular. A linha 0 fica em cima e a coluna 0 à esquerda.
public struct GridPoint: Hashable, Codable, Sendable, Comparable {
    public var row: Int
    public var column: Int

    public init(_ row: Int, _ column: Int) {
        self.row = row
        self.column = column
    }

    public static func < (a: Self, b: Self) -> Bool { (a.row, a.column) < (b.row, b.column) }

    public func moved(_ direction: GridDirection, by steps: Int = 1) -> GridPoint {
        GridPoint(row + direction.rowDelta * steps, column + direction.columnDelta * steps)
    }

    /// As casas em linha reta até `end`, sem esta e com `end`. Um arrasto rápido pula casas; isto as devolve.
    public func path(to end: GridPoint) -> [GridPoint] {
        let (rows, columns) = (end.row - row, end.column - column)
        let steps = max(abs(rows), abs(columns))
        guard steps > 0 else { return [] }
        return (1...steps).map { step in
            let fraction = Double(step) / Double(steps)
            return GridPoint(row + Int((Double(rows) * fraction).rounded()),
                             column + Int((Double(columns) * fraction).rounded()))
        }
    }
}

public enum GridDirection: Int, CaseIterable, Codable, Sendable {
    case up, right, down, left

    public var rowDelta: Int { self == .up ? -1 : self == .down ? 1 : 0 }
    public var columnDelta: Int { self == .left ? -1 : self == .right ? 1 : 0 }
    public var opposite: GridDirection { GridDirection(rawValue: (rawValue + 2) % 4)! }
    public var clockwise: GridDirection { GridDirection(rawValue: (rawValue + 1) % 4)! }
}

/// Dimensões de um tabuleiro retangular e a conversão entre célula e índice linear.
public struct GridSize: Hashable, Codable, Sendable {
    public var rows: Int
    public var columns: Int

    public init(rows: Int, columns: Int) {
        precondition(rows > 0 && columns > 0, "O tabuleiro precisa ter ao menos uma célula.")
        self.rows = rows
        self.columns = columns
    }

    public var count: Int { rows * columns }

    public func contains(_ p: GridPoint) -> Bool {
        p.row >= 0 && p.row < rows && p.column >= 0 && p.column < columns
    }

    public func index(_ p: GridPoint) -> Int { p.row * columns + p.column }
    public func point(_ index: Int) -> GridPoint { GridPoint(index / columns, index % columns) }

    /// Todas as células, linha por linha.
    public var points: [GridPoint] { (0..<count).map(point) }

    /// Vizinhas ortogonais que existem no tabuleiro.
    public func neighbors(of p: GridPoint) -> [GridPoint] {
        GridDirection.allCases.map { p.moved($0) }.filter(contains)
    }
}
