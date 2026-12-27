import LatinKit
import SuiteCore

/// Torres: cada linha e cada coluna tem uma torre de cada altura, e as pistas da borda dizem quantas se veem dali.
public enum TowersRules: GameRules {
    public typealias Options = TowersOptions
    public typealias State = TowersState
    public typealias Move = LatinMove

    public static let rulesVersion = 1
    public static let defaultOptions = TowersOptions()

    public static func newGame(options: TowersOptions, seed: UInt64) throws -> TowersState {
        TowersState(board: try TowersGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos que não mudam nada e mudanças nas alturas impressas. Números em conflito são aceitos.
    public static func applying(_ move: LatinMove, to state: TowersState) -> TowersState? {
        state.entries.applying(move, givens: state.board.givens).map { TowersState(board: state.board, entries: $0) }
    }

    public static func status(of state: TowersState) -> GameStatus {
        state.isSolved ? .finished(.solved) : .playing
    }

    /// Devolve `nil` se a partida está resolvida ou se o enunciado não tem solução única comprovada.
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: TowersState) -> LatinHint? {
        let (puzzle, indices) = state.board.puzzle
        guard !state.isSolved, let solution = LatinSolver.uniqueSolution(of: puzzle),
              var hint = LatinHint.next(for: state.entries, in: puzzle, solution: solution, clueName: {
                  state.board.name(ofClue: indices[$0])
              })
        else { return nil }
        hint.clues = hint.clues.map { indices[$0] }
        return hint
    }
}

extension TowersBoard {
    /// Para o meio de uma frase: "a pista 3 acima da coluna 2".
    public func name(ofClue index: Int) -> String {
        let (edge, position) = place(ofClue: index)
        let place = switch edge {
        case .top: "acima da coluna"
        case .bottom: "abaixo da coluna"
        case .left: "à esquerda da linha"
        case .right: "à direita da linha"
        }
        return "a pista \(clues[index] ?? 0) \(place) \(position + 1)"
    }
}

// MARK: Opções

public enum TowersSize: Int, CaseIterable, Codable, Sendable {
    case four = 4, five, six, seven

    public var title: String { "\(rawValue) × \(rawValue)" }
}

public struct TowersOptions: Codable, Hashable, Sendable {
    public var size: TowersSize
    public var difficulty: LatinDifficulty

    public init(size: TowersSize = .five, difficulty: LatinDifficulty = .easy) {
        self.size = size
        self.difficulty = difficulty
    }
}

// MARK: Posição

public struct TowersState: Equatable, Sendable {
    public let board: TowersBoard
    public let entries: LatinEntries

    public init(board: TowersBoard) {
        self.init(board: board, entries: LatinEntries(side: board.side, givens: board.givens))
    }

    fileprivate init(board: TowersBoard, entries: LatinEntries) {
        self.board = board
        self.entries = entries
    }

    /// `nil` se os números não combinam com o enunciado.
    public init?(board: TowersBoard, values: [Int], notes: [DigitSet]? = nil) {
        guard let entries = LatinEntries(side: board.side, givens: board.givens, values: values, notes: notes) else { return nil }
        self.init(board: board, entries: entries)
    }

    public enum ClueStatus: Equatable, Sendable {
        /// Ainda faltam torres na fileira.
        case open
        case satisfied
        case wrong
    }

    /// A situação de uma pista. Só uma fileira completa a cumpre ou a contraria.
    public func status(ofClue index: Int) -> ClueStatus {
        let heights = board.sightline(ofClue: index).map { entries.values[$0] }
        guard let clue = board.clues[index], !heights.contains(0) else { return .open }
        return TowersBoard.visibleCount(heights) == clue ? .satisfied : .wrong
    }

    public var isSolved: Bool {
        entries.isFull && entries.conflicts.isEmpty && board.clues.indices.allSatisfy { status(ofClue: $0) != .wrong }
    }
}

extension TowersState: Codable {
    private enum CodingKeys: CodingKey { case board, entries }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let board = try container.decode(TowersBoard.self, forKey: .board)
        let entries = try container.decode(LatinEntries.self, forKey: .entries)
        guard entries.side == board.side,
              let state = TowersState(board: board, values: entries.values, notes: entries.notes)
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
