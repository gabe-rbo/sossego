import SuiteCore

/// Resta um (Pegs): os pinos saltam uns sobre os outros até sobrar um só.
public enum PegsRules: GameRules {
    public typealias Options = PegsOptions
    public typealias State = PegsState
    public typealias Move = PegsMove

    public static let rulesVersion = 1
    public static let defaultOptions = PegsOptions()

    public static func newGame(options: PegsOptions, seed: UInt64) throws -> PegsState {
        try PegsGenerator.start(options: options, seed: seed)
    }

    public static func applying(_ move: PegsMove, to state: PegsState) -> PegsState? {
        var next = state
        switch move {
        case .jump(let from, let to):
            guard let jump = state.board.jump(from: from, to: to), jump.isLegal(state.pegs) else { return nil }
            next.pegs ^= jump.mask
            next.trail.append(jump)
        case .back(let count):
            guard (1...max(1, state.trail.count)).contains(count), count <= state.trail.count else { return nil }
            for jump in state.trail.suffix(count) { next.pegs ^= jump.mask }
            next.trail.removeLast(count)
        }
        return next
    }

    public static func status(of state: PegsState) -> GameStatus {
        if state.count == 1 { return .finished(.solved) }
        return state.legalJumps.isEmpty ? .finished(.lost) : .playing
    }
}

// MARK: Opções

public enum PegsShape: Int, CaseIterable, Codable, Sendable {
    case cross, octagon, diamond, bigCross
    /// Formas sorteadas, que nascem de uma partida jogada de trás para a frente.
    case small, medium, large

    public var title: String {
        switch self {
        case .cross: "Cruz"
        case .octagon: "Octógono"
        case .diamond: "Losango"
        case .bigCross: "Cruz grande"
        case .small: "Sorteado pequeno"
        case .medium: "Sorteado médio"
        case .large: "Sorteado grande"
        }
    }

    public var isDrawn: Bool { self == .small || self == .medium || self == .large }
}

public struct PegsOptions: Codable, Hashable, Sendable {
    /// O furo que começa vazio nos tabuleiros de forma fixa.
    public enum Opening: Int, CaseIterable, Codable, Sendable {
        case usual, drawn

        public var title: String { self == .usual ? "O de sempre" : "Sorteado" }
    }

    public var shape: PegsShape
    public var opening: Opening

    public init(shape: PegsShape = .cross, opening: Opening = .usual) {
        self.shape = shape
        self.opening = opening
    }
}

// MARK: Posição

public struct PegsState: Equatable, Sendable {
    public let board: PegsBoard
    /// Os pinos do começo, um bit por furo.
    public let start: UInt64
    public fileprivate(set) var pegs: UInt64
    /// Os saltos dados até aqui.
    public fileprivate(set) var trail: [PegsJump] = []

    /// Falha se há pinos fora dos furos ou se sobra só um desde o começo.
    public init?(board: PegsBoard, start: UInt64) {
        guard start & ~board.full == 0, start.nonzeroBitCount > 1, start != board.full else { return nil }
        self.board = board
        self.start = start
        pegs = start
    }

    /// `o` é um pino, `.` é um furo vazio, e um espaço não tem furo.
    public init?(rows: [String]) {
        guard let (board, pegs) = PegsBoard.parse(rows) else { return nil }
        self.init(board: board, start: pegs)
    }

    public var count: Int { pegs.nonzeroBitCount }
    public func hasPeg(_ hole: Int) -> Bool { pegs >> hole & 1 == 1 }
    public var legalJumps: [PegsJump] { board.jumps.filter { $0.isLegal(pegs) } }
}

/// Salva o começo e os saltos. Ao abrir, a partida é refeita, e um salto impossível recusa o arquivo.
extension PegsState: Codable {
    private enum CodingKeys: CodingKey { case start, trail }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func broken(_ key: CodingKeys) -> DecodingError {
            .dataCorruptedError(forKey: key, in: container, debugDescription: "Partida de Resta um inválida.")
        }
        guard var state = PegsState(rows: try container.decode([String].self, forKey: .start)) else { throw broken(.start) }
        for ends in try container.decode([[Int]].self, forKey: .trail) {
            guard ends.count == 2, let next = PegsRules.applying(.jump(from: ends[0], to: ends[1]), to: state) else { throw broken(.trail) }
            state = next
        }
        self = state
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(board.rows(start), forKey: .start)
        try container.encode(trail.map { [$0.from, $0.to] }, forKey: .trail)
    }
}

// MARK: Jogada

public enum PegsMove: Codable, Equatable, Sendable {
    /// Furos, na ordem de `PegsBoard.holes`.
    case jump(from: Int, to: Int)
    /// Volta tantos saltos de uma vez. É o que a dica oferece quando não há mais saída.
    case back(Int)
}
