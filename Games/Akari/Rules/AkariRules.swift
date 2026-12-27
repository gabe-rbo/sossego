import SuiteCore

/// Akari (Light Up): ilumine todas as casas brancas sem que uma lâmpada ilumine outra.
/// Cada número diz exatamente quantas lâmpadas tocam aquela casa pelos lados.
public enum AkariRules: GameRules {
    public typealias Options = AkariOptions
    public typealias State = AkariState
    public typealias Move = AkariMove

    public static let rulesVersion = 1
    public static let defaultOptions = AkariOptions(size: .small, difficulty: .easy)

    public static func newGame(options: AkariOptions, seed: UInt64) throws -> AkariState {
        AkariState(board: try AkariGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos vazios, casas repetidas, pretas ou fora do tabuleiro, e gestos que não mudam nada.
    /// Uma casa que já tinha a marca pedida é aceita se outra casa do mesmo gesto mudar.
    /// Lâmpadas em conflito são aceitas: quem mostra o erro é `AkariAnalysis`.
    /// Continuar mexendo depois de resolver também é permitido; cabe à interface travar o tabuleiro.
    public static func applying(_ move: AkariMove, to state: AkariState) -> AkariState? {
        var next = state
        var visited: Set<GridPoint> = []
        for change in move.changes {
            guard state.board.isWhite(change.cell), visited.insert(change.cell).inserted else { return nil }
            next.set(change.mark, at: change.cell)
        }
        return next == state ? nil : next
    }

    public static func status(of state: AkariState) -> GameStatus {
        AkariAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public struct AkariOptions: Codable, Hashable, Sendable {
    public var size: AkariSize
    public var difficulty: AkariDifficulty

    public init(size: AkariSize, difficulty: AkariDifficulty) {
        self.size = size
        self.difficulty = difficulty
    }
}

/// O lado do tabuleiro quadrado.
public enum AkariSize: Int, CaseIterable, Codable, Sendable {
    case small = 7
    case medium = 10
    case large = 14

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum AkariDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta olhar uma casa ou pista de cada vez.
    case easy
    /// Também é preciso ver que uma lâmpada quebraria uma regra na mesma hora.
    case medium
    /// Também é preciso supor uma única marca e seguir as consequências diretas até um absurdo.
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

public enum AkariMark: String, Codable, Sendable {
    case empty
    case lamp
    /// Anotação do jogador: aqui não vai lâmpada. Não influi na vitória.
    case cross
}

public struct AkariState: Equatable, Sendable {
    public let board: AkariBoard
    /// Linha por linha. As casas pretas ficam sempre `.empty`.
    public private(set) var marks: [AkariMark]

    /// Todas as casas marcadas precisam ser brancas.
    public init(board: AkariBoard, lamps: [GridPoint] = [], crosses: [GridPoint] = []) {
        self.board = board
        marks = Array(repeating: .empty, count: board.size.count)
        for cell in crosses { set(.cross, at: cell) }
        for cell in lamps { set(.lamp, at: cell) }
    }

    public subscript(_ p: GridPoint) -> AkariMark { marks[board.size.index(p)] }

    public var lamps: [GridPoint] { marks.indices.filter { marks[$0] == .lamp }.map(board.size.point) }

    mutating func set(_ mark: AkariMark, at p: GridPoint) {
        precondition(board.isWhite(p), "Só casas brancas recebem marcas.")
        marks[board.size.index(p)] = mark
    }
}

extension AkariState: Codable {
    private enum CodingKeys: CodingKey { case board, marks }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        board = try container.decode(AkariBoard.self, forKey: .board)
        marks = try container.decode([AkariMark].self, forKey: .marks)
        guard marks.count == board.cells.count,
              zip(marks, board.cells).allSatisfy({ $0 == .empty || $1 == .white })
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .marks, in: container, debugDescription: "As marcas não combinam com o tabuleiro.")
        }
    }
}

// MARK: Jogada

/// Todas as mudanças de um gesto, para que pintar várias casas arrastando se desfaça de uma vez.
public struct AkariMove: Codable, Equatable, Sendable {
    public struct Change: Codable, Equatable, Sendable {
        public let cell: GridPoint
        public let mark: AkariMark

        public init(cell: GridPoint, mark: AkariMark) {
            self.cell = cell
            self.mark = mark
        }
    }

    public let changes: [Change]

    public init(changes: [Change]) { self.changes = changes }

    /// Põe a mesma marca em todas as casas. Use `.empty` para apagar.
    public init(_ mark: AkariMark, at cells: [GridPoint]) {
        changes = cells.map { Change(cell: $0, mark: mark) }
    }
}
