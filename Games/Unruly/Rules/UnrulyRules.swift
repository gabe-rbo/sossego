import SuiteCore

/// Binário (Unruly, Takuzu): preencha com 0 e 1, metade de cada em toda fileira, sem três iguais seguidos.
public enum UnrulyRules: GameRules {
    public typealias Options = UnrulyOptions
    public typealias State = UnrulyState
    public typealias Move = UnrulyMove

    public static let rulesVersion = 1
    public static let defaultOptions = UnrulyOptions()

    public static func newGame(options: UnrulyOptions, seed: UInt64) throws -> UnrulyState {
        UnrulyState(board: try UnrulyGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos vazios ou que não mudam nada e casas repetidas, inexistentes ou impressas.
    /// Algarismos que contrariam as regras são aceitos: quem mostra o erro é `UnrulyAnalysis`.
    public static func applying(_ move: UnrulyMove, to state: UnrulyState) -> UnrulyState? {
        var next = state, visited: Set<Int> = []
        for change in move.changes {
            guard state.marks.indices.contains(change.cell), !state.isGiven(change.cell), visited.insert(change.cell).inserted
            else { return nil }
            next.marks[change.cell] = change.mark
        }
        return next == state ? nil : next
    }

    public static func status(of state: UnrulyState) -> GameStatus {
        UnrulyAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public enum UnrulySize: Int, CaseIterable, Codable, Sendable {
    case six = 6, eight = 8, ten = 10, twelve = 12

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum UnrulyDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta olhar casas vizinhas ou a conta de uma fileira.
    case easy
    /// Também é preciso comparar todas as formas de completar uma fileira.
    case medium
    /// Também é preciso supor o algarismo de uma casa e seguir as consequências diretas até um absurdo.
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

public struct UnrulyOptions: Codable, Hashable, Sendable {
    public var size: UnrulySize
    public var difficulty: UnrulyDifficulty

    public init(size: UnrulySize = .eight, difficulty: UnrulyDifficulty = .easy) {
        self.size = size
        self.difficulty = difficulty
    }
}

// MARK: Posição

public struct UnrulyState: Equatable, Sendable {
    public let board: UnrulyBoard
    /// Linha por linha, com as casas impressas.
    public fileprivate(set) var marks: [UnrulyMark]

    public init(board: UnrulyBoard) {
        self.board = board
        marks = board.givens
    }

    /// Falha se as marcas não respeitam as casas impressas.
    public init?(board: UnrulyBoard, marks: [UnrulyMark]) {
        guard marks.count == board.givens.count, marks.indices.allSatisfy({ board.givens[$0] == .empty || marks[$0] == board.givens[$0] })
        else { return nil }
        self.board = board
        self.marks = marks
    }

    public func isGiven(_ cell: Int) -> Bool { board.givens[cell] != .empty }
}

/// As marcas são salvas como um texto só, linha por linha.
extension UnrulyState: Codable {
    private enum CodingKeys: CodingKey { case board, marks }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .marks)
        let marks = text.compactMap(UnrulyMark.init)
        guard marks.count == text.count, let state = UnrulyState(board: try container.decode(UnrulyBoard.self, forKey: .board), marks: marks)
        else {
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

/// Um clique ou um arrasto inteiro, desfeito de uma vez.
public struct UnrulyMove: Codable, Equatable, Sendable {
    public struct Change: Codable, Equatable, Sendable {
        public let cell: Int
        public let mark: UnrulyMark

        public init(cell: Int, mark: UnrulyMark) {
            self.cell = cell
            self.mark = mark
        }
    }

    public let changes: [Change]

    public init(changes: [Change]) { self.changes = changes }
    public init(_ mark: UnrulyMark, at cell: Int) { changes = [Change(cell: cell, mark: mark)] }
}

extension UnrulyMark: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard text.count == 1, let mark = UnrulyMark(rawValue: text.first!) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Marca desconhecida.")
        }
        self = mark
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(String(rawValue))
    }
}

// MARK: O que a interface mostra

/// Calcule uma vez por posição e reutilize.
public struct UnrulyAnalysis: Equatable, Sendable {
    /// Casas em um trio de iguais seguidos.
    public let tripled: Set<Int>
    /// Casas com um algarismo que passa da metade da fileira.
    public let crowded: Set<Int>
    public let freeCount: Int
    public let isSolved: Bool

    public init(of state: UnrulyState) {
        let board = state.board
        var tripled: Set<Int> = [], crowded: Set<Int> = []
        for line in 0..<board.side * 2 {
            let cells = board.cells(ofLine: line)
            for start in cells.indices.dropLast(2) {
                let trio = cells[start...start + 2]
                if state.marks[trio.first!] != .empty, Set(trio.map { state.marks[$0] }).count == 1 { tripled.formUnion(trio) }
            }
            for mark in [UnrulyMark.zero, .one] {
                let same = cells.filter { state.marks[$0] == mark }
                if same.count > board.side / 2 { crowded.formUnion(same) }
            }
        }
        self.tripled = tripled
        self.crowded = crowded
        freeCount = state.marks.count { $0 == .empty }
        isSolved = freeCount == 0 && tripled.isEmpty && crowded.isEmpty
    }
}
