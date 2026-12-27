import SuiteCore

/// Escolhas antes de começar uma torre.
public struct TurretOptions: Codable, Hashable, Sendable {
    public enum Pace: String, CaseIterable, Codable, Sendable {
        case calm, normal, brisk

        public var name: String {
            switch self {
            case .calm: "Calmo"
            case .normal: "Normal"
            case .brisk: "Apressado"
            }
        }

        /// Passos que uma pedra leva para descer uma fiada, no começo.
        var fallTicks: Int {
            switch self {
            case .calm: 56
            case .normal: 42
            case .brisk: 28
            }
        }
    }

    public enum Width: String, CaseIterable, Codable, Sendable {
        case narrow, medium, wide

        public var columns: Int {
            switch self {
            case .narrow: 9
            case .medium: 12
            case .wide: 15
            }
        }

        public var name: String {
            switch self {
            case .narrow: "Fina"
            case .medium: "Média"
            case .wide: "Larga"
            }
        }
    }

    public enum Stones: String, CaseIterable, Codable, Sendable {
        case plain, varied

        public var name: String {
            switch self {
            case .plain: "Simples"
            case .varied: "Variadas"
            }
        }

        var shapes: [TurretShape] {
            switch self {
            case .plain: [.pair, .beam, .corner, .block, .tee]
            case .varied: [.pair, .beam, .corner, .block, .tee, .cup, .angle, .cross]
            }
        }
    }

    public var pace: Pace
    public var width: Width
    public var stones: Stones

    public init(pace: Pace = .normal, width: Width = .medium, stones: Stones = .plain) {
        self.pace = pace
        self.width = width
        self.stones = stones
    }

    /// Chave do recorde: cada combinação tem o seu.
    public var recordMode: String { "\(pace.rawValue)-\(width.rawValue)-\(stones.rawValue)" }
}

/// Um deslocamento dentro de uma pedra, em colunas e fiadas.
public struct TurretOffset: Codable, Hashable, Sendable {
    public var x: Int
    public var y: Int

    public init(_ x: Int, _ y: Int) {
        self.x = x
        self.y = y
    }
}

public enum TurretShape: String, CaseIterable, Codable, Sendable {
    case pair, beam, corner, block, tee, cup, angle, cross

    /// As casas da pedra deitada, como ela aparece no alto.
    var offsets: [TurretOffset] {
        let cells: [(Int, Int)] = switch self {
        case .pair: [(0, 0), (1, 0)]
        case .beam: [(0, 0), (1, 0), (2, 0)]
        case .corner: [(0, 0), (0, 1), (1, 1)]
        case .block: [(0, 0), (1, 0), (0, 1), (1, 1)]
        case .tee: [(0, 0), (1, 0), (2, 0), (1, 1)]
        case .cup: [(0, 0), (2, 0), (0, 1), (1, 1), (2, 1)]
        case .angle: [(0, 0), (0, 1), (0, 2), (1, 2), (2, 2)]
        case .cross: [(1, 0), (0, 1), (1, 1), (2, 1), (1, 2)]
        }
        return cells.map { TurretOffset($0.0, $0.1) }
    }
}

/// A pedra que está descendo.
public struct TurretStone: Codable, Equatable, Sendable {
    public var shape: TurretShape
    /// Casas relativas ao canto de cima à esquerda, já giradas.
    public var cells: [TurretOffset]
    /// Coluna do canto, sempre dentro da torre; a pedra pode passar da borda e voltar pelo outro lado.
    public var x: Int
    public var y: Int

    public init(shape: TurretShape, x: Int, y: Int) {
        self.shape = shape
        cells = shape.offsets
        self.x = x
        self.y = y
    }

    public var width: Int { (cells.map(\.x).max() ?? 0) + 1 }
    public var height: Int { (cells.map(\.y).max() ?? 0) + 1 }
}

/// Uma casa já assentada.
public struct TurretCell: Codable, Equatable, Sendable {
    /// Lados em que a casa continua na mesma pedra.
    public struct Links: OptionSet, Codable, Equatable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let up = Links(rawValue: 1)
        public static let right = Links(rawValue: 2)
        public static let down = Links(rawValue: 4)
        public static let left = Links(rawValue: 8)
    }

    /// Número de ordem da pedra, para variar o tom.
    public var stone: Int
    public var links: Links

    public init(stone: Int, links: Links = []) {
        self.stone = stone
        self.links = links
    }
}

public struct TurretState: Codable, Equatable, Sendable {
    public static let height = 15

    public var width: Int
    public var pace: TurretOptions.Pace
    public var stones: TurretOptions.Stones
    /// Fiada a fiada, de cima para baixo.
    public var cells: [TurretCell?]
    public var stone: TurretStone
    /// Quantas pedras já saíram, contando a que desce.
    public var count = 1
    public var score = 0
    /// Fiadas completas até agora.
    public var courses = 0
    public var isOver = false
    var random: SeededGenerator
    var fallTimer = 0
    /// Passos já apoiada; ao chegar ao limite, a pedra assenta.
    var lockTimer = 0
    /// Quantas vezes um movimento já adiou o assentamento desta pedra.
    var lockResets = 0
    /// A fiada mais baixa que a pedra já alcançou: só descer além dela recomeça a contagem.
    var deepest = 0
    /// A última coluna apontada pelo mouse; a próxima pedra vai para ela.
    var aimed: Int?
    /// Lado segurado: -1, 0 ou 1, e há quantos passos.
    var held = 0
    var heldTicks = 0
    public var isLowering = false

    public var level: Int { courses / 6 + 1 }

    public func cell(column: Int, row: Int) -> TurretCell? { cells[row * width + column] }

    /// Coluna dentro da torre: passar de um lado leva ao outro.
    public func wrapped(_ column: Int) -> Int { (column % width + width) % width }
}

public enum TurretInput: Codable, Equatable, Sendable {
    /// Segurar um lado (-1 ou 1) anda já e repete; 0 solta.
    case hold(Int)
    case rotate(clockwise: Bool)
    /// Descer mais depressa enquanto segurado.
    case lower(Bool)
    /// Assentar de uma vez.
    case drop
    /// Levar a pedra até esta coluna, como aponta o mouse.
    case aim(Int)
}
