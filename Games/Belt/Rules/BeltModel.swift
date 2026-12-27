import ArcadeKit
import SuiteCore

public struct BeltOptions: Codable, Hashable, Sendable {
    public enum Difficulty: String, CaseIterable, Codable, Sendable {
        case easy, normal, hard

        public var name: String {
            switch self {
            case .easy: "Fácil"
            case .normal: "Normal"
            case .hard: "Difícil"
            }
        }

        /// Casas por passo de uma pedra grande na primeira onda.
        var rockSpeed: Double {
            switch self {
            case .easy: 0.03
            case .normal: 0.045
            case .hard: 0.062
            }
        }

        var firstWave: Int {
            switch self {
            case .easy: 3
            case .normal: 4
            case .hard: 5
            }
        }

        var lives: Int {
            switch self {
            case .easy: 5
            case .normal: 3
            case .hard: 3
            }
        }

        /// Erro máximo da mira do drone, em radianos.
        var droneScatter: Double {
            switch self {
            case .easy: 0.7
            case .normal: 0.35
            case .hard: 0.14
            }
        }
    }

    public var difficulty: Difficulty

    public init(difficulty: Difficulty = .normal) { self.difficulty = difficulty }

    public var recordMode: String { difficulty.rawValue }
}

public struct Ship: Codable, Equatable, Sendable {
    public var position: Vector
    public var velocity: Vector
    /// Radianos; zero aponta para a direita e o sentido é o do relógio.
    public var angle: Double

    public init(position: Vector, velocity: Vector, angle: Double) {
        self.position = position
        self.velocity = velocity
        self.angle = angle
    }
}

public struct Rock: Codable, Equatable, Sendable {
    public var position: Vector
    public var velocity: Vector
    /// 3 é grande, 1 é pequena.
    public var size: Int
    /// Só para o desenho variar de uma pedra para outra.
    public var shape: Int

    public init(position: Vector, velocity: Vector, size: Int, shape: Int = 0) {
        self.position = position
        self.velocity = velocity
        self.size = size
        self.shape = shape
    }

    public var radius: Double { [0.55, 1.05, 1.8][size - 1] }
}

public struct Shot: Codable, Equatable, Sendable {
    public var position: Vector
    public var velocity: Vector
    public var ticksLeft: Int

    public init(position: Vector, velocity: Vector, ticksLeft: Int) {
        self.position = position
        self.velocity = velocity
        self.ticksLeft = ticksLeft
    }
}

public struct Drone: Codable, Equatable, Sendable {
    public var position: Vector
    public var velocity: Vector
    public var reload: Int

    public init(position: Vector, velocity: Vector, reload: Int) {
        self.position = position
        self.velocity = velocity
        self.reload = reload
    }
}

public struct Spark: Codable, Equatable, Sendable {
    public static let lifetime = 30
    public var position: Vector
    public var radius: Double
    public var ticksLeft = lifetime
}

/// O que está seguro no teclado, sempre o conjunto todo.
public struct ShipControls: Codable, Equatable, Sendable {
    public var turn: Int
    public var thrust: Bool
    public var fire: Bool

    public init(turn: Int = 0, thrust: Bool = false, fire: Bool = false) {
        self.turn = turn
        self.thrust = thrust
        self.fire = fire
    }
}

public struct BeltState: Codable, Equatable, Sendable {
    public static let width = 32.0
    public static let height = 22.0
    public static let shipRadius = 0.55
    public static let droneRadius = 0.8

    public var difficulty: BeltOptions.Difficulty
    public var ship: Ship
    public var keys = ShipControls()
    /// Botões do mouse: o mesmo formato, sem giro.
    public var mouse = ShipControls()
    /// Ponto para onde o mouse pede que a nave olhe.
    public var aim: Vector?
    public var rocks: [Rock] = []
    public var shots: [Shot] = []
    public var enemyShots: [Shot] = []
    public var sparks: [Spark] = []
    public var drone: Drone?
    public var droneTimer = 1500
    public var reload = 0
    public var jumpReload = 0
    /// Passos até a nave voltar depois de destruída; zero quando está em campo.
    public var respawn = 0
    /// Passos em que nada atinge a nave.
    public var shield = 0
    public var lives: Int
    public var score = 0
    public var nextLifeScore = 5000
    public var wave = 0
    public var waveTimer = 0
    public var isOver = false
    public var random: SeededGenerator

    public var isShipPresent: Bool { respawn == 0 && !isOver }
    public var isThrusting: Bool { isShipPresent && (keys.thrust || mouse.thrust) }
}
