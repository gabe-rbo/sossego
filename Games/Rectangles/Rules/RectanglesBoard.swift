import SuiteCore

/// Um retângulo de casas.
public struct RectanglesPiece: Hashable, Sendable {
    public let row, column, rows, columns: Int

    public init(row: Int, column: Int, rows: Int, columns: Int) {
        (self.row, self.column, self.rows, self.columns) = (row, column, rows, columns)
    }

    /// O retângulo que tem as duas casas em cantos opostos.
    public init(from a: GridPoint, to b: GridPoint) {
        self.init(row: min(a.row, b.row), column: min(a.column, b.column), rows: abs(a.row - b.row) + 1, columns: abs(a.column - b.column) + 1)
    }

    public var area: Int { rows * columns }

    public func contains(_ cell: GridPoint) -> Bool {
        cell.row >= row && cell.row < row + rows && cell.column >= column && cell.column < column + columns
    }

    public func overlaps(_ other: RectanglesPiece) -> Bool {
        row < other.row + other.rows && other.row < row + rows
            && column < other.column + other.columns && other.column < column + columns
    }

    /// A parte comum aos dois, se houver.
    func intersection(_ other: RectanglesPiece) -> RectanglesPiece? {
        guard overlaps(other) else { return nil }
        let (top, left) = (max(row, other.row), max(column, other.column))
        return RectanglesPiece(
            row: top, column: left, rows: min(row + rows, other.row + other.rows) - top,
            columns: min(column + columns, other.column + other.columns) - left)
    }

    /// Linha por linha.
    public var points: [GridPoint] {
        (row..<row + rows).flatMap { row in (column..<column + columns).map { GridPoint(row, $0) } }
    }

    func fits(in size: GridSize) -> Bool {
        rows > 0 && columns > 0 && row >= 0 && column >= 0 && rows <= size.rows - row && columns <= size.columns - column
    }
}

/// O tabuleiro impresso: a área de cada retângulo, em uma das casas dele. Não muda durante a partida.
public struct RectanglesBoard: Hashable, Sendable {
    public let size: GridSize
    /// Linha por linha.
    public let numbers: [Int?]

    /// Falha se os números não somam o total de casas.
    public init?(size: GridSize, numbers: [Int?]) {
        let shown = numbers.compactMap(\.self)
        guard size.count > 0, size.rows <= 30, size.columns <= 30, numbers.count == size.count,
              shown.allSatisfy({ (1...size.count).contains($0) }), shown.reduce(0, +) == size.count
        else { return nil }
        self.size = size
        self.numbers = numbers
    }

    public func number(at cell: GridPoint) -> Int? { numbers[size.index(cell)] }

    /// Os números dentro do retângulo.
    public func numbers(in piece: RectanglesPiece) -> [Int] { piece.points.compactMap(number(at:)) }
}

/// Um arquivo inválido é recusado ao abrir.
extension RectanglesBoard: Codable {
    private enum CodingKeys: CodingKey { case columns, numbers }

    /// Em `numbers`, 0 é casa sem número.
    public init?(columns: Int, numbers: [Int]) {
        guard columns > 0, numbers.count % columns == 0 else { return nil }
        self.init(size: GridSize(rows: numbers.count / columns, columns: columns), numbers: numbers.map { $0 == 0 ? nil : $0 })
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let board = RectanglesBoard(
            columns: try container.decode(Int.self, forKey: .columns), numbers: try container.decode([Int].self, forKey: .numbers))
        else {
            throw DecodingError.dataCorruptedError(forKey: .numbers, in: container, debugDescription: "Tabuleiro de Retângulos inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(size.columns, forKey: .columns)
        try container.encode(numbers.map { $0 ?? 0 }, forKey: .numbers)
    }
}

/// Salvo como quatro números: linha, coluna, altura e largura.
extension RectanglesPiece: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let values = try container.decode([Int].self)
        // O limite evita estouro nas contas com arquivos estragados.
        guard values.count == 4, values.allSatisfy({ (0...1000).contains($0) }) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Retângulo inválido.")
        }
        self.init(row: values[0], column: values[1], rows: values[2], columns: values[3])
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode([row, column, rows, columns])
    }
}
