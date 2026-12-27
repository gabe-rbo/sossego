import SuiteCore

/// Retângulos (Rectangles, Shikaku): divida o tabuleiro em retângulos, cada um com um só número, que é a área dele.
public enum RectanglesRules: GameRules {
    public typealias Options = RectanglesOptions
    public typealias State = RectanglesState
    public typealias Move = RectanglesMove

    public static let rulesVersion = 1
    public static let defaultOptions = RectanglesOptions()

    public static func newGame(options: RectanglesOptions, seed: UInt64) throws -> RectanglesState {
        RectanglesState(board: try RectanglesGenerator.board(options: options, seed: seed))
    }

    /// Recusa o que não muda nada e o que sai do tabuleiro. Um retângulo novo toma o lugar dos que ele cobre.
    /// Retângulos que contrariam os números são aceitos: quem mostra o erro é `RectanglesAnalysis`.
    public static func applying(_ move: RectanglesMove, to state: RectanglesState) -> RectanglesState? {
        var next = state
        switch move {
        case .place(let piece):
            guard piece.fits(in: state.board.size), !state.pieces.contains(piece) else { return nil }
            next.pieces.removeAll { $0.overlaps(piece) }
            next.pieces.append(piece)
        case .remove(let piece):
            guard let index = state.pieces.firstIndex(of: piece) else { return nil }
            next.pieces.remove(at: index)
        }
        return next
    }

    public static func status(of state: RectanglesState) -> GameStatus {
        RectanglesAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public enum RectanglesSize: Int, CaseIterable, Codable, Sendable {
    case small = 7, medium = 10, large = 13

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum RectanglesDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta achar um número com uma posição só, ou uma casa que só um retângulo alcança.
    case easy
    /// Também é preciso ver as casas que já têm dono antes de o retângulo estar decidido.
    case medium
    /// Também é preciso experimentar cada posição de um retângulo e seguir as consequências diretas até um absurdo.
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

public struct RectanglesOptions: Codable, Hashable, Sendable {
    public var size: RectanglesSize
    public var difficulty: RectanglesDifficulty

    public init(size: RectanglesSize = .small, difficulty: RectanglesDifficulty = .easy) {
        self.size = size
        self.difficulty = difficulty
    }
}

// MARK: Posição

public struct RectanglesState: Equatable, Sendable {
    public let board: RectanglesBoard
    /// Nunca se sobrepõem. Na ordem em que foram postos.
    public fileprivate(set) var pieces: [RectanglesPiece]

    public init(board: RectanglesBoard) {
        self.board = board
        pieces = []
    }

    /// Falha se algum retângulo sai do tabuleiro ou cobre outro.
    public init?(board: RectanglesBoard, pieces: [RectanglesPiece]) {
        guard pieces.allSatisfy({ $0.fits(in: board.size) }),
              pieces.indices.allSatisfy({ index in pieces[..<index].allSatisfy { !$0.overlaps(pieces[index]) } })
        else { return nil }
        self.board = board
        self.pieces = pieces
    }

    public func piece(at cell: GridPoint) -> RectanglesPiece? { pieces.first { $0.contains(cell) } }
}

extension RectanglesState: Codable {
    private enum CodingKeys: CodingKey { case board, pieces }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let state = RectanglesState(
            board: try container.decode(RectanglesBoard.self, forKey: .board),
            pieces: try container.decode([RectanglesPiece].self, forKey: .pieces))
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .pieces, in: container, debugDescription: "Os retângulos não cabem no tabuleiro.")
        }
        self = state
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(board, forKey: .board)
        try container.encode(pieces, forKey: .pieces)
    }
}

// MARK: Jogada

public enum RectanglesMove: Codable, Equatable, Sendable {
    case place(RectanglesPiece)
    case remove(RectanglesPiece)
}

// MARK: O que a interface mostra

/// Calcule uma vez por posição e reutilize.
public struct RectanglesAnalysis: Equatable, Sendable {
    public enum PieceStatus: Equatable, Sendable {
        /// Tem um número só, igual à área.
        case right
        case noNumber
        case manyNumbers
        case wrongArea
    }

    /// Na ordem de `pieces`.
    public let pieces: [PieceStatus]
    /// Quantas casas ainda estão livres.
    public let freeCount: Int
    public let isSolved: Bool

    public init(of state: RectanglesState) {
        pieces = state.pieces.map { piece in
            let numbers = state.board.numbers(in: piece)
            return numbers.isEmpty ? .noNumber : numbers.count > 1 ? .manyNumbers : numbers[0] == piece.area ? .right : .wrongArea
        }
        freeCount = state.board.size.count - state.pieces.reduce(0) { $0 + $1.area }
        isSolved = freeCount == 0 && pieces.allSatisfy { $0 == .right }
    }
}
