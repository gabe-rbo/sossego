import SuiteCore

/// Sudoku: cada linha, coluna e bloco recebe cada número uma única vez. No Sudoku X, também as duas diagonais.
public enum SudokuRules: GameRules {
    public typealias Options = SudokuOptions
    public typealias State = SudokuState
    public typealias Move = SudokuMove

    public static let rulesVersion = 1
    public static let defaultOptions = SudokuOptions()

    public static func newGame(options: SudokuOptions, seed: UInt64) throws -> SudokuState {
        try SudokuGenerator.puzzle(options: options, seed: seed)
    }

    /// Recusa gestos que não mudam nada e mudanças em casas do enunciado. Números em conflito são aceitos:
    /// quem os mostra é `SudokuState.conflicts`.
    public static func applying(_ move: SudokuMove, to state: SudokuState) -> SudokuState? {
        let grid = state.grid
        var next = state
        switch move {
        case .place(let i, let digit):
            guard next.isEditable(i), (1...grid.side).contains(digit), next.values[i] != digit else { return nil }
            next.values[i] = digit
            next.notes[i] = 0
            // Um número que não bate com nada apaga a própria anotação das vizinhas.
            if grid.peers[i].allSatisfy({ next.values[$0] != digit }) {
                for p in grid.peers[i] { next.notes[p] &= ~UInt16.digit(digit) }
            }
        case .erase(let i):
            guard next.isEditable(i), next.values[i] != 0 || next.notes[i] != 0 else { return nil }
            next.values[i] = 0
            next.notes[i] = 0
        case .toggleNote(let i, let digit):
            guard next.isEditable(i), (1...grid.side).contains(digit), next.values[i] == 0 else { return nil }
            next.notes[i] ^= .digit(digit)
        case .fillNotes:
            for i in 0..<grid.cellCount where next.values[i] == 0 { next.notes[i] = next.candidates(i) }
        }
        return next == state ? nil : next
    }

    public static func status(of state: SudokuState) -> GameStatus {
        state.isSolved ? .finished(.solved) : .playing
    }
}

// MARK: Opções

public enum SudokuSize: Int, CaseIterable, Codable, Sendable {
    case six = 6
    case nine = 9

    public var title: String { "\(rawValue) × \(rawValue)" }
}

/// A técnica mais difícil que o tabuleiro exige. Nenhum nível precisa de tentativa e erro.
public enum SudokuDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta procurar um número que só cabe em um lugar, ou um lugar em que só cabe um número.
    case easy
    /// Também é preciso cruzar um bloco com uma linha, ou reconhecer pares e trios.
    case medium
    /// Também é preciso ver padrões que ligam várias linhas, colunas e casas de dois candidatos.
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

public struct SudokuOptions: Codable, Hashable, Sendable {
    public var size: SudokuSize
    public var difficulty: SudokuDifficulty
    /// Sudoku X: as duas diagonais também não repetem números.
    public var diagonals: Bool

    public init(size: SudokuSize = .nine, difficulty: SudokuDifficulty = .easy, diagonals: Bool = false) {
        self.size = size
        self.difficulty = difficulty
        self.diagonals = diagonals
    }
}

// MARK: Posição

public struct SudokuState: Equatable, Sendable {
    public let side: Int
    public let hasDiagonals: Bool
    /// O enunciado, linha por linha. 0 é casa vazia.
    public let givens: [Int]
    /// O enunciado mais o que o jogador escreveu.
    public internal(set) var values: [Int]
    /// Anotações do jogador: um bit por número.
    public internal(set) var notes: [UInt16]

    public var grid: SudokuGrid { .shared(side: side, diagonals: hasDiagonals) }

    /// Recusa enunciados de tamanho errado ou com números fora do intervalo.
    public init?(side: Int, diagonals: Bool = false, givens: [Int]) {
        guard [4, 6, 9].contains(side), givens.count == side * side,
              givens.allSatisfy({ (0...side).contains($0) })
        else { return nil }
        self.side = side
        hasDiagonals = diagonals
        self.givens = givens
        values = givens
        notes = Array(repeating: 0, count: side * side)
    }

    public func isEditable(_ i: Int) -> Bool { values.indices.contains(i) && givens[i] == 0 }

    /// Os números que ainda não aparecem em nenhuma vizinha da casa.
    public func candidates(_ i: Int) -> UInt16 {
        grid.peers[i].reduce(into: grid.allDigits) { mask, p in
            if values[p] != 0 { mask &= ~UInt16.digit(values[p]) }
        }
    }

    /// Casas cujo número se repete na mesma linha, coluna, bloco ou diagonal.
    public var conflicts: Set<Int> {
        var result: Set<Int> = []
        for i in values.indices where values[i] != 0 && grid.peers[i].contains(where: { values[$0] == values[i] }) {
            result.insert(i)
        }
        return result
    }

    public var isSolved: Bool { !values.contains(0) && conflicts.isEmpty }

    /// Quantas vezes cada número ainda pode entrar, na ordem de 1 a `side`.
    public var remaining: [Int] {
        (1...side).map { d in max(0, side - values.count { $0 == d }) }
    }
}

extension SudokuState: Codable {
    private enum CodingKeys: CodingKey { case side, diagonals, givens, values, notes }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let side = try container.decode(Int.self, forKey: .side)
        let diagonals = try container.decode(Bool.self, forKey: .diagonals)
        let givens = try container.decode([Int].self, forKey: .givens)
        let values = try container.decode([Int].self, forKey: .values)
        let notes = try container.decode([UInt16].self, forKey: .notes)
        guard var state = SudokuState(side: side, diagonals: diagonals, givens: givens),
              values.count == givens.count, notes.count == givens.count,
              values.allSatisfy({ (0...side).contains($0) }),
              notes.allSatisfy({ $0 & ~((1 << UInt16(side)) - 1) == 0 }),
              zip(givens, values).allSatisfy({ $0 == 0 || $0 == $1 })
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .values, in: container, debugDescription: "Tabuleiro de Sudoku inconsistente.")
        }
        state.values = values
        state.notes = notes
        self = state
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(side, forKey: .side)
        try container.encode(hasDiagonals, forKey: .diagonals)
        try container.encode(givens, forKey: .givens)
        try container.encode(values, forKey: .values)
        try container.encode(notes, forKey: .notes)
    }
}

// MARK: Jogada

public enum SudokuMove: Codable, Equatable, Sendable {
    case place(cell: Int, digit: Int)
    /// Apaga o número e as anotações da casa.
    case erase(cell: Int)
    case toggleNote(cell: Int, digit: Int)
    /// Anota todos os candidatos em todas as casas vazias.
    case fillNotes
}
