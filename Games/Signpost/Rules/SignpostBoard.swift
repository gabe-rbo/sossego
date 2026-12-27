import SuiteCore

/// Para onde uma seta aponta, no sentido horário a partir de cima.
public enum SignpostArrow: Int, CaseIterable, Sendable {
    case north, northeast, east, southeast, south, southwest, west, northwest

    public var step: (rows: Int, columns: Int) {
        let steps = [(-1, 0), (-1, 1), (0, 1), (1, 1), (1, 0), (1, -1), (0, -1), (-1, -1)]
        return (steps[rawValue].0, steps[rawValue].1)
    }

    /// A direção de uma casa a outra, ou `nil` se elas não se alinham em nenhuma das oito.
    public init?(from start: GridPoint, to end: GridPoint) {
        let (rows, columns) = (end.row - start.row, end.column - start.column)
        guard (rows, columns) != (0, 0), rows == 0 || columns == 0 || abs(rows) == abs(columns) else { return nil }
        self = Self.allCases.first { $0.step == (rows.signum(), columns.signum()) }!
    }
}

/// O tabuleiro impresso: uma seta por casa, menos na última, e alguns números. Não muda durante a partida.
public struct SignpostBoard: Hashable, Sendable {
    public static let mostCells = 63

    public let size: GridSize
    /// Linha por linha. `nil` só na última casa da sequência.
    public let arrows: [SignpostArrow?]
    /// Linha por linha. O 1 e o último número estão sempre à vista.
    public let numbers: [Int?]

    public var count: Int { size.count }
    public let first: Int
    public let last: Int

    /// Falha se falta o 1 ou o último número, se há número repetido ou fora da sequência, ou se a casa sem seta não é a última.
    public init?(size: GridSize, arrows: [SignpostArrow?], numbers: [Int?]) {
        let shown = numbers.compactMap(\.self)
        guard size.count <= Self.mostCells, size.count > 1, arrows.count == size.count, numbers.count == size.count,
              shown.allSatisfy((1...size.count).contains), Set(shown).count == shown.count,
              let first = numbers.firstIndex(of: 1), let last = numbers.firstIndex(of: size.count),
              arrows.indices.allSatisfy({ (arrows[$0] == nil) == ($0 == last) })
        else { return nil }
        self.size = size
        self.arrows = arrows
        self.numbers = numbers
        self.first = first
        self.last = last
    }

    /// As casas para onde a seta aponta, da mais próxima à mais distante.
    public func targets(of cell: Int) -> [Int] {
        guard let step = arrows[cell]?.step else { return [] }
        var result: [Int] = [], point = size.point(cell)
        while true {
            point = GridPoint(point.row + step.rows, point.column + step.columns)
            guard size.contains(point) else { return result }
            result.append(size.index(point))
        }
    }

    /// O mesmo desenho com outros números à vista.
    func with(numbers: [Int?]) -> SignpostBoard { SignpostBoard(size: size, arrows: arrows, numbers: numbers)! }
}

/// Salvo como texto: em cada casa, um algarismo de 0 a 7 para a direção, em sentido horário a partir de cima, ou `*` na última.
extension SignpostBoard: Codable {
    private enum CodingKeys: CodingKey { case arrows, numbers }

    /// Em `numbers`, 0 é casa sem número.
    public init?(arrows rows: [String], numbers: [Int]) {
        guard let columns = rows.first?.count, columns > 0, rows.allSatisfy({ $0.count == columns }) else { return nil }
        var arrows: [SignpostArrow?] = []
        for symbol in rows.joined() {
            if symbol == "*" {
                arrows.append(nil)
            } else if symbol.isASCII, let arrow = symbol.wholeNumberValue.flatMap(SignpostArrow.init) {
                arrows.append(arrow)
            } else {
                return nil
            }
        }
        self.init(size: GridSize(rows: rows.count, columns: columns), arrows: arrows, numbers: numbers.map { $0 == 0 ? nil : $0 })
    }

    public var rows: [String] {
        (0..<size.rows).map { row in
            arrows[row * size.columns ..< (row + 1) * size.columns].map { $0.map { String($0.rawValue) } ?? "*" }.joined()
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let board = SignpostBoard(
            arrows: try container.decode([String].self, forKey: .arrows),
            numbers: try container.decode([Int].self, forKey: .numbers))
        else {
            throw DecodingError.dataCorruptedError(forKey: .arrows, in: container, debugDescription: "Tabuleiro de Setas inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rows, forKey: .arrows)
        try container.encode(numbers.map { $0 ?? 0 }, forKey: .numbers)
    }
}
