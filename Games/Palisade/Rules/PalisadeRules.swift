import SuiteCore

/// Cercas (Palisade): divida o tabuleiro em regiões com a mesma quantidade de casas.
/// O número em uma casa diz quantos dos quatro lados dela têm cerca, com a borda.
public enum PalisadeRules: GameRules {
    public typealias Options = PalisadeOptions
    public typealias State = PalisadeState
    public typealias Move = PalisadeMove

    public static let rulesVersion = 1
    public static let defaultOptions = PalisadeOptions(size: .small, difficulty: .easy)

    public static func newGame(options: PalisadeOptions, seed: UInt64) throws -> PalisadeState {
        PalisadeState(board: try PalisadeGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos vazios ou que não mudam nada e traços repetidos, inexistentes ou da borda.
    /// Cercas que contrariam os números são aceitas: quem mostra o erro é `PalisadeAnalysis`.
    public static func applying(_ move: PalisadeMove, to state: PalisadeState) -> PalisadeState? {
        var next = state
        var visited: Set<Int> = []
        for change in move.changes {
            guard state.marks.indices.contains(change.edge), state.board.cells(beside: change.edge) != nil,
                  visited.insert(change.edge).inserted else { return nil }
            next.set(change.mark, at: change.edge)
        }
        return next == state ? nil : next
    }

    public static func status(of state: PalisadeState) -> GameStatus {
        PalisadeAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public struct PalisadeOptions: Codable, Hashable, Sendable {
    public var size: PalisadeSize
    public var difficulty: PalisadeDifficulty

    public init(size: PalisadeSize, difficulty: PalisadeDifficulty) {
        self.size = size
        self.difficulty = difficulty
    }
}

/// O lado do tabuleiro quadrado, em casas. Cada região também tem essa quantidade de casas.
public enum PalisadeSize: Int, CaseIterable, Codable, Sendable {
    case small = 5
    case medium = 7
    case large = 9

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum PalisadeDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta olhar um número ou uma região de cada vez.
    case easy
    /// Também é preciso ver se sobra espaço para uma região crescer e comparar as formas de cumprir um número.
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
public enum PalisadeMark: Character, CaseIterable, Sendable {
    case empty = "."
    case fence = "#"
    /// Anotação do jogador: as duas casas ficam juntas. Não influi na vitória.
    case open = "o"
}

public struct PalisadeState: Equatable, Sendable {
    public let board: PalisadeBoard
    /// Uma marca para cada traço, na ordem de `PalisadeBoard`.
    public private(set) var marks: [PalisadeMark]

    public init(board: PalisadeBoard) {
        self.board = board
        marks = (0..<board.edgeCount).map { board.cells(beside: $0) == nil ? .fence : .empty }
    }

    /// Falha se as marcas não combinam com o tabuleiro ou se falta cerca na borda.
    public init?(board: PalisadeBoard, marks: [PalisadeMark]) {
        guard marks.count == board.edgeCount,
              marks.indices.allSatisfy({ marks[$0] == .fence || board.cells(beside: $0) != nil })
        else { return nil }
        self.board = board
        self.marks = marks
    }

    mutating func set(_ mark: PalisadeMark, at edge: Int) { marks[edge] = mark }
}

extension PalisadeState: Codable {
    private enum CodingKeys: CodingKey { case board, marks }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let board = try container.decode(PalisadeBoard.self, forKey: .board)
        let text = try container.decode(String.self, forKey: .marks)
        let marks = text.compactMap(PalisadeMark.init)
        guard marks.count == text.count, let state = PalisadeState(board: board, marks: marks) else {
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
public struct PalisadeMove: Codable, Equatable, Sendable {
    public struct Change: Equatable, Sendable {
        /// Na ordem de `PalisadeBoard`.
        public let edge: Int
        public let mark: PalisadeMark

        public init(edge: Int, mark: PalisadeMark) {
            self.edge = edge
            self.mark = mark
        }
    }

    public let changes: [Change]

    public init(changes: [Change]) { self.changes = changes }
    public init(_ mark: PalisadeMark, at edge: Int) { changes = [Change(edge: edge, mark: mark)] }
}

extension PalisadeMove.Change: Codable {
    private enum CodingKeys: CodingKey { case edge, mark }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .mark)
        guard text.count == 1, let mark = PalisadeMark(rawValue: Character(text)) else {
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
