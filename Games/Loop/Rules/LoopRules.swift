import SuiteCore

/// Laço (Loopy, Fences): ligue cantos vizinhos e forme um único laço, sem cruzamentos nem pontas soltas.
/// O número em uma casa diz quantos dos quatro lados dela fazem parte do laço.
public enum LoopRules: GameRules {
    public typealias Options = LoopOptions
    public typealias State = LoopState
    public typealias Move = LoopMove

    public static let rulesVersion = 1
    public static let defaultOptions = LoopOptions(size: .small, difficulty: .easy)

    public static func newGame(options: LoopOptions, seed: UInt64) throws -> LoopState {
        LoopState(board: try LoopGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos vazios ou que não mudam nada e traços repetidos ou inexistentes.
    /// Linhas que contrariam os números são aceitas: quem mostra o erro é `LoopAnalysis`.
    public static func applying(_ move: LoopMove, to state: LoopState) -> LoopState? {
        var next = state
        var visited: Set<Int> = []
        for change in move.changes {
            guard state.marks.indices.contains(change.edge), visited.insert(change.edge).inserted else { return nil }
            next.set(change.mark, at: change.edge)
        }
        return next == state ? nil : next
    }

    public static func status(of state: LoopState) -> GameStatus {
        LoopAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public struct LoopOptions: Codable, Hashable, Sendable {
    public var size: LoopSize
    public var difficulty: LoopDifficulty

    public init(size: LoopSize, difficulty: LoopDifficulty) {
        self.size = size
        self.difficulty = difficulty
    }
}

/// O lado do tabuleiro quadrado, em casas.
public enum LoopSize: Int, CaseIterable, Codable, Sendable {
    case small = 7
    case medium = 10
    case large = 14

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum LoopDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta olhar um número, um canto ou um laço prestes a fechar de cada vez.
    case easy
    /// Também é preciso olhar um número junto com os seus quatro cantos.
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
public enum LoopMark: Character, CaseIterable, Sendable {
    case empty = "."
    case line = "-"
    /// Anotação do jogador: por aqui o laço não passa. Não influi na vitória.
    case blocked = "x"
}

public struct LoopState: Equatable, Sendable {
    public let board: LoopBoard
    /// Uma marca para cada traço, na ordem de `LoopBoard`.
    public private(set) var marks: [LoopMark]

    public init(board: LoopBoard) {
        self.board = board
        marks = Array(repeating: .empty, count: board.edgeCount)
    }

    /// Falha se a quantidade de marcas não bate com o tabuleiro.
    public init?(board: LoopBoard, marks: [LoopMark]) {
        guard marks.count == board.edgeCount else { return nil }
        self.board = board
        self.marks = marks
    }

    mutating func set(_ mark: LoopMark, at edge: Int) { marks[edge] = mark }
}

extension LoopState: Codable {
    private enum CodingKeys: CodingKey { case board, marks }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let board = try container.decode(LoopBoard.self, forKey: .board)
        let text = try container.decode(String.self, forKey: .marks)
        let marks = text.compactMap(LoopMark.init)
        guard marks.count == text.count, let state = LoopState(board: board, marks: marks) else {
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
public struct LoopMove: Codable, Equatable, Sendable {
    public struct Change: Equatable, Sendable {
        /// Na ordem de `LoopBoard`.
        public let edge: Int
        public let mark: LoopMark

        public init(edge: Int, mark: LoopMark) {
            self.edge = edge
            self.mark = mark
        }
    }

    public let changes: [Change]

    public init(changes: [Change]) { self.changes = changes }
    public init(_ mark: LoopMark, at edge: Int) { changes = [Change(edge: edge, mark: mark)] }
}

extension LoopMove.Change: Codable {
    private enum CodingKeys: CodingKey { case edge, mark }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .mark)
        guard text.count == 1, let mark = LoopMark(rawValue: Character(text)) else {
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
