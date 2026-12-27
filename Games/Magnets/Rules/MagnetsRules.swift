import SuiteCore

/// Ímãs (Magnets): cada peça é um ímã ou é neutra. Polos iguais não se encostam, e as contas dizem quantos há em cada fileira.
public enum MagnetsRules: GameRules {
    public typealias Options = MagnetsOptions
    public typealias State = MagnetsState
    public typealias Move = MagnetsMove

    public static let rulesVersion = 1
    public static let defaultOptions = MagnetsOptions()

    public static func newGame(options: MagnetsOptions, seed: UInt64) throws -> MagnetsState {
        MagnetsState(board: try MagnetsGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos vazios ou que não mudam nada e peças repetidas ou inexistentes.
    /// Marcas que contrariam as regras são aceitos: quem mostra o erro é `MagnetsAnalysis`.
    public static func applying(_ move: MagnetsMove, to state: MagnetsState) -> MagnetsState? {
        var next = state, visited: Set<Int> = []
        for change in move.changes {
            guard state.marks.indices.contains(change.tile), visited.insert(change.tile).inserted
            else { return nil }
            next.marks[change.tile] = change.mark
        }
        return next == state ? nil : next
    }

    public static func status(of state: MagnetsState) -> GameStatus {
        MagnetsAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public enum MagnetsSize: Int, CaseIterable, Codable, Sendable {
    case small = 6, medium = 8, large = 10

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum MagnetsDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta olhar as vizinhas de uma peça ou a conta de uma fileira. Todas as contas aparecem.
    case easy
    /// Também é preciso comparar todas as formas de completar uma fileira.
    case medium
    /// Também é preciso supor o conteúdo de uma peça e seguir as consequências diretas até um absurdo.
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

public struct MagnetsOptions: Codable, Hashable, Sendable {
    public var size: MagnetsSize
    public var difficulty: MagnetsDifficulty

    public init(size: MagnetsSize = .small, difficulty: MagnetsDifficulty = .easy) {
        self.size = size
        self.difficulty = difficulty
    }
}

// MARK: Posição

/// O que o jogador pôs em uma peça.
public enum MagnetsMark: Character, CaseIterable, Sendable {
    case empty = "."
    /// Um ímã com o `+` na primeira casa.
    case forward = "+"
    /// Um ímã com o `−` na primeira casa.
    case backward = "-"
    case neutral = "x"
    /// Anotação: há um ímã, sem dizer de que lado.
    case charged = "?"

    public var isDecided: Bool { self != .empty && self != .charged }

    public func pole(isFirst: Bool) -> MagnetsPole? {
        switch self {
        case .forward: isFirst ? .plus : .minus
        case .backward: isFirst ? .minus : .plus
        case .empty, .neutral, .charged: nil
        }
    }
}

public struct MagnetsState: Equatable, Sendable {
    public let board: MagnetsBoard
    /// Uma por peça, na ordem de `board.tiles`.
    public fileprivate(set) var marks: [MagnetsMark]

    public init(board: MagnetsBoard) {
        self.board = board
        marks = Array(repeating: .empty, count: board.tiles.count)
    }

    /// Falha se faltam ou sobram marcas.
    public init?(board: MagnetsBoard, marks: [MagnetsMark]) {
        guard marks.count == board.tiles.count else { return nil }
        self.board = board
        self.marks = marks
    }

    /// O polo que está em uma casa.
    public func pole(at cell: Int) -> MagnetsPole? { mark(at: cell).pole(isFirst: board.tiles[board.tileOf[cell]].first == cell) }
    public func mark(at cell: Int) -> MagnetsMark { marks[board.tileOf[cell]] }
}

/// As marcas são salvas como um texto só, uma letra por peça.
extension MagnetsState: Codable {
    private enum CodingKeys: CodingKey { case board, marks }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .marks)
        let marks = text.compactMap(MagnetsMark.init)
        guard marks.count == text.count, let state = MagnetsState(board: try container.decode(MagnetsBoard.self, forKey: .board), marks: marks)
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
public struct MagnetsMove: Codable, Equatable, Sendable {
    public struct Change: Codable, Equatable, Sendable {
        public let tile: Int
        public let mark: MagnetsMark

        public init(tile: Int, mark: MagnetsMark) {
            self.tile = tile
            self.mark = mark
        }
    }

    public let changes: [Change]

    public init(changes: [Change]) { self.changes = changes }
    public init(_ mark: MagnetsMark, on tile: Int) { changes = [Change(tile: tile, mark: mark)] }
}

extension MagnetsMark: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard text.count == 1, let mark = MagnetsMark(rawValue: text.first!) else {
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
public struct MagnetsAnalysis: Equatable, Sendable {
    public enum CountStatus: Equatable, Sendable {
        /// Ainda faltam polos, ou a conta está escondida.
        case pending
        case satisfied
        case tooMany
        /// As peças sem resposta já não bastam.
        case notEnoughRoom

        public var isViolated: Bool { self == .tooMany || self == .notEnoughRoom }
    }

    /// As contas de `+` e as de `−`: primeiro as linhas, depois as colunas.
    public let plus: [CountStatus]
    public let minus: [CountStatus]
    /// Casas com um polo que encosta em outro igual.
    public let touching: Set<Int>
    public let magnetCount: Int
    /// Peças vazias valem como neutras.
    public let isSolved: Bool

    public init(of state: MagnetsState) {
        let board = state.board, outsiders = board.outsiders
        func status(_ line: Int, _ pole: MagnetsPole) -> CountStatus {
            guard let clue = board.clue(ofLine: line, pole) else { return .pending }
            let cells = board.cells(ofLine: line), count = cells.count { state.pole(at: $0) == pole }
            // Uma peça deitada na fileira só dá um polo de cada.
            let open = Set(cells.filter { !state.mark(at: $0).isDecided }.map { board.tileOf[$0] }).count
            return count == clue ? .satisfied : count > clue ? .tooMany : count + open < clue ? .notEnoughRoom : .pending
        }
        let plus = (0..<board.lineCount).map { status($0, .plus) }, minus = (0..<board.lineCount).map { status($0, .minus) }
        self.plus = plus
        self.minus = minus
        touching = Set(outsiders.indices.filter { cell in
            state.pole(at: cell).map { pole in outsiders[cell].contains { state.pole(at: $0) == pole } } ?? false
        })
        magnetCount = state.marks.count { $0 == .forward || $0 == .backward }
        isSolved = touching.isEmpty && !state.marks.contains(.charged)
            && (0..<board.lineCount).allSatisfy { line in
                (board.plus[line] == nil || plus[line] == .satisfied) && (board.minus[line] == nil || minus[line] == .satisfied)
            }
    }

    public func status(ofLine line: Int, _ pole: MagnetsPole) -> CountStatus { pole == .plus ? plus[line] : minus[line] }
}
