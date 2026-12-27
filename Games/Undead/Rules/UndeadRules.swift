import SuiteCore

/// Monstros e espelhos (Undead): descubra quem mora em cada casa pelo que se vê, direto ou por espelhos, de cada lugar da borda.
public enum UndeadRules: GameRules {
    public typealias Options = UndeadOptions
    public typealias State = UndeadState
    public typealias Move = UndeadMove

    public static let rulesVersion = 1
    public static let defaultOptions = UndeadOptions()

    public static func newGame(options: UndeadOptions, seed: UInt64) throws -> UndeadState {
        UndeadState(board: try UndeadGenerator.board(options: options, seed: seed))
    }

    /// Recusa jogadas vazias ou que não mudam nada, espelhos e casas repetidas ou inexistentes.
    /// Monstros que contrariam as pistas são aceitos: quem mostra o erro é `UndeadAnalysis`.
    public static func applying(_ move: UndeadMove, to state: UndeadState) -> UndeadState? {
        var next = state, visited: Set<Int> = []
        for change in move.changes {
            guard state.marks.indices.contains(change.cell), state.board.mirrors[change.cell] == nil, visited.insert(change.cell).inserted
            else { return nil }
            next.marks[change.cell] = change.mark
        }
        return next == state ? nil : next
    }

    public static func status(of state: UndeadState) -> GameStatus {
        UndeadAnalysis(of: state).isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public enum UndeadSize: Int, CaseIterable, Codable, Sendable {
    case tiny = 4, small = 5, medium = 6, large = 7

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// Até onde o raciocínio precisa ir. Cada nível inclui os anteriores.
public enum UndeadDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta olhar uma pista por vez, ou o total de um tipo de monstro.
    case easy
    /// Também é preciso juntar as duas pontas do mesmo olhar.
    case medium
    /// Também é preciso supor um monstro e seguir as consequências diretas até um absurdo.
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

public struct UndeadOptions: Codable, Hashable, Sendable {
    public var size: UndeadSize
    public var difficulty: UndeadDifficulty

    public init(size: UndeadSize = .tiny, difficulty: UndeadDifficulty = .easy) {
        self.size = size
        self.difficulty = difficulty
    }
}

// MARK: Posição

/// Os monstros que ainda podem estar em uma casa. Com um só, a casa está respondida; com dois, há uma anotação.
public struct UndeadMark: Hashable, Sendable {
    /// Um bit por tipo, nunca zero.
    public let bits: UInt8

    public init?(bits: UInt8) {
        guard (1...7).contains(bits) else { return nil }
        self.bits = bits
    }

    public init(_ monster: UndeadMonster) { bits = 1 << monster.rawValue }

    /// Nada escrito: qualquer um pode estar ali.
    public static let empty = UndeadMark(bits: 7)!

    public func allows(_ monster: UndeadMonster) -> Bool { bits >> monster.rawValue & 1 == 1 }
    public var monsters: [UndeadMonster] { UndeadMonster.allCases.filter(allows) }
    public var isDecided: Bool { bits.nonzeroBitCount == 1 }
    /// O monstro posto aqui.
    public var monster: UndeadMonster? { isDecided ? UndeadMonster(rawValue: bits.trailingZeroBitCount) : nil }

    /// Descarta um tipo, ou volta a aceitá-lo. `nil` se não sobraria nenhum.
    public func toggling(_ monster: UndeadMonster) -> UndeadMark? { UndeadMark(bits: bits ^ 1 << monster.rawValue) }
}

public struct UndeadState: Equatable, Sendable {
    public let board: UndeadBoard
    /// Uma por casa. As dos espelhos ficam sempre vazias.
    public fileprivate(set) var marks: [UndeadMark]

    public init(board: UndeadBoard) {
        self.board = board
        marks = Array(repeating: .empty, count: board.size.count)
    }

    /// Falha se faltam ou sobram marcas, ou se há uma em um espelho.
    public init?(board: UndeadBoard, marks: [UndeadMark]) {
        guard marks.count == board.size.count, zip(board.mirrors, marks).allSatisfy({ $0 == nil || $1 == .empty }) else { return nil }
        self.board = board
        self.marks = marks
    }
}

/// As marcas são salvas como um texto só, um algarismo por casa.
extension UndeadState: Codable {
    private enum CodingKeys: CodingKey { case board, marks }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let text = try container.decode(String.self, forKey: .marks)
        let marks = text.compactMap { $0.wholeNumberValue.flatMap { UInt8(exactly: $0) }.flatMap(UndeadMark.init(bits:)) }
        guard marks.count == text.count, let state = UndeadState(board: try container.decode(UndeadBoard.self, forKey: .board), marks: marks)
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .marks, in: container, debugDescription: "As marcas não combinam com o tabuleiro.")
        }
        self = state
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(board, forKey: .board)
        try container.encode(marks.map { String($0.bits) }.joined(), forKey: .marks)
    }
}

// MARK: Jogada

/// Tudo o que um gesto muda, desfeito de uma vez.
public struct UndeadMove: Codable, Equatable, Sendable {
    public struct Change: Codable, Equatable, Sendable {
        public let cell: Int
        public let mark: UndeadMark

        public init(cell: Int, mark: UndeadMark) {
            self.cell = cell
            self.mark = mark
        }
    }

    public let changes: [Change]

    public init(changes: [Change]) { self.changes = changes }
    public init(_ mark: UndeadMark, at cell: Int) { changes = [Change(cell: cell, mark: mark)] }
}

extension UndeadMark: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let mark = UndeadMark(bits: try container.decode(UInt8.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Marca desconhecida.")
        }
        self = mark
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(bits)
    }
}

// MARK: O que a interface mostra

/// Calcule uma vez por posição e reutilize.
public struct UndeadAnalysis: Equatable, Sendable {
    public enum ClueStatus: Equatable, Sendable {
        /// Ainda há casas sem resposta no caminho.
        case pending
        case satisfied
        /// Já se veem monstros demais.
        case tooMany
        /// Mesmo com o que falta, não dá para ver tantos.
        case tooFew

        public var isViolated: Bool { self == .tooMany || self == .tooFew }
    }

    public let sightlines: [UndeadSightline]
    public let clues: [ClueStatus]
    /// Quantos monstros de cada tipo já estão no tabuleiro.
    public let placed: [Int]
    public let openCount: Int
    public let isSolved: Bool

    public init(of state: UndeadState) {
        let board = state.board
        sightlines = board.sightlines
        var clues = Array(repeating: ClueStatus.pending, count: board.clues.count)
        for line in sightlines {
            for end in 0..<2 {
                var sure = 0, open = 0
                for stop in line.stops {
                    if let monster = state.marks[stop.cell].monster {
                        sure += monster.isSeen(reflected: stop.isReflected[end]) ? 1 : 0
                    } else {
                        open += 1
                    }
                }
                let clue = board.clues[line.clues[end]]
                clues[line.clues[end]] = sure > clue ? .tooMany : sure + open < clue ? .tooFew : open == 0 ? .satisfied : .pending
            }
        }
        self.clues = clues
        placed = UndeadMonster.allCases.map { monster in state.marks.count { $0.monster == monster } }
        openCount = state.marks.indices.count { board.mirrors[$0] == nil && !state.marks[$0].isDecided }
        isSolved = openCount == 0 && placed == board.totals && clues.allSatisfy { $0 == .satisfied }
    }
}
