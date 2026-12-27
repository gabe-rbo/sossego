import SuiteCore

/// O sentido de uma diagonal.
public enum SlantSlope: String, CaseIterable, Codable, Sendable {
    /// `\`, do canto de cima à esquerda ao de baixo à direita.
    case falling
    /// `/`, do canto de baixo à esquerda ao de cima à direita.
    case rising

    public var opposite: SlantSlope { self == .falling ? .rising : .falling }
}

/// O tabuleiro impresso: o tamanho e os números nos cantos das casas. Não muda durante a partida.
///
/// Um canto é um `GridPoint` em `corners`: o canto (r, c) é o de cima à esquerda da casa (r, c).
public struct SlantBoard: Hashable, Sendable {
    public let size: GridSize
    /// Quantas diagonais tocam cada canto, linha por linha, ou `nil` se o canto não tem número.
    public let clues: [Int?]

    /// Os cantos formam uma grade com uma linha e uma coluna a mais que as casas.
    public var corners: GridSize { GridSize(rows: size.rows + 1, columns: size.columns + 1) }

    /// Falha se a quantidade de cantos não bate com o tamanho ou se há número fora de 0 a 4.
    public init?(size: GridSize, clues: [Int?]) {
        guard clues.count == (size.rows + 1) * (size.columns + 1),
              clues.allSatisfy({ $0.map((0...4).contains) ?? true })
        else { return nil }
        self.size = size
        self.clues = clues
    }

    /// Lê uma linha de texto por fileira de cantos: `.` sem número, `0` a `4` com número.
    public init?(rows: [String]) {
        guard rows.count >= 2, let columns = rows.first?.count, columns >= 2,
              rows.allSatisfy({ $0.count == columns })
        else { return nil }
        var clues: [Int?] = []
        for symbol in rows.joined() {
            switch symbol {
            case ".": clues.append(nil)
            case "0", "1", "2", "3", "4": clues.append(symbol.wholeNumberValue)
            default: return nil
            }
        }
        self.init(size: GridSize(rows: rows.count - 1, columns: columns - 1), clues: clues)
    }

    /// O inverso de `init(rows:)`.
    public var rows: [String] {
        let columns = corners.columns
        return (0..<corners.rows).map { row in
            clues[row * columns ..< (row + 1) * columns].map { $0.map(String.init) ?? "." }.joined()
        }
    }

    public func clue(at corner: GridPoint) -> Int? { clues[corners.index(corner)] }

    /// Os dois cantos ligados por uma diagonal.
    public static func ends(of slope: SlantSlope, in cell: GridPoint) -> (GridPoint, GridPoint) {
        switch slope {
        case .falling: (cell, GridPoint(cell.row + 1, cell.column + 1))
        case .rising: (GridPoint(cell.row, cell.column + 1), GridPoint(cell.row + 1, cell.column))
        }
    }

    /// As casas em volta de um canto, cada uma com a diagonal que o tocaria.
    public func cells(around corner: GridPoint) -> [(cell: GridPoint, touching: SlantSlope)] {
        let (r, c) = (corner.row, corner.column)
        return [
            (GridPoint(r - 1, c - 1), .falling), (GridPoint(r - 1, c), .rising),
            (GridPoint(r, c - 1), .rising), (GridPoint(r, c), .falling),
        ].filter { size.contains($0.0) }
    }
}

/// Salvo como texto, uma linha por fileira de cantos. Um arquivo inválido é recusado ao abrir.
extension SlantBoard: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let board = SlantBoard(rows: try container.decode([String].self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Tabuleiro de Diagonais inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rows)
    }
}
