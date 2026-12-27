import SuiteCore

public enum SinglesMark: Character, CaseIterable, Sendable {
    case empty = "."
    /// Riscada do tabuleiro.
    case shaded = "#"
    /// Anotação do jogador: esta casa fica.
    case kept = "o"

    /// A outra marca. Vazio continua vazio.
    var opposite: SinglesMark {
        switch self {
        case .empty: .empty
        case .shaded: .kept
        case .kept: .shaded
        }
    }
}

/// Os números impressos. Não muda durante a partida.
public struct SinglesBoard: Hashable, Sendable {
    public let size: GridSize
    /// Linha por linha, a partir de 1.
    public let numbers: [Int]

    /// Falha se algum número está fora da faixa ou se faltam casas.
    public init?(size: GridSize, numbers: [Int]) {
        // O raciocínio guarda as casas em 128 bits, com uma coluna de sobra.
        guard size.rows > 1, size.columns > 1, size.rows <= 10, size.columns <= 11, numbers.count == size.count,
              numbers.allSatisfy({ (1...max(size.rows, size.columns)).contains($0) })
        else { return nil }
        self.size = size
        self.numbers = numbers
    }

    public init?(rows: [[Int]]) {
        guard let columns = rows.first?.count, rows.allSatisfy({ $0.count == columns }) else { return nil }
        self.init(size: GridSize(rows: rows.count, columns: columns), numbers: rows.flatMap { $0 })
    }

    public var rows: [[Int]] {
        (0..<size.rows).map { row in Array(numbers[row * size.columns ..< (row + 1) * size.columns]) }
    }

    /// As casas de cada linha e, depois, de cada coluna.
    public var lines: [[Int]] {
        (0..<size.rows).map { row in (0..<size.columns).map { row * size.columns + $0 } }
            + (0..<size.columns).map { column in (0..<size.rows).map { $0 * size.columns + column } }
    }

    /// As casas ao lado de cada casa.
    public var neighbors: [[Int]] { size.points.map { size.neighbors(of: $0).map(size.index) } }

    /// Para cada casa, as outras da mesma linha ou coluna com o mesmo número.
    public var twins: [[Int]] {
        var result: [[Int]] = Array(repeating: [], count: numbers.count)
        for line in lines {
            for cell in line { result[cell] += line.filter { $0 != cell && numbers[$0] == numbers[cell] } }
        }
        return result
    }
}

/// Um arquivo inválido é recusado ao abrir.
extension SinglesBoard: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let board = SinglesBoard(rows: try container.decode([[Int]].self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Tabuleiro de Repetidos inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rows)
    }
}
