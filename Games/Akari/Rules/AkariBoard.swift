import SuiteCore

/// O tabuleiro impresso: casas brancas, pretas e pistas. Não muda durante a partida.
public struct AkariBoard: Hashable, Sendable {
    public enum Cell: Hashable, Sendable {
        case white
        /// `clue` é o número exato de lâmpadas vizinhas, ou `nil` se a casa não tem número.
        case black(clue: Int?)
    }

    public let size: GridSize
    /// Linha por linha.
    public let cells: [Cell]

    /// Falha se a quantidade de casas não bate com o tamanho ou se há pista fora de 0 a 4.
    public init?(size: GridSize, cells: [Cell]) {
        guard cells.count == size.count else { return nil }
        for case .black(let clue?) in cells where !(0...4).contains(clue) { return nil }
        self.size = size
        self.cells = cells
    }

    /// Lê uma linha de texto por fileira: `.` branca, `#` preta sem número, `0` a `4` pista.
    public init?(rows: [String]) {
        guard let columns = rows.first?.count, columns > 0, rows.allSatisfy({ $0.count == columns }) else { return nil }
        var cells: [Cell] = []
        for symbol in rows.joined() {
            switch symbol {
            case ".": cells.append(.white)
            case "#": cells.append(.black(clue: nil))
            case "0", "1", "2", "3", "4": cells.append(.black(clue: symbol.wholeNumberValue))
            default: return nil
            }
        }
        self.init(size: GridSize(rows: rows.count, columns: columns), cells: cells)
    }

    /// O inverso de `init(rows:)`.
    public var rows: [String] {
        (0..<size.rows).map { row in
            cells[row * size.columns ..< (row + 1) * size.columns].map { cell in
                switch cell {
                case .white: "."
                case .black(nil): "#"
                case .black(let clue?): String(clue)
                }
            }.joined()
        }
    }

    public subscript(_ p: GridPoint) -> Cell { cells[size.index(p)] }

    public func isWhite(_ p: GridPoint) -> Bool { size.contains(p) && self[p] == .white }

    /// As outras casas brancas que uma lâmpada em `p` ilumina, até a primeira casa preta de cada lado.
    public func cellsSeen(from p: GridPoint) -> [GridPoint] {
        var seen: [GridPoint] = []
        for direction in GridDirection.allCases {
            var next = p.moved(direction)
            while isWhite(next) {
                seen.append(next)
                next = next.moved(direction)
            }
        }
        return seen
    }
}

/// Salvo como texto, uma linha por fileira. Um arquivo inválido é recusado ao abrir.
extension AkariBoard: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let board = AkariBoard(rows: try container.decode([String].self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Tabuleiro de Akari inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rows)
    }
}
