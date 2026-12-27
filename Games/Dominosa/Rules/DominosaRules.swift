import SuiteCore

/// Dominó escondido (Dominosa): ache onde está cada dominó do jogo completo, sem repetir nenhum.
public enum DominosaRules: GameRules {
    public typealias Options = DominosaOptions
    public typealias State = DominosaState
    public typealias Move = DominosaMove

    public static let rulesVersion = 1
    public static let defaultOptions = DominosaOptions()

    public static func newGame(options: DominosaOptions, seed: UInt64) throws -> DominosaState {
        DominosaState(board: try DominosaGenerator.board(options: options, seed: seed))
    }

    /// Recusa gestos vazios ou que não mudam nada, lugares repetidos ou inexistentes e dominós que se cobrem.
    /// Dominós repetidos são aceitos: quem mostra o erro é `DominosaAnalysis`.
    public static func applying(_ move: DominosaMove, to state: DominosaState) -> DominosaState? {
        var marks = state.marks, visited: Set<Int> = []
        for change in move.changes {
            guard marks.indices.contains(change.place), visited.insert(change.place).inserted else { return nil }
            marks[change.place] = change.mark
        }
        return marks == state.marks ? nil : DominosaState(board: state.board, marks: marks)
    }

    public static func status(of state: DominosaState) -> GameStatus {
        DominosaAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public enum DominosaSize: Int, CaseIterable, Codable, Sendable {
    /// O maior número do jogo de dominós.
    case small = 5, medium = 7, large = 9

    public var title: String { "0 a \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum DominosaDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta achar um dominó com um lugar só, ou uma casa com um vizinho livre só.
    case easy
    /// Também é preciso juntar todos os lugares de um dominó, ou todos os vizinhos de uma casa.
    case medium
    /// Também é preciso supor um dominó, ou a falta dele, e seguir as consequências diretas até um absurdo.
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

public struct DominosaOptions: Codable, Hashable, Sendable {
    public var size: DominosaSize
    public var difficulty: DominosaDifficulty

    public init(size: DominosaSize = .small, difficulty: DominosaDifficulty = .easy) {
        self.size = size
        self.difficulty = difficulty
    }
}

// MARK: Posição

public enum DominosaMark: Character, CaseIterable, Sendable {
    case empty = "."
    case domino = "#"
    /// Anotação do jogador: aqui não há dominó. Não influi na vitória.
    case blocked = "x"
}

public struct DominosaState: Equatable, Sendable {
    public let board: DominosaBoard
    /// Um por lugar. Dois dominós nunca cobrem a mesma casa.
    public let marks: [DominosaMark]

    public init(board: DominosaBoard) {
        self.board = board
        marks = Array(repeating: .empty, count: board.placeCount)
    }

    /// Falha se dois dominós cobrem a mesma casa.
    public init?(board: DominosaBoard, marks: [DominosaMark]) {
        guard marks.count == board.placeCount else { return nil }
        let covered = marks.indices.filter { marks[$0] == .domino }.flatMap(board.cells(of:))
        guard Set(covered).count == covered.count else { return nil }
        self.board = board
        self.marks = marks
    }

    /// O dominó que cobre a casa.
    public func domino(at cell: GridPoint) -> Int? { board.places(around: cell).first { marks[$0] == .domino } }
}

/// As marcas são salvas como um texto só, linha por linha.
extension DominosaState: Codable {
    private enum CodingKeys: CodingKey { case board, marks }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .marks)
        let marks = text.compactMap(DominosaMark.init)
        guard marks.count == text.count, let state = DominosaState(board: try container.decode(DominosaBoard.self, forKey: .board), marks: marks)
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
public struct DominosaMove: Codable, Equatable, Sendable {
    public struct Change: Codable, Equatable, Sendable {
        public let place: Int
        public let mark: DominosaMark

        public init(place: Int, mark: DominosaMark) {
            self.place = place
            self.mark = mark
        }
    }

    public let changes: [Change]

    public init(changes: [Change]) { self.changes = changes }
    public init(_ mark: DominosaMark, at place: Int) { changes = [Change(place: place, mark: mark)] }
}

extension DominosaMark: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard text.count == 1, let mark = DominosaMark(rawValue: text.first!) else {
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
public struct DominosaAnalysis: Equatable, Sendable {
    /// Os lugares com um dominó que aparece mais de uma vez.
    public let repeated: Set<Int>
    public let dominoCount: Int
    public let isSolved: Bool

    public init(of state: DominosaState) {
        let placed = state.marks.indices.filter { state.marks[$0] == .domino }
        repeated = Dictionary(grouping: placed, by: state.board.pair(at:)).values
            .reduce(into: []) { if $1.count > 1 { $0.formUnion($1) } }
        dominoCount = placed.count
        // Com todas as casas cobertas e nenhum repetido, o jogo está completo.
        isSolved = placed.count * 2 == state.board.size.count && repeated.isEmpty
    }
}
