import SuiteCore

/// Barracas (Tents): ponha uma barraca ao lado de cada árvore, sem que duas barracas se toquem.
/// O número de cada fileira diz quantas barracas ela tem.
public enum TentsRules: GameRules {
    public typealias Options = TentsOptions
    public typealias State = TentsState
    public typealias Move = TentsMove

    public static let rulesVersion = 1
    public static let defaultOptions = TentsOptions()

    public static func newGame(options: TentsOptions, seed: UInt64) throws -> TentsState {
        TentsState(board: try TentsGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos vazios ou que não mudam nada e casas repetidas, inexistentes ou com árvore.
    /// Barracas que contrariam as regras são aceitas: quem mostra o erro é `TentsAnalysis`.
    public static func applying(_ move: TentsMove, to state: TentsState) -> TentsState? {
        var next = state, visited: Set<Int> = []
        for change in move.changes {
            guard state.marks.indices.contains(change.cell), !state.board.trees[change.cell], visited.insert(change.cell).inserted
            else { return nil }
            next.marks[change.cell] = change.mark
        }
        return next == state ? nil : next
    }

    public static func status(of state: TentsState) -> GameStatus {
        TentsAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public enum TentsSize: Int, CaseIterable, Codable, Sendable {
    case small = 8, medium = 10, large = 12

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum TentsDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta olhar uma árvore, uma barraca ou a conta de uma fileira de cada vez.
    case easy
    /// Também é preciso comparar todas as formas de completar uma fileira ou de atender uma árvore.
    case medium
    /// Também é preciso supor o conteúdo de uma casa e seguir as consequências diretas até um absurdo.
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

public struct TentsOptions: Codable, Hashable, Sendable {
    public var size: TentsSize
    public var difficulty: TentsDifficulty

    public init(size: TentsSize = .small, difficulty: TentsDifficulty = .easy) {
        self.size = size
        self.difficulty = difficulty
    }
}

// MARK: Posição

public enum TentsMark: Character, CaseIterable, Sendable {
    case empty = "."
    case tent = "A"
    /// Anotação do jogador: aqui não há barraca. Não influi na vitória.
    case grass = "x"
}

public struct TentsState: Equatable, Sendable {
    public let board: TentsBoard
    /// Linha por linha. As casas com árvore ficam sempre vazias.
    public fileprivate(set) var marks: [TentsMark]

    public init(board: TentsBoard) {
        self.board = board
        marks = Array(repeating: .empty, count: board.size.count)
    }

    /// Falha se as marcas não combinam com o tabuleiro.
    public init?(board: TentsBoard, marks: [TentsMark]) {
        guard marks.count == board.size.count, marks.indices.allSatisfy({ !board.trees[$0] || marks[$0] == .empty }) else { return nil }
        self.board = board
        self.marks = marks
    }
}

/// As marcas são salvas como um texto só, linha por linha.
extension TentsState: Codable {
    private enum CodingKeys: CodingKey { case board, marks }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .marks)
        let marks = text.compactMap(TentsMark.init)
        guard marks.count == text.count, let state = TentsState(board: try container.decode(TentsBoard.self, forKey: .board), marks: marks)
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
public struct TentsMove: Codable, Equatable, Sendable {
    public struct Change: Codable, Equatable, Sendable {
        public let cell: Int
        public let mark: TentsMark

        public init(cell: Int, mark: TentsMark) {
            self.cell = cell
            self.mark = mark
        }
    }

    public let changes: [Change]

    public init(changes: [Change]) { self.changes = changes }
    public init(_ mark: TentsMark, at cell: Int) { changes = [Change(cell: cell, mark: mark)] }
}

extension TentsMark: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard text.count == 1, let mark = TentsMark(rawValue: text.first!) else {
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
public struct TentsAnalysis: Equatable, Sendable {
    public enum LineStatus: Equatable, Sendable {
        case pending
        /// Tem exatamente o número pedido.
        case satisfied
        case tooMany
        /// As casas sem anotação já não bastam.
        case notEnoughRoom

        public var isViolated: Bool { self == .tooMany || self == .notEnoughRoom }
    }

    /// Primeiro as linhas, depois as colunas.
    public let lines: [LineStatus]
    /// Barracas que encostam em outra.
    public let touching: Set<Int>
    /// Barracas que sobram depois de dar uma a cada árvore.
    public let lonely: Set<Int>
    /// Árvores sem lugar para uma barraca.
    public let blocked: Set<Int>
    public let tentCount: Int
    public let isSolved: Bool

    public init(of state: TentsState) {
        let board = state.board
        lines = (0..<board.lineCount).map { line in
            let clue = board.clue(ofLine: line), cells = board.cells(ofLine: line).filter { !board.trees[$0] }
            let tents = cells.count { state.marks[$0] == .tent }, free = cells.count { state.marks[$0] == .empty }
            return tents == clue ? .satisfied : tents > clue ? .tooMany : tents + free < clue ? .notEnoughRoom : .pending
        }
        let tents = state.marks.indices.filter { state.marks[$0] == .tent }
        touching = Set(tents.filter { board.around($0).contains { state.marks[$0] == .tent } })
        lonely = Set(tents).subtracting(board.pairs(tents: tents).keys)
        blocked = Set(board.trees.indices.filter { tree in
            board.trees[tree] && board.beside(tree).allSatisfy { board.trees[$0] || state.marks[$0] == .grass }
        })
        tentCount = tents.count
        isSolved = lines.allSatisfy { $0 == .satisfied } && touching.isEmpty && lonely.isEmpty
    }
}
