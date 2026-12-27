import SuiteCore

/// Um trecho de trilho, que liga dois lados da casa.
public enum TracksPiece: Character, CaseIterable, Sendable {
    case horizontal = "─", vertical = "│"
    case downRight = "┌", downLeft = "┐", upRight = "└", upLeft = "┘"

    public var directions: [GridDirection] {
        switch self {
        case .horizontal: [.left, .right]
        case .vertical: [.up, .down]
        case .downRight: [.down, .right]
        case .downLeft: [.down, .left]
        case .upRight: [.up, .right]
        case .upLeft: [.up, .left]
        }
    }

    public init?(_ directions: Set<GridDirection>) {
        guard let piece = Self.allCases.first(where: { Set($0.directions) == directions }) else { return nil }
        self = piece
    }
}

/// O tabuleiro impresso. A linha entra pela esquerda e sai por cima. Não muda durante a partida.
///
/// Cada passagem entre casas vizinhas tem um índice: primeiro todas as da esquerda para a direita, linha por linha, e
/// depois todas as de cima para baixo.
public struct TracksBoard: Hashable, Sendable {
    public let size: GridSize
    /// Quantas casas com trilho em cada linha e em cada coluna.
    public let rowClues: [Int]
    public let columnClues: [Int]
    /// A linha por onde o trem entra e a coluna por onde ele sai.
    public let entryRow: Int
    public let exitColumn: Int
    /// Linha por linha, os trechos impressos.
    public let givens: [TracksPiece?]

    /// Falha se os números não combinam entre si ou se um trecho impresso não encaixa nos vizinhos ou na borda.
    public init?(size: GridSize, rowClues: [Int], columnClues: [Int], entryRow: Int, exitColumn: Int, givens: [TracksPiece?]) {
        guard size.rows > 1, size.columns > 1, size.rows <= 15, size.columns <= 15,
              rowClues.count == size.rows, columnClues.count == size.columns, givens.count == size.count,
              rowClues.allSatisfy({ (0...size.columns).contains($0) }), columnClues.allSatisfy({ (0...size.rows).contains($0) }),
              rowClues.reduce(0, +) == columnClues.reduce(0, +),
              (0..<size.rows).contains(entryRow), (0..<size.columns).contains(exitColumn)
        else { return nil }
        self.size = size
        self.rowClues = rowClues
        self.columnClues = columnClues
        self.entryRow = entryRow
        self.exitColumn = exitColumn
        self.givens = givens
        for (index, piece) in givens.enumerated() {
            guard let piece else { continue }
            let cell = size.point(index)
            for direction in GridDirection.allCases {
                let leaves = piece.directions.contains(direction), other = cell.moved(direction)
                if size.contains(other) {
                    if let next = givens[size.index(other)], next.directions.contains(direction.opposite) != leaves { return nil }
                } else if leaves != isGate(cell, direction) {
                    return nil
                }
            }
        }
    }

    public var entry: GridPoint { GridPoint(entryRow, 0) }
    public var exit: GridPoint { GridPoint(0, exitColumn) }

    /// Se é por aqui que a linha entra ou sai do tabuleiro.
    public func isGate(_ cell: GridPoint, _ direction: GridDirection) -> Bool {
        (cell == entry && direction == .left) || (cell == exit && direction == .up)
    }

    // MARK: Passagens

    public var edgeCount: Int { size.rows * (size.columns - 1) + (size.rows - 1) * size.columns }

    /// A passagem que sai da casa nesta direção, ou `nil` na borda.
    public func edge(from cell: GridPoint, _ direction: GridDirection) -> Int? {
        guard size.contains(cell), size.contains(cell.moved(direction)) else { return nil }
        return switch direction {
        case .right: cell.row * (size.columns - 1) + cell.column
        case .left: cell.row * (size.columns - 1) + cell.column - 1
        case .down: size.rows * (size.columns - 1) + cell.row * size.columns + cell.column
        case .up: size.rows * (size.columns - 1) + (cell.row - 1) * size.columns + cell.column
        }
    }

    /// As duas casas da passagem, a da esquerda ou de cima primeiro.
    public func ends(of edge: Int) -> (GridPoint, GridPoint) {
        let across = size.rows * (size.columns - 1)
        if edge < across {
            let cell = GridPoint(edge / (size.columns - 1), edge % (size.columns - 1))
            return (cell, cell.moved(.right))
        }
        let cell = GridPoint((edge - across) / size.columns, (edge - across) % size.columns)
        return (cell, cell.moved(.down))
    }

    /// De duas a quatro passagens.
    public func edges(around cell: GridPoint) -> [Int] { GridDirection.allCases.compactMap { edge(from: cell, $0) } }

    // MARK: Fileiras

    /// Primeiro as linhas, depois as colunas.
    public var lineCount: Int { size.rows + size.columns }
    public func clue(ofLine line: Int) -> Int { line < size.rows ? rowClues[line] : columnClues[line - size.rows] }
    public func cells(ofLine line: Int) -> [Int] {
        line < size.rows
            ? (0..<size.columns).map { line * size.columns + $0 }
            : (0..<size.rows).map { $0 * size.columns + line - size.rows }
    }

    /// O mesmo tabuleiro com outros trechos impressos.
    func with(givens: [TracksPiece?]) -> TracksBoard {
        TracksBoard(
            size: size, rowClues: rowClues, columnClues: columnClues, entryRow: entryRow, exitColumn: exitColumn, givens: givens)!
    }
}

/// Salvo com uma linha de texto por fileira. Um arquivo inválido é recusado ao abrir.
extension TracksBoard: Codable {
    private enum CodingKeys: CodingKey { case rows, rowClues, columnClues, entryRow, exitColumn }

    /// `.` é uma casa sem trecho impresso.
    public init?(rows: [String], rowClues: [Int], columnClues: [Int], entryRow: Int, exitColumn: Int) {
        guard let columns = rows.first?.count, rows.allSatisfy({ $0.count == columns }) else { return nil }
        var givens: [TracksPiece?] = []
        for symbol in rows.joined() {
            let piece = TracksPiece(rawValue: symbol)
            guard symbol == "." || piece != nil else { return nil }
            givens.append(piece)
        }
        self.init(
            size: GridSize(rows: rows.count, columns: columns), rowClues: rowClues, columnClues: columnClues,
            entryRow: entryRow, exitColumn: exitColumn, givens: givens)
    }

    public var rows: [String] {
        (0..<size.rows).map { row in
            String(givens[row * size.columns ..< (row + 1) * size.columns].map { $0?.rawValue ?? "." })
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let board = TracksBoard(
            rows: try container.decode([String].self, forKey: .rows),
            rowClues: try container.decode([Int].self, forKey: .rowClues),
            columnClues: try container.decode([Int].self, forKey: .columnClues),
            entryRow: try container.decode(Int.self, forKey: .entryRow),
            exitColumn: try container.decode(Int.self, forKey: .exitColumn))
        else {
            throw DecodingError.dataCorruptedError(forKey: .rows, in: container, debugDescription: "Tabuleiro de Trilhos inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rows, forKey: .rows)
        try container.encode(rowClues, forKey: .rowClues)
        try container.encode(columnClues, forKey: .columnClues)
        try container.encode(entryRow, forKey: .entryRow)
        try container.encode(exitColumn, forKey: .exitColumn)
    }
}
