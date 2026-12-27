import SuiteCore

public struct PantryOptions: Codable, Hashable, Sendable {
    public enum Difficulty: String, CaseIterable, Codable, Sendable {
        case easy, normal, hard

        public var name: String {
            switch self {
            case .easy: "Fácil"
            case .normal: "Normal"
            case .hard: "Difícil"
            }
        }

        var cats: Int {
            switch self {
            case .easy: 2
            case .normal: 3
            case .hard: 4
            }
        }

        /// Quanto um gato anda por passo, na primeira fase. O camundongo anda 12.
        var catSpeed: Int {
            switch self {
            case .easy: 8
            case .normal: 9
            case .hard: 10
            }
        }
    }

    public var difficulty: Difficulty

    public init(difficulty: Difficulty = .normal) {
        self.difficulty = difficulty
    }

    public var recordMode: String { difficulty.rawValue }
}

/// Quem anda pela despensa: de uma casa para a vizinha em `Walker.unit` partes.
public struct Walker: Codable, Equatable, Sendable {
    public static let unit = 120

    /// A casa de onde saiu.
    public var cell: GridPoint
    public var heading: GridDirection
    /// Quanto já andou em direção à vizinha.
    public var step = 0
    public var isMoving = false

    public init(cell: GridPoint, heading: GridDirection = .left) {
        self.cell = cell
        self.heading = heading
    }

    /// Posição em partes de casa: coluna e linha.
    public var position: (x: Int, y: Int) {
        let moved = cell.moved(heading)
        return (cell.column * Self.unit + (moved.column - cell.column) * step,
                cell.row * Self.unit + (moved.row - cell.row) * step)
    }
}

public struct PantryCat: Codable, Equatable, Sendable {
    public enum Kind: Int, CaseIterable, Codable, Sendable {
        /// Vai direto ao camundongo.
        case mingau
        /// Vai aonde ele está indo.
        case fumaca
        /// Vigia o sininho mais perto dele.
        case canela
        /// Passeia, e só persegue de perto.
        case pingo

        public var name: String {
            switch self {
            case .mingau: "Mingau"
            case .fumaca: "Fumaça"
            case .canela: "Canela"
            case .pingo: "Pingo"
            }
        }
    }

    public var kind: Kind
    public var walker: Walker
    /// Passos até sair do cesto.
    public var waiting: Int
    /// Passos de susto depois do sininho.
    public var scared = 0
    /// Passos de soneca.
    public var nap = 0
    var awake = 0

    public init(kind: Kind, walker: Walker, waiting: Int = 0, scared: Int = 0) {
        self.kind = kind
        self.walker = walker
        self.waiting = waiting
        self.scared = scared
    }
}

public struct PantryState: Codable, Equatable, Sendable {
    public var difficulty: PantryOptions.Difficulty
    public var level = 1
    /// Uma casa por posição: se ainda tem farelo.
    public var crumbs: [Bool] = []
    public var bells: [GridPoint] = []
    public var mouse: Walker
    /// A direção pedida no teclado, que vale assim que der.
    var wanted: GridDirection?
    /// A casa clicada, para onde o camundongo vai sozinho.
    public var goal: GridPoint?
    public var cats: [PantryCat] = []
    public var score = 0
    public var lives = 3
    /// Passos antes de tudo começar a andar.
    public var ready = 0
    /// Gatos já mandados para o cesto com o mesmo sininho.
    var chain = 0
    /// Passos que o queijo ainda fica.
    public var cheese = 0
    var cheeses = 0
    public var isOver = false
    var random: SeededGenerator

    public var maze: PantryMaze { PantryMaze.forLevel(level) }
    public var crumbsLeft: Int { crumbs.count { $0 } }
}

public enum PantryInput: Codable, Equatable, Sendable {
    case turn(GridDirection)
    case go(GridPoint)
}
