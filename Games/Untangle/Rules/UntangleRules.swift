import SuiteCore

/// Desembaraçar (Untangle): arraste os pontos até que nenhuma ligação cruze outra.
public enum UntangleRules: GameRules {
    public typealias Options = UntangleOptions
    public typealias State = UntangleState
    public typealias Move = UntangleMove

    public static let rulesVersion = 1
    public static let defaultOptions = UntangleOptions()

    public static func newGame(options: UntangleOptions, seed: UInt64) throws -> UntangleState {
        UntangleState(board: try UntangleGenerator.board(options: options, seed: seed))
    }

    /// Recusa pontos inexistentes, lugares fora da mesa e gestos que não mudam nada.
    public static func applying(_ move: UntangleMove, to state: UntangleState) -> UntangleState? {
        guard state.points.indices.contains(move.point), UntangleBoard.contains(move.place), state.points[move.point] != move.place
        else { return nil }
        var next = state
        next.points[move.point] = move.place
        return next
    }

    /// Qualquer desenho sem cruzamentos vence, mesmo que não seja o do gerador.
    public static func status(of state: UntangleState) -> GameStatus {
        state.tangles.count == 0 ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public enum UntangleSize: Int, CaseIterable, Codable, Sendable {
    case tiny = 8, small = 12, medium = 18, large = 26

    public var title: String { "\(rawValue) pontos" }
}

/// Quantas ligações há. Quanto mais ligações, menos desenhos sem cruzamento existem.
public enum UntangleDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Poucas ligações, com muita folga.
    case easy
    case medium
    /// Muitas ligações, e tirar dois pontos quaisquer não separa o resto. Nesses grafos, o desenho sem cruzamentos é
    /// essencialmente um só: mudam as distâncias, a face de fora e o espelho, nunca quem é vizinho de quem.
    case hard

    public var title: String {
        switch self {
        case .easy: "Fácil"
        case .medium: "Médio"
        case .hard: "Difícil"
        }
    }

    /// Quantas ligações por ponto, em décimos.
    var density: Int {
        switch self {
        case .easy: 13
        case .medium: 17
        case .hard: 21
        }
    }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

public struct UntangleOptions: Codable, Hashable, Sendable {
    public var size: UntangleSize
    public var difficulty: UntangleDifficulty

    public init(size: UntangleSize = .small, difficulty: UntangleDifficulty = .easy) {
        self.size = size
        self.difficulty = difficulty
    }
}

// MARK: Posição

public struct UntangleState: Equatable, Sendable {
    public let board: UntangleBoard
    public fileprivate(set) var points: [UntanglePoint]

    public init(board: UntangleBoard) {
        self.board = board
        points = board.start
    }

    /// Falha se faltam pontos ou se algum está fora da mesa.
    public init?(board: UntangleBoard, points: [UntanglePoint]) {
        guard points.count == board.start.count, points.allSatisfy(UntangleBoard.contains) else { return nil }
        self.board = board
        self.points = points
    }

    /// Calcule uma vez por posição e reutilize.
    public var tangles: UntangleTangles { UntangleTangles(of: points, board.edges) }
}

extension UntangleState: Codable {
    private enum CodingKeys: CodingKey { case board, points }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let state = UntangleState(
            board: try container.decode(UntangleBoard.self, forKey: .board), points: try container.decode([UntanglePoint].self, forKey: .points))
        else {
            throw DecodingError.dataCorruptedError(forKey: .points, in: container, debugDescription: "Os pontos não combinam com o grafo.")
        }
        self = state
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(board, forKey: .board)
        try container.encode(points, forKey: .points)
    }
}

/// Leva um ponto a um lugar da mesa.
public struct UntangleMove: Codable, Equatable, Sendable {
    public let point: Int
    public let place: UntanglePoint

    public init(_ point: Int, to place: UntanglePoint) {
        self.point = point
        self.place = place
    }
}
