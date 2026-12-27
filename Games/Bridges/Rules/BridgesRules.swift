import SuiteCore

/// Pontes (Bridges, Hashiwokakero): ligue todas as ilhas em um grupo só. Cada número diz quantas pontes
/// chegam à ilha. Entre duas ilhas cabem até duas pontes, e pontes não se cruzam.
public enum BridgesRules: GameRules {
    public typealias Options = BridgesOptions
    public typealias State = BridgesState
    public typealias Move = BridgesMove

    public static let rulesVersion = 1
    public static let defaultOptions = BridgesOptions(size: .small, difficulty: .easy)
    /// Quantas pontes cabem entre duas ilhas.
    public static let mostBridges = 2

    public static func newGame(options: BridgesOptions, seed: UInt64) throws -> BridgesState {
        BridgesState(board: try BridgesGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos vazios ou que não mudam nada, ligações repetidas ou inexistentes e pontes que se cruzam.
    /// Pontes demais em uma ilha são aceitas: quem mostra o erro é `BridgesAnalysis`.
    public static func applying(_ move: BridgesMove, to state: BridgesState) -> BridgesState? {
        var next = state
        var visited: Set<Int> = []
        for change in move.changes {
            guard state.board.links.indices.contains(change.link), visited.insert(change.link).inserted else { return nil }
            next.set(change.mark, at: change.link)
        }
        guard next != state, !next.hasCrossing(among: visited) else { return nil }
        return next
    }

    public static func status(of state: BridgesState) -> GameStatus {
        BridgesAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public struct BridgesOptions: Codable, Hashable, Sendable {
    public var size: BridgesSize
    public var difficulty: BridgesDifficulty

    public init(size: BridgesSize, difficulty: BridgesDifficulty) {
        self.size = size
        self.difficulty = difficulty
    }
}

/// O lado do tabuleiro quadrado.
public enum BridgesSize: Int, CaseIterable, Codable, Sendable {
    case small = 7
    case medium = 10
    case large = 14

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum BridgesDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta fazer a conta de uma ilha de cada vez.
    case easy
    /// Também é preciso cuidar para que nenhum grupo de ilhas fique isolado.
    case medium
    /// Também é preciso supor uma única ligação e seguir as consequências diretas até um absurdo.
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

/// O que o jogador pôs em uma ligação.
public enum BridgesMark: Character, CaseIterable, Sendable {
    case empty = "0"
    case single = "1"
    case double = "2"
    /// Anotação do jogador: aqui não vai ponte. Não influi na vitória.
    case blocked = "x"

    public var bridges: Int {
        switch self {
        case .empty, .blocked: 0
        case .single: 1
        case .double: 2
        }
    }

    /// De nenhuma a duas pontes.
    public init(bridges: Int) { self = [.empty, .single, .double][bridges] }
}

public struct BridgesState: Equatable, Sendable {
    public let board: BridgesBoard
    /// Uma marca para cada ligação de `board.links`.
    public private(set) var marks: [BridgesMark]

    public init(board: BridgesBoard) {
        self.board = board
        marks = Array(repeating: .empty, count: board.links.count)
    }

    /// Falha se a quantidade de marcas não bate com o tabuleiro ou se há pontes que se cruzam.
    public init?(board: BridgesBoard, marks: [BridgesMark]) {
        guard marks.count == board.links.count else { return nil }
        self.board = board
        self.marks = marks
        guard !hasCrossing(among: marks.indices) else { return nil }
    }

    mutating func set(_ mark: BridgesMark, at link: Int) { marks[link] = mark }

    /// Se uma ponte já construída passa por cima desta ligação.
    public func isCrossed(_ link: Int) -> Bool { board.crossings[link].contains { marks[$0].bridges > 0 } }

    fileprivate func hasCrossing(among links: some Sequence<Int>) -> Bool {
        links.contains { marks[$0].bridges > 0 && isCrossed($0) }
    }
}

extension BridgesState: Codable {
    private enum CodingKeys: CodingKey { case board, marks }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let board = try container.decode(BridgesBoard.self, forKey: .board)
        let text = try container.decode(String.self, forKey: .marks)
        let marks = text.compactMap(BridgesMark.init)
        guard marks.count == text.count, let state = BridgesState(board: board, marks: marks) else {
            throw DecodingError.dataCorruptedError(
                forKey: .marks, in: container, debugDescription: "As pontes não combinam com o tabuleiro.")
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
public struct BridgesMove: Codable, Equatable, Sendable {
    public struct Change: Equatable, Sendable {
        /// Índice em `BridgesBoard.links`.
        public let link: Int
        public let mark: BridgesMark

        public init(link: Int, mark: BridgesMark) {
            self.link = link
            self.mark = mark
        }
    }

    public let changes: [Change]

    public init(changes: [Change]) { self.changes = changes }
    public init(_ mark: BridgesMark, at link: Int) { changes = [Change(link: link, mark: mark)] }
}

extension BridgesMove.Change: Codable {
    private enum CodingKeys: CodingKey { case link, mark }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .mark)
        guard text.count == 1, let mark = BridgesMark(rawValue: Character(text)) else {
            throw DecodingError.dataCorruptedError(forKey: .mark, in: container, debugDescription: "Marca desconhecida.")
        }
        self.init(link: try container.decode(Int.self, forKey: .link), mark: mark)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(link, forKey: .link)
        try container.encode(String(mark.rawValue), forKey: .mark)
    }
}
