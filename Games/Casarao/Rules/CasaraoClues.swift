import SuiteCore

/// Uma pista: quem levou, com o quê ou onde escondeu. Seis pessoas, seis objetos e nove cômodos.
public struct Clue: RawRepresentable, Hashable, Codable, Comparable, Sendable {
    public enum Kind: Int, CaseIterable, Codable, Sendable { case suspect, tool, room }

    public static let count = 21
    public static let suspects = (0..<6).map { Clue(rawValue: $0) }
    public static let tools = (6..<12).map { Clue(rawValue: $0) }
    public static let rooms = (12..<21).map { Clue(rawValue: $0) }
    public static let all = suspects + tools + rooms

    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static func room(_ index: Int) -> Clue { Clue(rawValue: 12 + index) }

    public var kind: Kind { rawValue < 6 ? .suspect : rawValue < 12 ? .tool : .room }
    /// A posição entre as pistas do mesmo tipo.
    public var index: Int { kind == .suspect ? rawValue : kind == .tool ? rawValue - 6 : rawValue - 12 }

    public static func of(_ kind: Kind) -> [Clue] { kind == .suspect ? suspects : kind == .tool ? tools : rooms }
    public static func < (a: Clue, b: Clue) -> Bool { a.rawValue < b.rawValue }
    var isValid: Bool { (0..<Clue.count).contains(rawValue) }
}

/// Uma versão dos fatos: quem, com o quê e onde.
public struct Theory: Hashable, Codable, Sendable {
    public var suspect: Clue
    public var tool: Clue
    public var room: Clue

    public init(_ suspect: Clue, _ tool: Clue, _ room: Clue) {
        self.suspect = suspect
        self.tool = tool
        self.room = room
    }

    public var clues: [Clue] { [suspect, tool, room] }
    public func contains(_ clue: Clue) -> Bool { clue == suspect || clue == tool || clue == room }
    var isValid: Bool {
        clues.allSatisfy(\.isValid) && suspect.kind == .suspect && tool.kind == .tool && room.kind == .room
    }
}

/// Uma pergunta feita à mesa. Quem não tinha nada fica entre quem perguntou e quem respondeu.
public struct Inquiry: Hashable, Codable, Sendable {
    public internal(set) var asker: Int
    public let theory: Theory
    /// Quem tem uma das três e precisa mostrar. `nil` se ninguém tinha.
    public internal(set) var answerer: Int?
    /// A carta mostrada, só para quem a viu. `nil` para os outros, ou enquanto não foi mostrada.
    public internal(set) var shown: Clue?

    /// Quem disse não ter nenhuma das três, na ordem em que respondeu.
    public func passed(players: Int) -> [Int] {
        let last = answerer.map { ($0 - asker + players) % players } ?? players
        return (1..<max(1, last)).map { (asker + $0) % players }
    }
}

public struct Accusation: Hashable, Codable, Sendable {
    public internal(set) var seat: Int
    public let theory: Theory
}

public struct CasaraoOptions: Codable, Hashable, Sendable {
    /// Como se anda pela casa.
    public enum Walking: String, CaseIterable, Codable, Sendable {
        /// Até a soma de dois dados.
        case dice
        /// De qualquer lugar para qualquer cômodo.
        case free
    }

    /// O que o caderno anota sozinho.
    public enum Notebook: String, CaseIterable, Codable, Sendable {
        /// Só as cartas da pessoa.
        case blank
        /// O que foi visto e dito à mesa.
        case facts
        /// Também o que dá para concluir disso.
        case deductions
    }

    public static let playerRange = 3...6

    public var players: Int
    public var level: ComputerLevel
    public var walking: Walking
    /// Dá para ficar no cômodo e perguntar de novo.
    public var canStay: Bool
    public var hasPassages: Bool
    public var notebook: Notebook

    public init(
        players: Int = 4, level: ComputerLevel = .casual, walking: Walking = .dice, canStay: Bool = true,
        hasPassages: Bool = true, notebook: Notebook = .facts
    ) {
        self.players = players
        self.level = level
        self.walking = walking
        self.canStay = canStay
        self.hasPassages = hasPassages
        self.notebook = notebook
    }
}
