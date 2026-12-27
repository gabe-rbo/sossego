import SuiteCore

/// Diagonais (Slant): ponha uma diagonal em cada casa sem formar nenhum laço fechado.
/// Cada número diz exatamente quantas diagonais tocam aquele canto.
public enum SlantRules: GameRules {
    public typealias Options = SlantOptions
    public typealias State = SlantState
    public typealias Move = SlantMove

    public static let rulesVersion = 1
    public static let defaultOptions = SlantOptions(size: .small, difficulty: .easy)

    public static func newGame(options: SlantOptions, seed: UInt64) throws -> SlantState {
        SlantState(board: try SlantGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos vazios, casas repetidas ou fora do tabuleiro, e gestos que não mudam nada.
    /// Laços e números errados são aceitos: quem mostra o erro é `SlantAnalysis`.
    public static func applying(_ move: SlantMove, to state: SlantState) -> SlantState? {
        var next = state
        var visited: Set<GridPoint> = []
        for change in move.changes {
            guard state.board.size.contains(change.cell), visited.insert(change.cell).inserted else { return nil }
            next.set(change.slope, at: change.cell)
        }
        return next == state ? nil : next
    }

    public static func status(of state: SlantState) -> GameStatus {
        SlantAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public struct SlantOptions: Codable, Hashable, Sendable {
    public var size: SlantSize
    public var difficulty: SlantDifficulty

    public init(size: SlantSize, difficulty: SlantDifficulty) {
        self.size = size
        self.difficulty = difficulty
    }
}

/// O lado do tabuleiro quadrado.
public enum SlantSize: Int, CaseIterable, Codable, Sendable {
    case small = 6
    case medium = 9
    case large = 13

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum SlantDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta olhar um número de cada vez e não fechar laços.
    case easy
    /// Também é preciso combinar dois números vizinhos.
    case medium
    /// Também é preciso supor uma única diagonal e seguir as consequências diretas até um absurdo.
    /// Nunca se faz uma suposição dentro de outra.
    case hard

    public var title: String {
        switch self {
        case .easy: "Fácil"
        case .medium: "Médio"
        case .hard: "Difícil"
        }
    }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

// MARK: Posição

public struct SlantState: Codable, Equatable, Sendable {
    public let board: SlantBoard
    /// Linha por linha; `nil` nas casas vazias.
    public private(set) var slopes: [SlantSlope?]

    public init(board: SlantBoard) {
        self.board = board
        slopes = Array(repeating: nil, count: board.size.count)
    }

    /// Falha se a quantidade de casas não bate com o tabuleiro.
    public init?(board: SlantBoard, slopes: [SlantSlope?]) {
        guard slopes.count == board.size.count else { return nil }
        self.board = board
        self.slopes = slopes
    }

    public subscript(_ p: GridPoint) -> SlantSlope? { slopes[board.size.index(p)] }

    mutating func set(_ slope: SlantSlope?, at p: GridPoint) { slopes[board.size.index(p)] = slope }

    private enum CodingKeys: CodingKey { case board, slopes }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let board = try container.decode(SlantBoard.self, forKey: .board)
        let slopes = try container.decode([SlantSlope?].self, forKey: .slopes)
        guard let state = SlantState(board: board, slopes: slopes) else {
            throw DecodingError.dataCorruptedError(
                forKey: .slopes, in: container, debugDescription: "As diagonais não combinam com o tabuleiro.")
        }
        self = state
    }
}

// MARK: Jogada

/// Todas as mudanças de um gesto, para se desfazerem de uma vez.
public struct SlantMove: Codable, Equatable, Sendable {
    public struct Change: Codable, Equatable, Sendable {
        public let cell: GridPoint
        /// `nil` apaga.
        public let slope: SlantSlope?

        public init(cell: GridPoint, slope: SlantSlope?) {
            self.cell = cell
            self.slope = slope
        }
    }

    public let changes: [Change]

    public init(changes: [Change]) { self.changes = changes }

    public init(_ slope: SlantSlope?, at cell: GridPoint) { changes = [Change(cell: cell, slope: slope)] }
}
