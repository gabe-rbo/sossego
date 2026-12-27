import SuiteCore

/// Repetidos (Singles, Hitori): risque casas até que nenhum número se repita em uma fileira.
public enum SinglesRules: GameRules {
    public typealias Options = SinglesOptions
    public typealias State = SinglesState
    public typealias Move = SinglesMove

    public static let rulesVersion = 1
    public static let defaultOptions = SinglesOptions()

    public static func newGame(options: SinglesOptions, seed: UInt64) throws -> SinglesState {
        SinglesState(board: try SinglesGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos vazios ou que não mudam nada e casas repetidas ou inexistentes.
    /// Marcas que contrariam as regras são aceitos: quem mostra o erro é `SinglesAnalysis`.
    public static func applying(_ move: SinglesMove, to state: SinglesState) -> SinglesState? {
        var next = state, visited: Set<Int> = []
        for change in move.changes {
            guard state.marks.indices.contains(change.cell), visited.insert(change.cell).inserted
            else { return nil }
            next.marks[change.cell] = change.mark
        }
        return next == state ? nil : next
    }

    public static func status(of state: SinglesState) -> GameStatus {
        SinglesAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public enum SinglesSize: Int, CaseIterable, Codable, Sendable {
    case small = 6, medium = 8, large = 10

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum SinglesDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta olhar uma casa, as vizinhas dela e os números iguais da fileira.
    case easy
    /// Também é preciso ver onde uma riscada separaria o tabuleiro em partes.
    case medium
    /// Também é preciso supor que uma casa sai, ou que fica, e seguir as consequências diretas até um absurdo.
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

public struct SinglesOptions: Codable, Hashable, Sendable {
    public var size: SinglesSize
    public var difficulty: SinglesDifficulty

    public init(size: SinglesSize = .small, difficulty: SinglesDifficulty = .easy) {
        self.size = size
        self.difficulty = difficulty
    }
}

// MARK: Posição

public struct SinglesState: Equatable, Sendable {
    public let board: SinglesBoard
    /// Linha por linha.
    public fileprivate(set) var marks: [SinglesMark]

    public init(board: SinglesBoard) {
        self.board = board
        marks = Array(repeating: .empty, count: board.numbers.count)
    }

    /// Falha se faltam ou sobram marcas.
    public init?(board: SinglesBoard, marks: [SinglesMark]) {
        guard marks.count == board.numbers.count else { return nil }
        self.board = board
        self.marks = marks
    }
}

/// As marcas são salvas como um texto só, linha por linha.
extension SinglesState: Codable {
    private enum CodingKeys: CodingKey { case board, marks }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .marks)
        let marks = text.compactMap(SinglesMark.init)
        guard marks.count == text.count, let state = SinglesState(board: try container.decode(SinglesBoard.self, forKey: .board), marks: marks)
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
public struct SinglesMove: Codable, Equatable, Sendable {
    public struct Change: Codable, Equatable, Sendable {
        public let cell: Int
        public let mark: SinglesMark

        public init(cell: Int, mark: SinglesMark) {
            self.cell = cell
            self.mark = mark
        }
    }

    public let changes: [Change]

    public init(changes: [Change]) { self.changes = changes }
    public init(_ mark: SinglesMark, at cell: Int) { changes = [Change(cell: cell, mark: mark)] }
}

extension SinglesMark: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard text.count == 1, let mark = SinglesMark(rawValue: text.first!) else {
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
public struct SinglesAnalysis: Equatable, Sendable {
    /// Riscadas que se encostam.
    public let touching: Set<Int>
    /// Casas marcadas para ficar que repetem outra marcada na mesma fileira.
    public let clashing: Set<Int>
    /// Casas não riscadas sem ligação com a maior parte do tabuleiro.
    public let enclosed: Set<Int>
    /// Quantas casas não riscadas ainda repetem outra não riscada na mesma fileira.
    public let repeatedCount: Int
    public let isSolved: Bool

    public init(of state: SinglesState) {
        let marks = state.marks, neighbors = state.board.neighbors, twins = state.board.twins
        touching = Set(marks.indices.filter { cell in marks[cell] == .shaded && neighbors[cell].contains { marks[$0] == .shaded } })
        clashing = Set(marks.indices.filter { cell in marks[cell] == .kept && twins[cell].contains { marks[$0] == .kept } })
        repeatedCount = marks.indices.count { cell in marks[cell] != .shaded && twins[cell].contains { marks[$0] != .shaded } }
        let parts = Self.parts(marks.map { $0 == .shaded }, neighbors).sorted { $0.count > $1.count }
        enclosed = Set(parts.dropFirst().joined())
        isSolved = touching.isEmpty && repeatedCount == 0 && parts.count == 1
    }

    /// Os grupos ligados de casas não riscadas.
    private static func parts(_ isShaded: [Bool], _ neighbors: [[Int]]) -> [[Int]] {
        var seen = isShaded, parts: [[Int]] = []
        for start in isShaded.indices where !seen[start] {
            var part = [start], next = 0
            seen[start] = true
            while next < part.count {
                for cell in neighbors[part[next]] where !seen[cell] {
                    seen[cell] = true
                    part.append(cell)
                }
                next += 1
            }
            parts.append(part)
        }
        return parts
    }

    static func isConnected(_ isShaded: [Bool], _ neighbors: [[Int]]) -> Bool { parts(isShaded, neighbors).count == 1 }
}
