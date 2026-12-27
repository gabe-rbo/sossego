import SuiteCore

/// Campo minado: abra todas as casas sem mina. Cada número conta as minas nas oito vizinhas.
public enum CampoMinadoRules: GameRules {
    public typealias Options = MineOptions
    public typealias State = MineState
    public typealias Move = MineMove

    public static let rulesVersion = 1
    public static let defaultOptions = MineOptions()

    public static func newGame(options: MineOptions, seed: UInt64) throws -> MineState {
        try MineGenerator.field(options: options, seed: seed)
    }

    /// Abrir uma mina é uma jogada legal que perde a partida. Uma casa com bandeira não abre.
    public static func applying(_ move: MineMove, to state: MineState) -> MineState? {
        guard !state.isLost else { return nil }
        var next = state
        switch move {
        case .open(let i):
            guard state.isClosed(i), !state.flags[i] else { return nil }
            next.open(i)
        case .flag(let i):
            guard state.isClosed(i) else { return nil }
            next.flags[i].toggle()
        case .chord(let i):
            // Com tantas bandeiras em volta quanto diz o número, abre as outras vizinhas de uma vez.
            guard state.field.contains(i), state.opened[i] else { return nil }
            let around = state.field.neighbors(of: i)
            let targets = around.filter { !state.opened[$0] && !state.flags[$0] }
            guard !targets.isEmpty, around.count(where: { state.flags[$0] }) == state.number(i) else { return nil }
            for j in targets where !next.opened[j] { next.open(j) }
        }
        return next
    }

    public static func status(of state: MineState) -> GameStatus {
        if state.isLost { return .finished(.lost) }
        return state.isCleared ? .finished(.solved) : .playing
    }

    /// Abrir mostra o que havia embaixo, então desfazer não volta atrás disso. Bandeiras se desfazem.
    public static func reveals(_ move: MineMove, from old: MineState, to new: MineState) -> Bool {
        if case .flag = move { false } else { true }
    }
}

// MARK: Opções

public enum MineSize: Int, CaseIterable, Codable, Sendable {
    case small, medium, large

    public var rows: Int { self == .small ? 9 : 16 }
    public var columns: Int {
        switch self {
        case .small: 9
        case .medium: 16
        case .large: 30
        }
    }

    public var title: String { "\(columns) × \(rows)" }
}

/// O raciocínio mais difícil que o campo exige. Nenhum nível precisa de chute.
public enum MineDifficulty: Int, CaseIterable, Codable, Comparable, Sendable {
    /// Basta contar as vizinhas de um número de cada vez.
    case easy
    /// Também é preciso comparar dois números que dividem casas.
    case medium
    /// Também é preciso supor uma mina, ou a falta dela, e ver que um número fica impossível.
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

public struct MineOptions: Codable, Hashable, Sendable {
    public var size: MineSize
    public var difficulty: MineDifficulty

    public init(size: MineSize = .small, difficulty: MineDifficulty = .easy) {
        self.size = size
        self.difficulty = difficulty
    }

    public var mineCount: Int {
        switch size {
        case .small: 10
        case .medium: difficulty == .easy ? 34 : 40
        case .large: difficulty == .easy ? 75 : 99
        }
    }
}

// MARK: Campo

/// As medidas do campo e a vizinhança das casas, contadas linha por linha.
public struct MineField: Codable, Hashable, Sendable {
    public let rows: Int
    public let columns: Int

    public init(rows: Int, columns: Int) {
        precondition(rows > 0 && columns > 0)
        self.rows = rows
        self.columns = columns
    }

    public var count: Int { rows * columns }
    public func contains(_ i: Int) -> Bool { (0..<count).contains(i) }

    public func neighbors(of i: Int) -> [Int] {
        let row = i / columns, column = i % columns
        var result: [Int] = []
        result.reserveCapacity(8)
        for r in max(0, row - 1)...min(rows - 1, row + 1) {
            for c in max(0, column - 1)...min(columns - 1, column + 1) where r != row || c != column {
                result.append(r * columns + c)
            }
        }
        return result
    }
}

public struct MineState: Equatable, Sendable {
    public let field: MineField
    public let mines: [Bool]
    public internal(set) var opened: [Bool]
    public internal(set) var flags: [Bool]

    /// Um campo com nada aberto. Recusa vetores de tamanho errado.
    public init?(field: MineField, mines: [Int], opened: [Int] = [], flags: [Int] = []) {
        guard mines.allSatisfy(field.contains), opened.allSatisfy(field.contains),
              flags.allSatisfy(field.contains)
        else { return nil }
        self.field = field
        var all = Array(repeating: false, count: field.count)
        for i in mines { all[i] = true }
        self.mines = all
        self.opened = Array(repeating: false, count: field.count)
        self.flags = Array(repeating: false, count: field.count)
        for i in opened { self.opened[i] = true }
        for i in flags { self.flags[i] = true }
    }

    public var mineCount: Int { mines.count { $0 } }
    public var flagCount: Int { flags.count { $0 } }
    public func isClosed(_ i: Int) -> Bool { field.contains(i) && !opened[i] }

    /// Quantas minas há em volta.
    public func number(_ i: Int) -> Int { field.neighbors(of: i).count { mines[$0] } }

    public var isLost: Bool { opened.indices.contains { opened[$0] && mines[$0] } }
    public var isCleared: Bool { opened.indices.allSatisfy { opened[$0] || mines[$0] } }

    /// Abre a casa e, se não houver mina em volta, segue abrindo as vizinhas. Bandeiras ficam no lugar.
    mutating func open(_ start: Int) {
        opened[start] = true
        flags[start] = false
        guard !mines[start] else { return }
        var frontier = [start]
        while let i = frontier.popLast() {
            guard number(i) == 0 else { continue }
            for j in field.neighbors(of: i) where !opened[j] && !flags[j] {
                opened[j] = true
                frontier.append(j)
            }
        }
    }

    /// O que o jogador vê: os números abertos e o total de minas. É só isto que o raciocínio recebe.
    public var view: MineView {
        MineView(field: field, mineCount: mineCount,
                 numbers: (0..<field.count).map { opened[$0] && !mines[$0] ? number($0) : nil })
    }
}

extension MineState: Codable {
    private enum CodingKeys: CodingKey { case field, mines, opened, flags }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let field = try container.decode(MineField.self, forKey: .field)
        let mines = try container.decode([Int].self, forKey: .mines)
        let opened = try container.decode([Int].self, forKey: .opened)
        let flags = try container.decode([Int].self, forKey: .flags)
        guard field.rows > 0, field.columns > 0, field.rows <= 100, field.columns <= 100,
              let state = MineState(field: field, mines: mines, opened: opened, flags: flags)
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .mines, in: container, debugDescription: "Campo inconsistente.")
        }
        self = state
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(field, forKey: .field)
        func indices(_ values: [Bool]) -> [Int] { values.indices.filter { values[$0] } }
        try container.encode(indices(mines), forKey: .mines)
        try container.encode(indices(opened), forKey: .opened)
        try container.encode(indices(flags), forKey: .flags)
    }
}

// MARK: Jogada

public enum MineMove: Codable, Equatable, Sendable {
    case open(Int)
    /// Põe ou tira a bandeira.
    case flag(Int)
    case chord(Int)
}
