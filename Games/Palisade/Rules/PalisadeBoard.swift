import SuiteCore

/// O tabuleiro impresso: o tamanho das regiões e as casas com ou sem número. Não muda durante a partida.
///
/// As cercas passam pelos traços entre cantos, com os da borda incluídos: neles há sempre uma cerca. Os traços têm uma
/// ordem fixa: primeiro todos os horizontais, linha por linha, e depois todos os verticais.
public struct PalisadeBoard: Hashable, Sendable {
    /// Em casas.
    public let size: GridSize
    /// Quantas casas tem cada região.
    public let regionSize: Int
    /// Linha por linha. O número diz quantos lados da casa têm cerca, com a borda.
    public let clues: [Int?]

    /// Falha se as regiões não cabem ou se há número fora de 0 a 4.
    public init?(size: GridSize, regionSize: Int, clues: [Int?]) {
        guard clues.count == size.count, size.count <= 120, regionSize > 1, size.count % regionSize == 0,
              clues.allSatisfy({ $0.map((0...4).contains) ?? true })
        else { return nil }
        self.size = size
        self.regionSize = regionSize
        self.clues = clues
    }

    /// Lê uma linha de texto por fileira: `.` é uma casa sem número.
    public init?(rows: [String], regionSize: Int) {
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
        self.init(size: GridSize(rows: rows.count, columns: columns), regionSize: regionSize, clues: clues)
    }

    /// Uma linha de texto por fileira, como em `init(rows:regionSize:)`.
    public var rows: [String] {
        (0..<size.rows).map { row in
            clues[row * size.columns ..< (row + 1) * size.columns].map { $0.map(String.init) ?? "." }.joined()
        }
    }

    /// O mesmo tabuleiro com outros números.
    func with(clues: [Int?]) -> PalisadeBoard { PalisadeBoard(size: size, regionSize: regionSize, clues: clues)! }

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

    /// As duas casas que o traço separa, a de cima ou da esquerda primeiro, ou `nil` na borda.
    public func cells(beside edge: Int) -> (GridPoint, GridPoint)? {
        let (start, _) = ends(of: edge)
        let other = start.moved(isHorizontal(edge) ? .up : .left)
        return size.contains(start) && size.contains(other) ? (other, start) : nil
    }

    /// De dois a quatro traços, no sentido horário a partir de cima.
    public func edges(at corner: GridPoint) -> [Int] { GridDirection.allCases.compactMap { edge(from: corner, $0) } }
}

/// Um arquivo inválido é recusado ao abrir.
extension PalisadeBoard: Codable {
    private enum CodingKeys: CodingKey { case rows, regionSize }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let board = PalisadeBoard(
            rows: try container.decode([String].self, forKey: .rows),
            regionSize: try container.decode(Int.self, forKey: .regionSize))
        else {
            throw DecodingError.dataCorruptedError(forKey: .rows, in: container, debugDescription: "Tabuleiro de Cercas inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rows, forKey: .rows)
        try container.encode(regionSize, forKey: .regionSize)
    }
}
