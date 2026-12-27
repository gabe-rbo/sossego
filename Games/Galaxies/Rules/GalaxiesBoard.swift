import SuiteCore

/// O tabuleiro impresso: o tamanho e os pontos no centro de cada galáxia. Não muda durante a partida.
///
/// Um ponto pode ficar no meio de uma casa, de um lado ou de um canto. Por isso sua posição conta meias casas:
/// `GridPoint(2r, 2c)` é o centro da casa (r, c), e números ímpares caem entre duas fileiras.
public struct GalaxiesBoard: Hashable, Sendable {
    public static let mostGalaxies = 64
    public static let longestSide = 15

    public let size: GridSize
    /// Um por galáxia, em ordem de leitura. O número da galáxia é a posição nesta lista.
    public let dots: [GridPoint]

    /// Falha se há ponto fora do tabuleiro ou se dois pontos disputam a mesma casa.
    public init?(size: GridSize, dots: [GridPoint]) {
        guard size.rows <= Self.longestSide, size.columns <= Self.longestSide,
              !dots.isEmpty, dots.count <= Self.mostGalaxies,
              dots.allSatisfy({ (0...2 * size.rows - 2).contains($0.row) && (0...2 * size.columns - 2).contains($0.column) })
        else { return nil }
        self.size = size
        self.dots = dots.sorted()
        let cores = dots.flatMap(Self.core)
        guard Set(cores).count == cores.count else { return nil }
    }

    /// Lê o desenho em meias casas: `o` é um ponto e `.` é vazio.
    public init?(rows: [String]) {
        guard rows.count % 2 == 1, let width = rows.first?.count, width % 2 == 1, rows.allSatisfy({ $0.count == width })
        else { return nil }
        var dots: [GridPoint] = []
        for (row, text) in rows.enumerated() {
            for (column, symbol) in text.enumerated() {
                switch symbol {
                case "o": dots.append(GridPoint(row, column))
                case ".": break
                default: return nil
                }
            }
        }
        self.init(size: GridSize(rows: (rows.count + 1) / 2, columns: (width + 1) / 2), dots: dots)
    }

    /// O inverso de `init(rows:)`.
    public var rows: [String] {
        let dots = Set(dots)
        return (0..<2 * size.rows - 1).map { row in
            String((0..<2 * size.columns - 1).map { dots.contains(GridPoint(row, $0)) ? "o" : "." })
        }
    }

    /// As casas que o ponto toca: uma, duas ou quatro. Elas sempre são da galáxia dele.
    public static func core(of dot: GridPoint) -> [GridPoint] {
        (dot.row / 2...(dot.row + 1) / 2).flatMap { row in
            (dot.column / 2...(dot.column + 1) / 2).map { GridPoint(row, $0) }
        }
    }

    public func core(of galaxy: Int) -> [GridPoint] { Self.core(of: dots[galaxy]) }

    /// A casa que fica do outro lado do ponto depois de meia-volta. Pode cair fora do tabuleiro.
    public func mirror(_ cell: GridPoint, in galaxy: Int) -> GridPoint {
        GridPoint(dots[galaxy].row - cell.row, dots[galaxy].column - cell.column)
    }
}

/// Salvo como texto, uma linha por meia fileira. Um arquivo inválido é recusado ao abrir.
extension GalaxiesBoard: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let board = GalaxiesBoard(rows: try container.decode([String].self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Tabuleiro de Galáxias inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rows)
    }
}
