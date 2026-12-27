import SuiteCore

/// Regiões numeradas (Filling, Fillomino): cada região de números iguais tem tantas casas quanto o número diz.
public enum FillingRules: GameRules {
    public typealias Options = FillingOptions
    public typealias State = FillingState
    public typealias Move = FillingMove

    public static let rulesVersion = 1
    public static let defaultOptions = FillingOptions()

    public static func newGame(options: FillingOptions, seed: UInt64) throws -> FillingState {
        FillingState(board: try FillingGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos vazios ou que não mudam nada, números inexistentes e casas repetidas, inexistentes ou impressas.
    /// Regiões erradas são aceitas: quem mostra o erro é `FillingAnalysis`.
    public static func applying(_ move: FillingMove, to state: FillingState) -> FillingState? {
        var next = state, visited: Set<Int> = []
        for change in move.changes {
            guard state.values.indices.contains(change.cell), state.board.givens[change.cell] == 0,
                  (0...FillingBoard.highest).contains(change.number), visited.insert(change.cell).inserted
            else { return nil }
            next.values[change.cell] = change.number
        }
        return next == state ? nil : next
    }

    public static func status(of state: FillingState) -> GameStatus {
        FillingAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public enum FillingSize: Int, CaseIterable, Codable, Sendable {
    case small = 6, medium = 8, large = 10

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum FillingDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta achar uma região com uma saída só, ou uma casa em que só um número cabe.
    case easy
    /// Também é preciso ver por onde uma região tem de passar e onde cada número ainda tem espaço.
    case medium
    /// Também é preciso experimentar cada número de uma casa e seguir as consequências diretas até um absurdo.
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

public struct FillingOptions: Codable, Hashable, Sendable {
    public var size: FillingSize
    public var difficulty: FillingDifficulty

    public init(size: FillingSize = .small, difficulty: FillingDifficulty = .easy) {
        self.size = size
        self.difficulty = difficulty
    }
}

// MARK: Posição

public struct FillingState: Equatable, Sendable {
    public let board: FillingBoard
    /// Linha por linha, com os números impressos. Zero é uma casa vazia.
    public fileprivate(set) var values: [Int]

    public init(board: FillingBoard) {
        self.board = board
        values = board.givens
    }

    /// Falha se os números não respeitam os impressos.
    public init?(board: FillingBoard, values: [Int]) {
        guard values.count == board.givens.count, values.allSatisfy({ (0...FillingBoard.highest).contains($0) }),
              zip(values, board.givens).allSatisfy({ $1 == 0 || $0 == $1 })
        else { return nil }
        self.board = board
        self.values = values
    }
}

/// Os números são salvos como um texto só, linha por linha.
extension FillingState: Codable {
    private enum CodingKeys: CodingKey { case board, values }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let values = FillingBoard.numbers(try container.decode(String.self, forKey: .values))
        guard let values, let state = FillingState(board: try container.decode(FillingBoard.self, forKey: .board), values: values)
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .values, in: container, debugDescription: "Os números não combinam com o tabuleiro.")
        }
        self = state
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(board, forKey: .board)
        try container.encode(FillingBoard.text(values), forKey: .values)
    }
}

// MARK: Jogada

/// Um número em uma ou várias casas, desfeito de uma vez.
public struct FillingMove: Codable, Equatable, Sendable {
    public struct Change: Codable, Equatable, Sendable {
        public let cell: Int
        /// Zero apaga.
        public let number: Int

        public init(cell: Int, number: Int) {
            self.cell = cell
            self.number = number
        }
    }

    public let changes: [Change]

    public init(changes: [Change]) { self.changes = changes }
    public init(_ number: Int, at cell: Int) { changes = [Change(cell: cell, number: number)] }
}

// MARK: O que a interface mostra

/// Calcule uma vez por posição e reutilize.
public struct FillingAnalysis: Equatable, Sendable {
    public enum RegionStatus: Equatable, Sendable {
        /// Ainda faltam casas, e há por onde crescer.
        case growing
        case complete
        case tooBig
        /// Faltam casas, e não há vazia em volta.
        case closed

        public var isWrong: Bool { self == .tooBig || self == .closed }
    }

    public let regions: [FillingRegion]
    /// O estado da região de cada casa, ou `nil` nas vazias.
    public let status: [RegionStatus?]
    public let freeCount: Int
    public let isSolved: Bool

    public init(of state: FillingState) {
        regions = FillingRegion.all(in: state.values, state.board.neighbors)
        var status: [RegionStatus?] = Array(repeating: nil, count: state.values.count)
        for region in regions {
            let size = region.cells.count
            for cell in region.cells {
                status[cell] = size == region.number ? .complete : size > region.number ? .tooBig : region.exits.isEmpty ? .closed : .growing
            }
        }
        self.status = status
        freeCount = state.values.count { $0 == 0 }
        isSolved = status.allSatisfy { $0 == .complete }
    }
}
