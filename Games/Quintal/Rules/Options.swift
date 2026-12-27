import SuiteCore

public enum Difficulty: String, CaseIterable, Codable, Sendable {
    case easy, normal, hard

    public var name: String {
        switch self {
        case .easy: "Fácil"
        case .normal: "Normal"
        case .hard: "Difícil"
        }
    }

    public var note: String {
        switch self {
        case .easy: "30 ondas, e os bichos só vêm da esquerda."
        case .normal: "40 ondas, com bichos da esquerda e de cima."
        case .hard: "50 ondas. Bichos mais fortes, dos dois lados."
        }
    }

    /// No Fácil os bichos só cruzam de um lado para o outro.
    public var crossings: [Field.Crossing] { self == .easy ? [.across] : [.across, .down] }

    public var waves: Int {
        switch self {
        case .easy: 30
        case .normal: 40
        case .hard: 50
        }
    }

    var healthScale: Double {
        switch self {
        case .easy: 0.58
        case .normal: 0.7
        case .hard: 0.75
        }
    }
}

public enum Mode: String, CaseIterable, Codable, Sendable {
    /// Moedas entram a cada bicho.
    case classic
    /// Todas as moedas no começo, e nenhuma depois.
    case treasure
    /// Sem última onda.
    case endless

    public var name: String {
        switch self {
        case .classic: "Clássico"
        case .treasure: "Cofrinho"
        case .endless: "Sem fim"
        }
    }

    public var note: String {
        switch self {
        case .classic: "Cada bicho rende moedas."
        case .treasure: "Todas as moedas vêm no começo. Planeje bem."
        case .endless: "As ondas não acabam. Até onde você vai?"
        }
    }
}

/// O que já está no quintal antes de você chegar.
public enum Yard: String, CaseIterable, Codable, Sendable {
    case open, stones, garden, well

    public var name: String {
        switch self {
        case .open: "Gramado"
        case .stones: "Pedras"
        case .garden: "Horta"
        case .well: "Poço"
        }
    }

    /// Cantos dos blocos de duas por duas casas que não dá para usar.
    public var obstacles: [GridPoint] {
        switch self {
        case .open: []
        case .stones:
            [GridPoint(3, 5), GridPoint(13, 4), GridPoint(5, 17), GridPoint(12, 18), GridPoint(8, 9), GridPoint(2, 20)]
        case .garden:
            [GridPoint(3, 3), GridPoint(3, 5), GridPoint(3, 7), GridPoint(13, 15), GridPoint(13, 17), GridPoint(13, 19)]
        case .well:
            [GridPoint(7, 10), GridPoint(7, 12), GridPoint(9, 10), GridPoint(9, 12)]
        }
    }
}

public struct QuintalOptions: Codable, Hashable, Sendable {
    public var difficulty: Difficulty
    public var mode: Mode
    public var yard: Yard

    public init(difficulty: Difficulty = .normal, mode: Mode = .classic, yard: Yard = .open) {
        self.difficulty = difficulty
        self.mode = mode
        self.yard = yard
    }

    public var recordMode: String { "\(difficulty.rawValue)-\(mode.rawValue)-\(yard.rawValue)" }
}
