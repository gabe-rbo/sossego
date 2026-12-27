import SuiteCore

/// Galáxias (Galaxies): divida o tabuleiro em regiões, uma por ponto, de modo que cada região fique igual
/// depois de meia-volta em torno do seu ponto.
public enum GalaxiesRules: GameRules {
    public typealias Options = GalaxiesOptions
    public typealias State = GalaxiesState
    public typealias Move = GalaxiesMove

    public static let rulesVersion = 1
    public static let defaultOptions = GalaxiesOptions(size: .small, difficulty: .easy)

    public static func newGame(options: GalaxiesOptions, seed: UInt64) throws -> GalaxiesState {
        GalaxiesState(board: try GalaxiesGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos vazios, casas repetidas ou fora do tabuleiro, casas que a galáxia não pode ter e gestos que
    /// não mudam nada. Regiões partidas são aceitas: quem mostra o erro é `GalaxiesAnalysis`.
    public static func applying(_ move: GalaxiesMove, to state: GalaxiesState) -> GalaxiesState? {
        var next = state
        var visited: Set<GridPoint> = []
        for cell in move.cells {
            guard state.board.size.contains(cell), visited.insert(cell).inserted else { return nil }
            if let galaxy = move.galaxy {
                guard state.canClaim(cell, for: galaxy) else { return nil }
                next.claim(cell, for: galaxy)
            } else {
                guard !state.isCore(cell) else { return nil }
                next.release(cell)
            }
        }
        return next == state ? nil : next
    }

    public static func status(of state: GalaxiesState) -> GameStatus {
        GalaxiesAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public struct GalaxiesOptions: Codable, Hashable, Sendable {
    public var size: GalaxiesSize
    public var difficulty: GalaxiesDifficulty

    public init(size: GalaxiesSize, difficulty: GalaxiesDifficulty) {
        self.size = size
        self.difficulty = difficulty
    }
}

/// O lado do tabuleiro quadrado.
public enum GalaxiesSize: Int, CaseIterable, Codable, Sendable {
    case small = 7
    case medium = 10
    case large = 14

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum GalaxiesDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta ver qual é a única galáxia que alcança uma casa.
    case easy
    /// Também é preciso ver por onde uma galáxia tem de passar para continuar inteira.
    case medium
    /// Também é preciso supor uma única casa e seguir as consequências diretas até um absurdo.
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

/// A galáxia de cada casa. As casas que tocam um ponto já começam com ele.
///
/// Toda galáxia é sempre simétrica: uma casa entra ou sai junto com a que fica do outro lado do ponto.
public struct GalaxiesState: Codable, Equatable, Sendable {
    public let board: GalaxiesBoard
    /// Linha por linha; `nil` nas casas sem galáxia.
    public private(set) var owners: [Int?]

    public init(board: GalaxiesBoard) {
        self.board = board
        owners = Array(repeating: nil, count: board.size.count)
        for galaxy in board.dots.indices {
            for cell in board.core(of: galaxy) { owners[board.size.index(cell)] = galaxy }
        }
    }

    /// Falha se a quantidade de casas não bate, se um ponto perdeu suas casas ou se uma galáxia não é simétrica.
    public init?(board: GalaxiesBoard, owners: [Int?]) {
        let size = board.size
        guard owners.count == size.count,
              owners.allSatisfy({ $0.map(board.dots.indices.contains) ?? true }),
              board.dots.indices.allSatisfy({ galaxy in
                  board.core(of: galaxy).allSatisfy { owners[size.index($0)] == galaxy }
              }),
              size.points.allSatisfy({ cell in
                  guard let galaxy = owners[size.index(cell)] else { return true }
                  let mirror = board.mirror(cell, in: galaxy)
                  return size.contains(mirror) && owners[size.index(mirror)] == galaxy
              })
        else { return nil }
        self.board = board
        self.owners = owners
    }

    public subscript(_ cell: GridPoint) -> Int? { owners[board.size.index(cell)] }

    /// Se a casa toca o ponto da sua galáxia e por isso é fixa.
    public func isCore(_ cell: GridPoint) -> Bool {
        self[cell].map { board.core(of: $0).contains(cell) } ?? false
    }

    /// Se a casa e a do outro lado do ponto existem e não são fixas de outra galáxia.
    public func canClaim(_ cell: GridPoint, for galaxy: Int) -> Bool {
        guard board.dots.indices.contains(galaxy) else { return false }
        return [cell, board.mirror(cell, in: galaxy)].allSatisfy {
            board.size.contains($0) && (self[$0] == galaxy || !isCore($0))
        }
    }

    fileprivate mutating func claim(_ cell: GridPoint, for galaxy: Int) {
        for cell in [cell, board.mirror(cell, in: galaxy)] where self[cell] != galaxy {
            release(cell)
            owners[board.size.index(cell)] = galaxy
        }
    }

    /// Solta a casa e a do outro lado do ponto.
    fileprivate mutating func release(_ cell: GridPoint) {
        guard let galaxy = self[cell] else { return }
        owners[board.size.index(board.mirror(cell, in: galaxy))] = nil
        owners[board.size.index(cell)] = nil
    }

    private enum CodingKeys: CodingKey { case board, owners }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let board = try container.decode(GalaxiesBoard.self, forKey: .board)
        let owners = try container.decode([Int?].self, forKey: .owners)
        guard let state = GalaxiesState(board: board, owners: owners) else {
            throw DecodingError.dataCorruptedError(
                forKey: .owners, in: container, debugDescription: "As galáxias não combinam com o tabuleiro.")
        }
        self = state
    }
}

// MARK: Jogada

/// Todas as casas de um gesto, para se desfazerem de uma vez. A casa do outro lado do ponto vai junto.
public struct GalaxiesMove: Codable, Equatable, Sendable {
    /// `nil` solta as casas.
    public let galaxy: Int?
    public let cells: [GridPoint]

    public init(_ galaxy: Int?, cells: [GridPoint]) {
        self.galaxy = galaxy
        self.cells = cells
    }
}
