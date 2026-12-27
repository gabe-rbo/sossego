import SuiteCore

/// Pérolas (Pearl, Masyu): um único laço, de casa em casa, passa por todas as pérolas.
/// Na branca ele segue reto e vira logo antes ou logo depois; na preta ele vira e segue reto nos dois lados.
public enum PearlRules: GameRules {
    public typealias Options = PearlOptions
    public typealias State = PearlState
    public typealias Move = PearlMove

    public static let rulesVersion = 1
    public static let defaultOptions = PearlOptions(size: .small, difficulty: .easy)

    public static func newGame(options: PearlOptions, seed: UInt64) throws -> PearlState {
        PearlState(board: try PearlGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos vazios ou que não mudam nada e traços repetidos ou inexistentes.
    /// Linhas que contrariam as pérolas são aceitas: quem mostra o erro é `PearlAnalysis`.
    public static func applying(_ move: PearlMove, to state: PearlState) -> PearlState? {
        var next = state
        var visited: Set<Int> = []
        for change in move.changes {
            guard state.marks.indices.contains(change.edge), visited.insert(change.edge).inserted else { return nil }
            next.set(change.mark, at: change.edge)
        }
        return next == state ? nil : next
    }

    public static func status(of state: PearlState) -> GameStatus {
        PearlAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public struct PearlOptions: Codable, Hashable, Sendable {
    public var size: PearlSize
    public var difficulty: PearlDifficulty

    public init(size: PearlSize, difficulty: PearlDifficulty) {
        self.size = size
        self.difficulty = difficulty
    }
}

/// O lado do tabuleiro quadrado, em casas.
public enum PearlSize: Int, CaseIterable, Codable, Sendable {
    case small = 6
    case medium = 9
    case large = 12

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum PearlDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta olhar uma pérola, uma casa ou um laço prestes a fechar de cada vez.
    case easy
    /// Também é preciso olhar uma pérola junto com as casas vizinhas e as pérolas que houver nelas.
    case medium
    /// Também é preciso supor um único traço e seguir as consequências diretas até um absurdo.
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

/// O que o jogador pôs em um traço.
public enum PearlMark: Character, CaseIterable, Sendable {
    case empty = "."
    case line = "-"
    /// Anotação do jogador: por aqui o laço não passa. Não influi na vitória.
    case blocked = "x"
}

public struct PearlState: Equatable, Sendable {
    public let board: PearlBoard
    /// Uma marca para cada traço, na ordem de `PearlBoard`.
    public private(set) var marks: [PearlMark]

    public init(board: PearlBoard) {
        self.board = board
        marks = Array(repeating: .empty, count: board.edgeCount)
    }

    /// Falha se a quantidade de marcas não bate com o tabuleiro.
    public init?(board: PearlBoard, marks: [PearlMark]) {
        guard marks.count == board.edgeCount else { return nil }
        self.board = board
        self.marks = marks
    }

    mutating func set(_ mark: PearlMark, at edge: Int) { marks[edge] = mark }
}

extension PearlState: Codable {
    private enum CodingKeys: CodingKey { case board, marks }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let board = try container.decode(PearlBoard.self, forKey: .board)
        let text = try container.decode(String.self, forKey: .marks)
        let marks = text.compactMap(PearlMark.init)
        guard marks.count == text.count, let state = PearlState(board: board, marks: marks) else {
            throw DecodingError.dataCorruptedError(
                forKey: .marks, in: container, debugDescription: "As marcas não combinam com o tabuleiro.")
        }
        self = state
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(board, forKey: .board)
        try container.encode(String(marks.map(\.rawValue)), forKey: .marks)
    }
}

// MARK: Jogada

/// Todas as mudanças de um gesto, para se desfazerem de uma vez.
public struct PearlMove: Codable, Equatable, Sendable {
    public struct Change: Equatable, Sendable {
        /// Na ordem de `PearlBoard`.
        public let edge: Int
        public let mark: PearlMark

        public init(edge: Int, mark: PearlMark) {
            self.edge = edge
            self.mark = mark
        }
    }

    public let changes: [Change]

    public init(changes: [Change]) { self.changes = changes }
    public init(_ mark: PearlMark, at edge: Int) { changes = [Change(edge: edge, mark: mark)] }
}

extension PearlMove.Change: Codable {
    private enum CodingKeys: CodingKey { case edge, mark }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .mark)
        guard text.count == 1, let mark = PearlMark(rawValue: Character(text)) else {
            throw DecodingError.dataCorruptedError(forKey: .mark, in: container, debugDescription: "Marca desconhecida.")
        }
        self.init(edge: try container.decode(Int.self, forKey: .edge), mark: mark)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(edge, forKey: .edge)
        try container.encode(String(mark.rawValue), forKey: .mark)
    }
}
