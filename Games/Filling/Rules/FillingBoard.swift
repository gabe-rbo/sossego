import SuiteCore

/// Os números impressos. Não muda durante a partida.
public struct FillingBoard: Hashable, Sendable {
    /// O maior número, e portanto a maior região.
    public static let highest = 9

    public let size: GridSize
    /// Linha por linha. Zero é uma casa vazia.
    public let givens: [Int]

    /// Falha se algum número está fora da faixa ou se faltam casas.
    public init?(size: GridSize, givens: [Int]) {
        // O raciocínio guarda as casas em 128 bits, com uma coluna de sobra.
        guard size.rows > 0, size.columns > 0, size.rows <= 10, size.columns <= 11, givens.count == size.count,
              givens.allSatisfy({ (0...Self.highest).contains($0) })
        else { return nil }
        self.size = size
        self.givens = givens
    }

    /// Uma linha de texto por fileira, com algarismos e `.` nas casas vazias.
    public init?(rows: [String]) {
        guard let columns = rows.first?.count, rows.allSatisfy({ $0.count == columns }),
              let numbers = Self.numbers(rows.joined())
        else { return nil }
        self.init(size: GridSize(rows: rows.count, columns: columns), givens: numbers)
    }

    public var rows: [String] {
        (0..<size.rows).map { row in Self.text(givens[row * size.columns ..< (row + 1) * size.columns]) }
    }

    static func numbers(_ text: String) -> [Int]? {
        let numbers = text.map { $0 == "." ? 0 : "123456789".contains($0) ? $0.wholeNumberValue! : -1 }
        return numbers.contains(-1) ? nil : numbers
    }

    static func text(_ numbers: some Sequence<Int>) -> String { numbers.map { $0 == 0 ? "." : "\($0)" }.joined() }

    /// As casas ao lado de cada casa.
    public var neighbors: [[Int]] { size.points.map { size.neighbors(of: $0).map(size.index) } }
}

/// Um arquivo inválido é recusado ao abrir.
extension FillingBoard: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let board = FillingBoard(rows: try container.decode([String].self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Tabuleiro de Regiões numeradas inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rows)
    }
}

/// Um grupo de casas ligadas com o mesmo número.
public struct FillingRegion: Equatable, Sendable {
    public let number: Int
    public let cells: [Int]
    /// As casas vazias em volta, por onde ela ainda cresce.
    public let exits: [Int]

    /// Todas as regiões, na ordem da primeira casa.
    static func all(in values: [Int], _ neighbors: [[Int]]) -> [FillingRegion] {
        var seen = Array(repeating: false, count: values.count), regions: [FillingRegion] = []
        for start in values.indices where values[start] != 0 && !seen[start] {
            var cells = [start], exits: [Int] = [], next = 0
            seen[start] = true
            while next < cells.count {
                for cell in neighbors[cells[next]] {
                    if values[cell] == 0 {
                        if !exits.contains(cell) { exits.append(cell) }
                    } else if values[cell] == values[start], !seen[cell] {
                        seen[cell] = true
                        cells.append(cell)
                    }
                }
                next += 1
            }
            regions.append(FillingRegion(number: values[start], cells: cells, exits: exits))
        }
        return regions
    }
}
