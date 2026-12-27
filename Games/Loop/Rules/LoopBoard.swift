import SuiteCore

/// O tabuleiro impresso: casas com ou sem número. Não muda durante a partida.
///
/// As linhas passam pelos traços entre cantos. Os traços têm uma ordem fixa: primeiro todos os horizontais,
/// linha por linha, e depois todos os verticais.
public struct LoopBoard: Hashable, Sendable {
    /// Em casas.
    public let size: GridSize
    /// Linha por linha. O número diz quantos lados da casa fazem parte do laço.
    public let clues: [Int?]

    /// Falha se a quantidade de casas não bate com o tamanho ou se há número fora de 0 a 3.
    /// Um 4 só caberia em um laço em volta de uma única casa.
    public init?(size: GridSize, clues: [Int?]) {
        guard clues.count == size.count, clues.allSatisfy({ $0.map((0...3).contains) ?? true }) else { return nil }
        self.size = size
        self.clues = clues
    }

    /// Lê uma linha de texto por fileira: `.` é uma casa sem número.
    public init?(rows: [String]) {
        guard let columns = rows.first?.count, columns > 0, rows.allSatisfy({ $0.count == columns }) else { return nil }
        var clues: [Int?] = []
        for symbol in rows.joined() {
            if symbol == "." {
                clues.append(nil)
            } else if symbol.isASCII, let clue = symbol.wholeNumberValue {
                clues.append(clue)
            } else {
                return nil
            }
        }
        self.init(size: GridSize(rows: rows.count, columns: columns), clues: clues)
    }

    /// O inverso de `init(rows:)`.
    public var rows: [String] {
        (0..<size.rows).map { row in
            clues[row * size.columns ..< (row + 1) * size.columns].map { $0.map(String.init) ?? "." }.joined()
        }
    }

    public func clue(at cell: GridPoint) -> Int? { size.contains(cell) ? clues[size.index(cell)] : nil }

    // MARK: Cantos e traços

    /// Os cantos das casas, uma linha e uma coluna a mais que elas.
    public var corners: GridSize { GridSize(rows: size.rows + 1, columns: size.columns + 1) }

    private var horizontalCount: Int { (size.rows + 1) * size.columns }

    public var edgeCount: Int { horizontalCount + size.rows * (size.columns + 1) }

    /// O traço que sai de um canto em uma direção.
    public func edge(from corner: GridPoint, _ direction: GridDirection) -> Int? {
        let other = corner.moved(direction)
        guard corners.contains(corner), corners.contains(other) else { return nil }
        let start = min(corner, other)
        return corner.row == other.row
            ? start.row * size.columns + start.column
            : horizontalCount + start.row * (size.columns + 1) + start.column
    }

    public func isHorizontal(_ edge: Int) -> Bool { edge < horizontalCount }

    /// Os dois cantos de um traço; o de cima ou da esquerda vem primeiro.
    public func ends(of edge: Int) -> (GridPoint, GridPoint) {
        if isHorizontal(edge) {
            let start = GridPoint(edge / size.columns, edge % size.columns)
            return (start, start.moved(.right))
        }
        let index = edge - horizontalCount
        let start = GridPoint(index / (size.columns + 1), index % (size.columns + 1))
        return (start, start.moved(.down))
    }

    /// Os lados de uma casa, no sentido horário a partir de cima.
    public func edges(around cell: GridPoint) -> [Int] {
        let opposite = GridPoint(cell.row + 1, cell.column + 1)
        return [edge(from: cell, .right), edge(from: opposite, .up), edge(from: opposite, .left), edge(from: cell, .down)]
            .compactMap(\.self)
    }

    /// De dois a quatro traços, no sentido horário a partir de cima.
    public func edges(at corner: GridPoint) -> [Int] { GridDirection.allCases.compactMap { edge(from: corner, $0) } }
}

/// Salvo como texto, uma linha por fileira. Um arquivo inválido é recusado ao abrir.
extension LoopBoard: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let board = LoopBoard(rows: try container.decode([String].self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Tabuleiro de Laço inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rows)
    }
}
