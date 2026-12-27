import SuiteCore

/// Maré de cores (Flood): a área do canto troca de cor e engole as vizinhas, até a grade ter uma cor só.
public enum FloodRules: GameRules {
    public typealias Options = FloodOptions
    public typealias State = FloodState
    public typealias Move = FloodMove

    public static let rulesVersion = 1
    public static let defaultOptions = FloodOptions()

    public static func newGame(options: FloodOptions, seed: UInt64) throws -> FloodState {
        try FloodGenerator.start(options: options, seed: seed)
    }

    public static func applying(_ move: FloodMove, to state: FloodState) -> FloodState? {
        switch move {
        case .fill(let color): state.filling(color)
        case .back(let count): state.goingBack(count)
        }
    }

    public static func status(of state: FloodState) -> GameStatus {
        if state.isUniform { return .finished(.solved) }
        return state.movesLeft == 0 ? .finished(.lost) : .playing
    }
}

// MARK: Opções

public enum FloodLevel: Int, CaseIterable, Codable, Sendable {
    case easy, medium, hard

    public var title: String {
        switch self {
        case .easy: "Fácil"
        case .medium: "Médio"
        case .hard: "Difícil"
        }
    }

    /// Quantas jogadas sobram além das que a busca do jogo gastou.
    func slack(over moves: Int) -> Int {
        switch self {
        case .easy: (moves + 3) / 4
        case .medium: (moves + 9) / 10
        case .hard: 0
        }
    }
}

public struct FloodOptions: Codable, Hashable, Sendable {
    public static let sides = [8, 12, 16]
    public static let colorCounts = 4...7

    public var side: Int
    public var colors: Int
    public var level: FloodLevel

    public init(side: Int = 12, colors: Int = 6, level: FloodLevel = .easy) {
        self.side = side
        self.colors = colors
        self.level = level
    }

    var isValid: Bool { Self.sides.contains(side) && Self.colorCounts.contains(colors) }
}

// MARK: Posição

public struct FloodState: Equatable, Sendable {
    public let size: GridSize
    /// Quantas cores o jogo usa, mesmo as que já sumiram da grade.
    public let colors: Int
    public let limit: Int
    let start: [Int]
    /// A cor de cada casa, linha por linha.
    public private(set) var cells: [Int]
    /// As cores escolhidas até aqui.
    public private(set) var trail: [Int] = []

    /// Falha se a grade já tem uma cor só, ou se há cores demais ou de menos.
    public init?(size: GridSize, cells: [Int], colors: Int, limit: Int) {
        guard (2...16).contains(size.rows), (2...16).contains(size.columns), cells.count == size.count,
              (2...FloodOptions.colorCounts.upperBound).contains(colors), cells.allSatisfy((0..<colors).contains),
              limit > 0, cells.contains(where: { $0 != cells[0] }) else { return nil }
        self.size = size
        self.colors = colors
        self.limit = limit
        start = cells
        self.cells = cells
    }

    public var color: Int { cells[0] }
    public var movesLeft: Int { limit - trail.count }
    public var isUniform: Bool { cells.allSatisfy { $0 == cells[0] } }

    /// As casas da área do canto.
    public var area: Set<Int> { Self.area(cells, size) }

    /// As cores que encostam na área. Só elas podem ser escolhidas: as outras gastariam uma jogada sem ganhar nada.
    public var reachable: Set<Int> {
        let area = area
        return Set(area.flatMap { size.neighbors(of: size.point($0)).map(size.index) }.filter { !area.contains($0) }.map { cells[$0] })
    }

    static func area(_ cells: [Int], _ size: GridSize) -> Set<Int> {
        var area: Set = [0], pending = [0]
        while let index = pending.popLast() {
            for neighbor in size.neighbors(of: size.point(index)).map(size.index) where cells[neighbor] == cells[0] && area.insert(neighbor).inserted {
                pending.append(neighbor)
            }
        }
        return area
    }

    fileprivate func filling(_ color: Int) -> FloodState? {
        guard movesLeft > 0, reachable.contains(color) else { return nil }
        var next = self
        for index in area { next.cells[index] = color }
        next.trail.append(color)
        return next
    }

    fileprivate func goingBack(_ count: Int) -> FloodState? {
        guard count > 0, count <= trail.count else { return nil }
        return position(after: trail.count - count)
    }

    /// A posição depois das primeiras jogadas desta partida.
    func position(after count: Int) -> FloodState {
        var state = self
        (state.cells, state.trail) = (start, [])
        for color in trail.prefix(count) { state = state.filling(color)! }
        return state
    }
}

/// Salva o começo e as cores escolhidas. Ao abrir, a partida é refeita, e uma jogada impossível recusa o arquivo.
extension FloodState: Codable {
    private enum CodingKeys: CodingKey { case start, colors, limit, trail }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func broken(_ key: CodingKeys) -> DecodingError {
            .dataCorruptedError(forKey: key, in: container, debugDescription: "Partida de Maré de cores inválida.")
        }
        let rows = try container.decode([String].self, forKey: .start)
        let cells = rows.flatMap { $0.map { $0.wholeNumberValue ?? -1 } }
        guard let columns = rows.first?.count, rows.allSatisfy({ $0.count == columns }),
              var state = FloodState(
                size: GridSize(rows: rows.count, columns: columns), cells: cells,
                colors: try container.decode(Int.self, forKey: .colors), limit: try container.decode(Int.self, forKey: .limit))
        else { throw broken(.start) }
        for color in try container.decode([Int].self, forKey: .trail) {
            guard let next = state.filling(color) else { throw broken(.trail) }
            state = next
        }
        self = state
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        let rows = (0..<size.rows).map { row in start[row * size.columns..<(row + 1) * size.columns].map(String.init).joined() }
        try container.encode(rows, forKey: .start)
        try container.encode(colors, forKey: .colors)
        try container.encode(limit, forKey: .limit)
        try container.encode(trail, forKey: .trail)
    }
}

// MARK: Jogada

public enum FloodMove: Codable, Equatable, Sendable {
    case fill(Int)
    /// Volta tantas jogadas de uma vez. É o que a dica oferece quando as que restam não bastam.
    case back(Int)
}
