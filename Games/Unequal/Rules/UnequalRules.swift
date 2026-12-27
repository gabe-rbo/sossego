import LatinKit
import SuiteCore

/// Desigualdades: cada linha e cada coluna tem todos os números, e os sinais dizem qual de duas vizinhas é maior.
public enum UnequalRules: GameRules {
    public typealias Options = UnequalOptions
    public typealias State = UnequalState
    public typealias Move = LatinMove

    public static let rulesVersion = 1
    public static let defaultOptions = UnequalOptions()

    public static func newGame(options: UnequalOptions, seed: UInt64) throws -> UnequalState {
        UnequalState(board: try UnequalGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos que não mudam nada e mudanças nos números impressos. Números em conflito são aceitos.
    public static func applying(_ move: LatinMove, to state: UnequalState) -> UnequalState? {
        state.entries.applying(move, givens: state.board.givens).map { UnequalState(board: state.board, entries: $0) }
    }

    public static func status(of state: UnequalState) -> GameStatus {
        state.isSolved ? .finished(.solved) : .playing
    }

    /// Devolve `nil` se a partida está resolvida ou se o enunciado não tem solução única comprovada.
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: UnequalState) -> LatinHint? {
        let (puzzle, indices) = state.board.puzzle
        guard !state.isSolved, let solution = LatinSolver.uniqueSolution(of: puzzle),
              var hint = LatinHint.next(for: state.entries, in: puzzle, solution: solution, clueName: { _ in
                  "o sinal destacado"
              })
        else { return nil }
        hint.clues = hint.clues.map { indices[$0] }
        return hint
    }
}

// MARK: Opções

public enum UnequalSize: Int, CaseIterable, Codable, Sendable {
    case four = 4, five, six, seven

    public var title: String { "\(rawValue) × \(rawValue)" }
}

public struct UnequalOptions: Codable, Hashable, Sendable {
    public var size: UnequalSize
    public var difficulty: LatinDifficulty

    public init(size: UnequalSize = .five, difficulty: LatinDifficulty = .easy) {
        self.size = size
        self.difficulty = difficulty
    }
}

// MARK: Posição

public struct UnequalState: Equatable, Sendable {
    public let board: UnequalBoard
    public let entries: LatinEntries

    public init(board: UnequalBoard) {
        self.init(board: board, entries: LatinEntries(side: board.side, givens: board.givens))
    }

    fileprivate init(board: UnequalBoard, entries: LatinEntries) {
        self.board = board
        self.entries = entries
    }

    /// `nil` se os números não combinam com o enunciado.
    public init?(board: UnequalBoard, values: [Int], notes: [DigitSet]? = nil) {
        guard let entries = LatinEntries(side: board.side, givens: board.givens, values: values, notes: notes) else { return nil }
        self.init(board: board, entries: entries)
    }

    public enum SignStatus: Equatable, Sendable {
        /// Falta algum dos dois números.
        case open
        case satisfied
        case wrong
    }

    /// `nil` onde não há sinal.
    public func status(ofSign index: Int) -> SignStatus? {
        guard let sign = board.signs[index] else { return nil }
        let (first, second) = board.cells(ofSign: index)
        guard entries.values[first] != 0, entries.values[second] != 0 else { return .open }
        return sign.holds(entries.values[first], entries.values[second]) ? .satisfied : .wrong
    }

    public var isSolved: Bool {
        entries.isFull && entries.conflicts.isEmpty && board.signs.indices.allSatisfy { status(ofSign: $0) != .wrong }
    }
}

extension UnequalState: Codable {
    private enum CodingKeys: CodingKey { case board, entries }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let board = try container.decode(UnequalBoard.self, forKey: .board)
        let entries = try container.decode(LatinEntries.self, forKey: .entries)
        guard entries.side == board.side,
              let state = UnequalState(board: board, values: entries.values, notes: entries.notes)
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .entries, in: container, debugDescription: "Os números não combinam com o enunciado.")
        }
        self = state
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(board, forKey: .board)
        try container.encode(entries, forKey: .entries)
    }
}
