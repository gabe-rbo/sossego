import SuiteCore

public enum GomokuColor: UInt8, CaseIterable, Codable, Hashable, Sendable {
    /// Começa.
    case black
    case white

    public var opposite: GomokuColor { self == .black ? .white : .black }
    public var name: String { self == .black ? "Pretas" : "Brancas" }
}

/// O tabuleiro de quinze por quinze. Cada fileira guarda um bit por coluna para cada cor.
public struct GomokuBoard: Hashable, Sendable {
    public static let side = 15
    public static let size = GridSize(rows: side, columns: side)
    public static let center = GridPoint(side / 2, side / 2)
    static let steps = [(0, 1), (1, 0), (1, 1), (1, -1)]

    private(set) var black: SIMD16<UInt16> = .zero
    private(set) var white: SIMD16<UInt16> = .zero
    public private(set) var count = 0

    public init() {}

    public func color(at point: GridPoint) -> GomokuColor? {
        guard Self.size.contains(point) else { return nil }
        let bit = UInt16(1) << UInt16(point.column)
        return black[point.row] & bit != 0 ? .black : white[point.row] & bit != 0 ? .white : nil
    }

    public var isFull: Bool { count == Self.side * Self.side }

    /// A casa deve estar livre.
    mutating func place(_ color: GomokuColor, at point: GridPoint) {
        let bit = UInt16(1) << UInt16(point.column)
        if color == .black { black[point.row] |= bit } else { white[point.row] |= bit }
        count += 1
    }

    /// As pedras das linhas que vencem passando por `point`. Vazio se não há nenhuma.
    ///
    /// - Parameter exactly: seis ou mais seguidas não valem.
    public func line(through point: GridPoint, exactly: Bool) -> Set<GridPoint> {
        guard let color = color(at: point) else { return [] }
        var stones: Set<GridPoint> = []
        for (down, right) in Self.steps {
            var line = [point]
            for sign in [1, -1] {
                var next = GridPoint(point.row + sign * down, point.column + sign * right)
                while self.color(at: next) == color {
                    line.append(next)
                    next = GridPoint(next.row + sign * down, next.column + sign * right)
                }
            }
            if exactly ? line.count == 5 : line.count >= 5 { stones.formUnion(line) }
        }
        return stones
    }
}

extension GomokuBoard: Codable {
    /// Uma linha por fileira, de cima para baixo: `.` vazia, `X` preta, `O` branca. É também o formato salvo.
    public init?(_ text: String) {
        let lines = text.split(separator: "\n").map { $0.filter { $0 != " " } }
        guard lines.count == Self.side, lines.allSatisfy({ $0.count == Self.side }) else { return nil }
        for (row, line) in lines.enumerated() {
            for (column, character) in line.enumerated() where character != "." {
                guard character == "X" || character == "O" else { return nil }
                place(character == "X" ? .black : .white, at: GridPoint(row, column))
            }
        }
    }

    public var text: String {
        (0..<Self.side).map { row in
            (0..<Self.side).map { column in
                switch color(at: GridPoint(row, column)) {
                case nil: "."
                case .black: "X"
                case .white: "O"
                }
            }.joined()
        }.joined(separator: "\n")
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let board = GomokuBoard(try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Tabuleiro impossível")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }
}
