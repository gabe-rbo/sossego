import SuiteCore

/// Rede (Net): gire as peças até ligar todas elas em uma rede só, sem circuitos fechados nem pontas soltas.
public enum NetRules: GameRules {
    public typealias Options = NetOptions
    public typealias State = NetState
    public typealias Move = NetMove

    public static let rulesVersion = 1
    public static let defaultOptions = NetOptions(size: .small, difficulty: .easy)

    public static func newGame(options: NetOptions, seed: UInt64) throws -> NetState {
        try NetGenerator.start(options: options, seed: seed)
    }

    /// Recusa girar uma peça travada e gestos que não mudam nada.
    public static func applying(_ move: NetMove, to state: NetState) -> NetState? {
        var next = state
        switch move {
        case .turn(let cell, let quarters):
            guard state.board.size.contains(cell), !state.isLocked(cell) else { return nil }
            next.set(state[cell].turned(quarters), at: cell)
        case .lock(let cells, let isLocked):
            for cell in cells {
                guard state.board.size.contains(cell) else { return nil }
                next.setLocked(isLocked, at: cell)
            }
        }
        return next == state ? nil : next
    }

    public static func status(of state: NetState) -> GameStatus {
        NetAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public struct NetOptions: Codable, Hashable, Sendable {
    public var size: NetSize
    public var difficulty: NetDifficulty

    public init(size: NetSize, difficulty: NetDifficulty) {
        self.size = size
        self.difficulty = difficulty
    }
}

/// O lado do tabuleiro quadrado. É ímpar para a fonte ficar no centro.
public enum NetSize: Int, CaseIterable, Codable, Sendable {
    case small = 5
    case medium = 9
    case large = 13

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum NetDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta olhar uma peça, a borda e as vizinhas dela.
    case easy
    /// Também é preciso ver que uma posição fecharia um circuito ou isolaria um grupo.
    case medium
    /// Também é preciso supor a posição de uma única peça e seguir as consequências diretas até um absurdo.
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

public struct NetState: Equatable, Sendable {
    public let board: NetBoard
    /// Linha por linha, cada peça na posição atual.
    public private(set) var pieces: [NetPiece]
    /// Anotação do jogador: esta peça já está certa e não gira por engano.
    public private(set) var locks: [Bool]

    /// Falha se as peças não formam um tabuleiro válido.
    public init?(size: GridSize, pieces: [NetPiece], locked: [GridPoint] = []) {
        guard let board = NetBoard(size: size, pieces: pieces), locked.allSatisfy(size.contains) else { return nil }
        self.board = board
        self.pieces = pieces
        locks = Array(repeating: false, count: size.count)
        for cell in locked { locks[size.index(cell)] = true }
    }

    public subscript(_ p: GridPoint) -> NetPiece { pieces[board.size.index(p)] }
    public func isLocked(_ p: GridPoint) -> Bool { locks[board.size.index(p)] }

    mutating func set(_ piece: NetPiece, at p: GridPoint) { pieces[board.size.index(p)] = piece }
    mutating func setLocked(_ isLocked: Bool, at p: GridPoint) { locks[board.size.index(p)] = isLocked }
}

/// Salvo como texto: um algarismo hexadecimal por peça, uma linha por fileira. As travadas vão à parte.
extension NetState: Codable {
    private enum CodingKeys: CodingKey { case pieces, locked }

    /// Lê peças em hexadecimal: cima 1, direita 2, baixo 4 e esquerda 8.
    public init?(rows: [String], locked: [GridPoint] = []) {
        guard let columns = rows.first?.count, columns > 0, rows.allSatisfy({ $0.count == columns }) else { return nil }
        let values = rows.joined().compactMap { UInt8(String($0), radix: 16) }
        guard values.count == rows.count * columns else { return nil }
        self.init(size: GridSize(rows: rows.count, columns: columns), pieces: values.map(NetPiece.init), locked: locked)
    }

    public var rows: [String] {
        let columns = board.size.columns
        return (0..<board.size.rows).map { row in
            pieces[row * columns ..< (row + 1) * columns].map { String($0.rawValue, radix: 16) }.joined()
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rows = try container.decode([String].self, forKey: .pieces)
        let locked = try container.decode([GridPoint].self, forKey: .locked)
        guard let state = NetState(rows: rows, locked: locked) else {
            throw DecodingError.dataCorruptedError(
                forKey: .pieces, in: container, debugDescription: "Tabuleiro de Rede inválido.")
        }
        self = state
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rows, forKey: .pieces)
        try container.encode(board.size.points.filter(isLocked), forKey: .locked)
    }
}

// MARK: Jogada

public enum NetMove: Codable, Equatable, Sendable {
    /// Quartos de volta no sentido horário; negativo gira ao contrário.
    case turn(GridPoint, quarters: Int)
    /// Trava ou destrava todas as casas de um gesto.
    case lock([GridPoint], Bool)
}
