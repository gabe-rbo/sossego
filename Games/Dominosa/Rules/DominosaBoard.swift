import SuiteCore

/// Um dominó: dois números, o menor primeiro.
public struct DominosaPair: Hashable, Comparable, Sendable {
    public let low: Int
    public let high: Int

    public init(_ a: Int, _ b: Int) {
        low = min(a, b)
        high = max(a, b)
    }

    public var title: String { "\(low)-\(high)" }

    public static func < (a: Self, b: Self) -> Bool { (a.low, a.high) < (b.low, b.high) }
}

/// Os números impressos. Não muda durante a partida.
///
/// Um dominó cobre duas casas vizinhas, e cada par de vizinhas tem um índice: primeiro todos os pares da esquerda para a
/// direita, linha por linha, e depois todos os de cima para baixo.
public struct DominosaBoard: Hashable, Sendable {
    /// Os números vão de 0 até este.
    public let highest: Int
    /// Linha por linha.
    public let numbers: [Int]

    /// Falha se algum número está fora da faixa ou se faltam casas.
    public init?(highest: Int, numbers: [Int]) {
        guard (1...9).contains(highest), numbers.count == (highest + 1) * (highest + 2),
              numbers.allSatisfy({ (0...highest).contains($0) })
        else { return nil }
        self.highest = highest
        self.numbers = numbers
    }

    /// Uma linha de algarismos por fileira.
    public init?(rows: [String]) {
        guard rows.allSatisfy({ $0.count == rows.count + 1 }) else { return nil }
        self.init(highest: rows.count - 1, numbers: rows.joined().map { $0.isASCII ? $0.wholeNumberValue ?? -1 : -1 })
    }

    public var rows: [String] {
        (0..<size.rows).map { row in numbers[row * size.columns ..< (row + 1) * size.columns].map(String.init).joined() }
    }

    /// O bastante para o jogo completo de dominós, sem sobra.
    public var size: GridSize { GridSize(rows: highest + 1, columns: highest + 2) }

    /// Todos os dominós, cada um uma vez.
    public var pairs: [DominosaPair] { (0...highest).flatMap { low in (low...highest).map { DominosaPair(low, $0) } } }

    // MARK: Lugares

    public var placeCount: Int { size.rows * (size.columns - 1) + (size.rows - 1) * size.columns }

    /// O lugar que junta esta casa à vizinha, ou `nil` na borda.
    public func place(from cell: GridPoint, _ direction: GridDirection) -> Int? {
        guard size.contains(cell), size.contains(cell.moved(direction)) else { return nil }
        return switch direction {
        case .right: cell.row * (size.columns - 1) + cell.column
        case .left: cell.row * (size.columns - 1) + cell.column - 1
        case .down: size.rows * (size.columns - 1) + cell.row * size.columns + cell.column
        case .up: size.rows * (size.columns - 1) + (cell.row - 1) * size.columns + cell.column
        }
    }

    /// As duas casas do lugar, a da esquerda ou de cima primeiro.
    public func cells(of place: Int) -> [GridPoint] {
        let across = size.rows * (size.columns - 1)
        if place < across {
            let cell = GridPoint(place / (size.columns - 1), place % (size.columns - 1))
            return [cell, cell.moved(.right)]
        }
        let cell = GridPoint((place - across) / size.columns, (place - across) % size.columns)
        return [cell, cell.moved(.down)]
    }

    /// De dois a quatro lugares.
    public func places(around cell: GridPoint) -> [Int] { GridDirection.allCases.compactMap { place(from: cell, $0) } }

    public func number(at cell: GridPoint) -> Int { numbers[size.index(cell)] }

    /// O dominó que caberia neste lugar.
    public func pair(at place: Int) -> DominosaPair {
        let cells = cells(of: place)
        return DominosaPair(number(at: cells[0]), number(at: cells[1]))
    }
}

/// Um arquivo inválido é recusado ao abrir.
extension DominosaBoard: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let board = DominosaBoard(rows: try container.decode([String].self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Tabuleiro de Dominó escondido inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rows)
    }
}
