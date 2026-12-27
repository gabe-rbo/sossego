import SuiteCore

public enum UnrulyMark: Character, CaseIterable, Sendable {
    case empty = "."
    case zero = "0"
    case one = "1"

    /// O outro algarismo. Vazio continua vazio.
    public var opposite: UnrulyMark {
        switch self {
        case .empty: .empty
        case .zero: .one
        case .one: .zero
        }
    }
}

/// O tabuleiro impresso: as casas que já vêm preenchidas. Não muda durante a partida.
public struct UnrulyBoard: Hashable, Sendable {
    /// O lado, sempre par.
    public let side: Int
    /// Linha por linha.
    public let givens: [UnrulyMark]

    /// Falha se o lado é ímpar ou passa de 16, ou se faltam casas.
    public init?(side: Int, givens: [UnrulyMark]) {
        guard side >= 2, side <= 16, side % 2 == 0, givens.count == side * side else { return nil }
        self.side = side
        self.givens = givens
    }

    /// Uma linha de texto por fileira, com `0`, `1` e `.`.
    public init?(rows: [String]) {
        let marks = rows.joined().compactMap(UnrulyMark.init)
        guard rows.allSatisfy({ $0.count == rows.count }), marks.count == rows.count * rows.count else { return nil }
        self.init(side: rows.count, givens: marks)
    }

    public var rows: [String] {
        (0..<side).map { row in String(givens[row * side ..< (row + 1) * side].map(\.rawValue)) }
    }

    public var size: GridSize { GridSize(rows: side, columns: side) }

    /// As casas de uma fileira: primeiro as linhas, depois as colunas.
    public func cells(ofLine line: Int) -> [Int] {
        (0..<side).map { line < side ? line * side + $0 : $0 * side + line - side }
    }
}

/// Um arquivo inválido é recusado ao abrir.
extension UnrulyBoard: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let board = UnrulyBoard(rows: try container.decode([String].self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Tabuleiro de Binário inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rows)
    }
}
