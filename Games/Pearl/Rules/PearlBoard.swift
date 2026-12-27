import SuiteCore

public enum Pearl: Character, CaseIterable, Sendable {
    /// O laço passa reto por ela e vira na casa anterior ou na seguinte.
    case white = "o"
    /// O laço vira nela e passa reto pela casa anterior e pela seguinte.
    case black = "*"
}

/// O tabuleiro impresso: casas com ou sem pérola. Não muda durante a partida.
///
/// O laço vai do centro de uma casa ao centro da vizinha. Os traços têm uma ordem fixa: primeiro todos os horizontais,
/// linha por linha, e depois todos os verticais.
public struct PearlBoard: Hashable, Sendable {
    public let size: GridSize
    /// Linha por linha.
    public let pearls: [Pearl?]

    /// Falha se a quantidade de casas não bate com o tamanho.
    public init?(size: GridSize, pearls: [Pearl?]) {
        guard pearls.count == size.count else { return nil }
        self.size = size
        self.pearls = pearls
    }

    /// Lê uma linha de texto por fileira: `o` é uma pérola branca, `*` é preta e `.` é uma casa vazia.
    public init?(rows: [String]) {
        guard let columns = rows.first?.count, columns > 0, rows.allSatisfy({ $0.count == columns }) else { return nil }
        let text = rows.joined()
        guard text.allSatisfy({ $0 == "." || Pearl(rawValue: $0) != nil }) else { return nil }
        self.init(size: GridSize(rows: rows.count, columns: columns), pearls: text.map(Pearl.init))
    }

    /// O inverso de `init(rows:)`.
    public var rows: [String] {
        (0..<size.rows).map { row in
            String(pearls[row * size.columns ..< (row + 1) * size.columns].map { $0?.rawValue ?? "." })
        }
    }

    public func pearl(at cell: GridPoint) -> Pearl? { size.contains(cell) ? pearls[size.index(cell)] : nil }

    // MARK: Traços

    private var horizontalCount: Int { size.rows * (size.columns - 1) }

    public var edgeCount: Int { horizontalCount + (size.rows - 1) * size.columns }

    /// O traço que sai de uma casa em uma direção.
    public func edge(from cell: GridPoint, _ direction: GridDirection) -> Int? {
        let other = cell.moved(direction)
        guard size.contains(cell), size.contains(other) else { return nil }
        let start = min(cell, other)
        return cell.row == other.row
            ? start.row * (size.columns - 1) + start.column
            : horizontalCount + start.row * size.columns + start.column
    }

    /// As duas casas de um traço; a de cima ou da esquerda vem primeiro.
    public func ends(of edge: Int) -> (GridPoint, GridPoint) {
        if edge < horizontalCount {
            let start = GridPoint(edge / (size.columns - 1), edge % (size.columns - 1))
            return (start, start.moved(.right))
        }
        let start = size.point(edge - horizontalCount)
        return (start, start.moved(.down))
    }
}

/// Salvo como texto, uma linha por fileira. Um arquivo inválido é recusado ao abrir.
extension PearlBoard: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let board = PearlBoard(rows: try container.decode([String].self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Tabuleiro de Pérolas inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rows)
    }
}
