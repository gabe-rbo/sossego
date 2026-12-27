import LatinKit
import SuiteCore

/// Contas cercadas: cada linha e cada coluna tem cada número uma vez, e cada cercado cumpre a sua conta.
public enum KeenRules: GameRules {
    public typealias Options = KeenOptions
    public typealias State = KeenState
    public typealias Move = LatinMove

    public static let rulesVersion = 1
    public static let defaultOptions = KeenOptions()

    public static func newGame(options: KeenOptions, seed: UInt64) throws -> KeenState {
        KeenState(board: try KeenGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos que não mudam nada. Números em conflito são aceitos.
    public static func applying(_ move: LatinMove, to state: KeenState) -> KeenState? {
        state.entries.applying(move, givens: state.board.blank).map { KeenState(board: state.board, entries: $0) }
    }

    public static func status(of state: KeenState) -> GameStatus {
        state.isSolved ? .finished(.solved) : .playing
    }

    /// Devolve `nil` se a partida está resolvida ou se o enunciado não tem solução única comprovada.
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: KeenState) -> LatinHint? {
        let puzzle = state.board.puzzle
        guard !state.isSolved, let solution = LatinSolver.uniqueSolution(of: puzzle),
              var hint = LatinHint.next(for: state.entries, in: puzzle, solution: solution, clueName: {
                  "a conta \(state.board.cages[$0].label)"
              })
        else { return nil }
        if hint.reason == .deduction(.clueForces), let clue = hint.clues.first, state.board.cages[clue].operation == nil {
            hint.explanation = "Esta casa está sozinha no cercado, então tem o próprio \(state.board.cages[clue].result)."
        }
        return hint
    }
}

// MARK: Opções

public enum KeenSize: Int, CaseIterable, Codable, Sendable {
    case four = 4, five, six, seven

    public var title: String { "\(rawValue) × \(rawValue)" }
}

public enum KeenArithmetic: Int, CaseIterable, Codable, Sendable {
    case additive, all

    public var title: String {
        switch self {
        case .additive: "Só + e −"
        case .all: "+, −, × e ÷"
        }
    }

    var operations: [KeenOperation] { self == .all ? [.add, .subtract, .multiply, .divide] : [.add, .subtract] }
}

public struct KeenOptions: Codable, Hashable, Sendable {
    public var size: KeenSize
    public var difficulty: LatinDifficulty
    public var arithmetic: KeenArithmetic

    public init(size: KeenSize = .five, difficulty: LatinDifficulty = .easy, arithmetic: KeenArithmetic = .all) {
        self.size = size
        self.difficulty = difficulty
        self.arithmetic = arithmetic
    }
}

// MARK: Posição

public struct KeenState: Equatable, Sendable {
    public let board: KeenBoard
    public let entries: LatinEntries

    public init(board: KeenBoard) {
        self.init(board: board, entries: LatinEntries(side: board.side, givens: board.blank))
    }

    fileprivate init(board: KeenBoard, entries: LatinEntries) {
        self.board = board
        self.entries = entries
    }

    /// `nil` se os números não cabem no tabuleiro.
    public init?(board: KeenBoard, values: [Int], notes: [DigitSet]? = nil) {
        guard let entries = LatinEntries(side: board.side, givens: board.blank, values: values, notes: notes) else { return nil }
        self.init(board: board, entries: entries)
    }

    public enum CageStatus: Equatable, Sendable {
        /// Ainda faltam números no cercado.
        case open
        case satisfied
        case wrong
    }

    public func status(ofCage index: Int) -> CageStatus {
        let digits = board.cages[index].cells.map { entries.values[$0] }
        return digits.contains(0) ? .open : board.cages[index].accepts(digits) ? .satisfied : .wrong
    }

    public var isSolved: Bool {
        entries.isFull && entries.conflicts.isEmpty && board.cages.indices.allSatisfy { status(ofCage: $0) == .satisfied }
    }
}

extension KeenBoard {
    /// Neste jogo não há números impressos.
    var blank: [Int] { Array(repeating: 0, count: side * side) }
}

extension KeenState: Codable {
    private enum CodingKeys: CodingKey { case board, entries }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let board = try container.decode(KeenBoard.self, forKey: .board)
        let entries = try container.decode(LatinEntries.self, forKey: .entries)
        guard entries.side == board.side,
              let state = KeenState(board: board, values: entries.values, notes: entries.notes)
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
