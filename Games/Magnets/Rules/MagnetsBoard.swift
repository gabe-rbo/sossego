import SuiteCore

public enum MagnetsPole: Int, CaseIterable, Codable, Sendable {
    case plus, minus

    public var opposite: MagnetsPole { self == .plus ? .minus : .plus }
    public var symbol: String { self == .plus ? "+" : "−" }
}

/// As peças e as contas impressas. Não muda durante a partida.
public struct MagnetsBoard: Hashable, Sendable {
    /// Uma peça de duas casas vizinhas. A primeira é a de cima ou a da esquerda.
    public struct Tile: Hashable, Sendable {
        public let first: Int
        public let second: Int
        public var cells: [Int] { [first, second] }
    }

    public let size: GridSize
    public let tiles: [Tile]
    /// Para cada casa, o índice da peça.
    public let tileOf: [Int]
    /// Quantos polos `+` há em cada fileira: primeiro as linhas, depois as colunas. `nil` se a conta está escondida.
    public let plus: [Int?]
    /// Quantos polos `−`, na mesma ordem.
    public let minus: [Int?]

    /// `partner` diz, para cada casa, a outra da mesma peça. Falha se as peças não cobrem o tabuleiro ou se falta alguma conta.
    public init?(size: GridSize, partner: [Int], plus: [Int?], minus: [Int?]) {
        guard size.rows > 0, size.columns > 0, size.rows <= 12, size.columns <= 12, partner.count == size.count,
              partner.indices.allSatisfy({ cell in
                  partner.indices.contains(partner[cell]) && partner[partner[cell]] == cell
                      && size.neighbors(of: size.point(cell)).contains(size.point(partner[cell]))
              }),
              plus.count == size.rows + size.columns, minus.count == plus.count
        else { return nil }
        self.size = size
        self.plus = plus
        self.minus = minus
        tiles = partner.indices.filter { partner[$0] > $0 }.map { Tile(first: $0, second: partner[$0]) }
        var tileOf = Array(repeating: 0, count: size.count)
        for (index, tile) in tiles.enumerated() { for cell in tile.cells { tileOf[cell] = index } }
        self.tileOf = tileOf
        guard (0..<lineCount).allSatisfy({ line in
            MagnetsPole.allCases.allSatisfy { clue(ofLine: line, $0).map { (0...cells(ofLine: line).count).contains($0) } ?? true }
        }) else { return nil }
    }

    /// Uma linha de texto por fileira, com `<>` nas peças deitadas e `^v` nas peças em pé.
    public init?(rows: [String], plus: [Int?], minus: [Int?]) {
        guard let columns = rows.first?.count, rows.allSatisfy({ $0.count == columns }) else { return nil }
        let partner = rows.joined().enumerated().map { cell, side in
            switch side {
            case "<": cell + 1
            case ">": cell - 1
            case "^": cell + columns
            case "v": cell - columns
            default: -1
            }
        }
        self.init(size: GridSize(rows: rows.count, columns: columns), partner: partner, plus: plus, minus: minus)
    }

    public var rows: [String] {
        (0..<size.rows).map { row in
            String((0..<size.columns).map { column -> Character in
                let cell = row * size.columns + column, tile = tiles[tileOf[cell]]
                let isAcross = tile.second == tile.first + 1
                return cell == tile.first ? (isAcross ? "<" : "^") : (isAcross ? ">" : "v")
            })
        }
    }

    public var lineCount: Int { size.rows + size.columns }

    public func clue(ofLine line: Int, _ pole: MagnetsPole) -> Int? { pole == .plus ? plus[line] : minus[line] }

    /// As casas de uma fileira: primeiro as linhas, depois as colunas.
    public func cells(ofLine line: Int) -> [Int] {
        line < size.rows ? (0..<size.columns).map { line * size.columns + $0 }
            : (0..<size.rows).map { $0 * size.columns + line - size.rows }
    }

    /// Para cada casa, as vizinhas que são de outra peça.
    public var outsiders: [[Int]] {
        size.points.map { point in
            size.neighbors(of: point).map(size.index).filter { tileOf[$0] != tileOf[size.index(point)] }
        }
    }
}

/// Um arquivo inválido é recusado ao abrir.
extension MagnetsBoard: Codable {
    private enum CodingKeys: CodingKey { case rows, plus, minus }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let board = MagnetsBoard(
            rows: try container.decode([String].self, forKey: .rows), plus: try container.decode([Int?].self, forKey: .plus),
            minus: try container.decode([Int?].self, forKey: .minus))
        else {
            throw DecodingError.dataCorruptedError(forKey: .rows, in: container, debugDescription: "Tabuleiro de Ímãs inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rows, forKey: .rows)
        try container.encode(plus, forKey: .plus)
        try container.encode(minus, forKey: .minus)
    }
}
