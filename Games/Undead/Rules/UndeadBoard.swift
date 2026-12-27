import SuiteCore

public enum UndeadMonster: Int, CaseIterable, Codable, Sendable {
    case ghost, vampire, zombie

    /// Se aparece para quem olha: o fantasma só pelo espelho, o vampiro só direto, o zumbi dos dois jeitos.
    public func isSeen(reflected: Bool) -> Bool {
        switch self {
        case .ghost: reflected
        case .vampire: !reflected
        case .zombie: true
        }
    }
}

/// Um espelho na diagonal de uma casa, com o nome do lado que fica mais alto.
public enum UndeadMirror: Character, CaseIterable, Sendable {
    case risingRight = "/"
    case risingLeft = "\\"

    /// Para onde segue o olhar que chega nesta direção.
    public func reflect(_ direction: GridDirection) -> GridDirection {
        switch (self, direction) {
        case (.risingRight, .up): .right
        case (.risingRight, .right): .up
        case (.risingRight, .down): .left
        case (.risingRight, .left): .down
        case (.risingLeft, .up): .left
        case (.risingLeft, .left): .up
        case (.risingLeft, .down): .right
        case (.risingLeft, .right): .down
        }
    }
}

/// O caminho do olhar entre duas pistas. É o mesmo nos dois sentidos.
public struct UndeadSightline: Equatable, Sendable {
    /// Uma casa de monstro no caminho.
    public struct Stop: Equatable, Sendable {
        public let cell: Int
        /// Se há um espelho antes dela para quem olha da primeira pista e para quem olha da segunda.
        public let isReflected: [Bool]
    }

    /// As duas pistas, em ordem.
    public let clues: [Int]
    /// Todas as casas do caminho, com os espelhos, a partir da primeira pista.
    public let path: [Int]
    /// Só as casas de monstros, na mesma ordem.
    public let stops: [Stop]
}

/// Os espelhos, as pistas da borda e quantos monstros há de cada tipo. Não muda durante a partida.
public struct UndeadBoard: Hashable, Sendable {
    public let size: GridSize
    /// `nil` onde mora um monstro.
    public let mirrors: [UndeadMirror?]
    /// Quantos monstros se veem de cada lugar da borda, no sentido do relógio a partir do canto de cima, à esquerda.
    public let clues: [Int]
    /// Quantos há de cada tipo, na ordem de `UndeadMonster`.
    public let totals: [Int]

    /// Falha se as contas são impossíveis à primeira vista ou se algum olhar passa duas vezes pela mesma casa de monstro.
    public init?(size: GridSize, mirrors: [UndeadMirror?], clues: [Int], totals: [Int]) {
        guard (1...9).contains(size.rows), (1...9).contains(size.columns), mirrors.count == size.count,
              clues.count == Self.clueCount(size), totals.count == UndeadMonster.allCases.count, totals.allSatisfy({ $0 >= 0 }),
              totals.reduce(0, +) == mirrors.count(where: { $0 == nil }),
              let lines = Self.sightlines(size, mirrors),
              lines.allSatisfy({ line in line.clues.allSatisfy { (0...line.stops.count).contains(clues[$0]) } })
        else { return nil }
        self.size = size
        self.mirrors = mirrors
        self.clues = clues
        self.totals = totals
    }

    /// Uma linha de texto por fileira: `/` e `\` são espelhos, `.` é um lugar de monstro.
    public init?(rows: [String], clues: [Int], totals: [Int]) {
        guard let columns = rows.first?.count, columns > 0, rows.allSatisfy({ $0.count == columns }),
              rows.joined().allSatisfy({ $0 == "." || UndeadMirror(rawValue: $0) != nil })
        else { return nil }
        self.init(size: GridSize(rows: rows.count, columns: columns), mirrors: rows.joined().map(UndeadMirror.init), clues: clues, totals: totals)
    }

    public var rows: [String] {
        (0..<size.rows).map { row in
            String((0..<size.columns).map { mirrors[row * size.columns + $0]?.rawValue ?? "." })
        }
    }

    // MARK: Pistas

    public static func clueCount(_ size: GridSize) -> Int { 2 * (size.rows + size.columns) }

    /// A casa por onde o olhar de uma pista entra, e em que direção.
    public static func entry(ofClue clue: Int, _ size: GridSize) -> (point: GridPoint, direction: GridDirection) {
        let (rows, columns) = (size.rows, size.columns)
        switch clue {
        case ..<columns: return (GridPoint(0, clue), .down)
        case ..<(columns + rows): return (GridPoint(clue - columns, columns - 1), .left)
        case ..<(2 * columns + rows): return (GridPoint(rows - 1, 2 * columns + rows - 1 - clue), .up)
        default: return (GridPoint(2 * (columns + rows) - 1 - clue, 0), .right)
        }
    }

    /// A pista por onde sai um olhar que deixa o tabuleiro nesta casa e direção.
    private static func clue(leaving point: GridPoint, _ direction: GridDirection, _ size: GridSize) -> Int {
        let (rows, columns) = (size.rows, size.columns)
        return switch direction {
        case .up: point.column
        case .right: columns + point.row
        case .down: 2 * columns + rows - 1 - point.column
        case .left: 2 * (columns + rows) - 1 - point.row
        }
    }

    /// Um por par de pistas, ou `nil` se algum passa duas vezes pela mesma casa de monstro.
    static func sightlines(_ size: GridSize, _ mirrors: [UndeadMirror?]) -> [UndeadSightline]? {
        var isDone = Array(repeating: false, count: clueCount(size)), result: [UndeadSightline] = []
        for start in isDone.indices where !isDone[start] {
            var (point, direction) = entry(ofClue: start, size), path: [Int] = [], before: [Int] = [], cells: [Int] = [], mirrorCount = 0
            while true {
                let cell = size.index(point)
                path.append(cell)
                if let mirror = mirrors[cell] {
                    mirrorCount += 1
                    direction = mirror.reflect(direction)
                } else {
                    cells.append(cell)
                    before.append(mirrorCount)
                }
                guard size.contains(point.moved(direction)) else { break }
                point = point.moved(direction)
            }
            guard Set(cells).count == cells.count else { return nil }
            let end = clue(leaving: point, direction, size)
            isDone[start] = true
            isDone[end] = true
            result.append(UndeadSightline(
                clues: [start, end], path: path,
                stops: zip(cells, before).map { .init(cell: $0, isReflected: [$1 > 0, $1 < mirrorCount]) }))
        }
        return result
    }

    /// Calcule uma vez e reutilize.
    public var sightlines: [UndeadSightline] { Self.sightlines(size, mirrors)! }
}

/// Um arquivo inválido é recusado ao abrir.
extension UndeadBoard: Codable {
    private enum CodingKeys: CodingKey { case rows, clues, totals }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let board = UndeadBoard(
            rows: try container.decode([String].self, forKey: .rows), clues: try container.decode([Int].self, forKey: .clues),
            totals: try container.decode([Int].self, forKey: .totals))
        else {
            throw DecodingError.dataCorruptedError(forKey: .rows, in: container, debugDescription: "Tabuleiro de Monstros e espelhos inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rows, forKey: .rows)
        try container.encode(clues, forKey: .clues)
        try container.encode(totals, forKey: .totals)
    }
}
