import ArcadeKit
import SuiteCore

public struct InvasionOptions: Codable, Hashable, Sendable {
    public enum Difficulty: String, CaseIterable, Codable, Sendable {
        case easy, normal, hard

        public var name: String {
            switch self {
            case .easy: "Fácil"
            case .normal: "Normal"
            case .hard: "Difícil"
            }
        }

        var lives: Int {
            switch self {
            case .easy: 5
            case .normal: 3
            case .hard: 2
            }
        }

        /// Passos entre duas sementes, em média, na primeira onda.
        var dropInterval: Int {
            switch self {
            case .easy: 90
            case .normal: 60
            case .hard: 38
            }
        }

        var seedSpeed: Double {
            switch self {
            case .easy: 0.11
            case .normal: 0.15
            case .hard: 0.19
            }
        }

        var marchSpeed: Double {
            switch self {
            case .easy: 0.018
            case .normal: 0.025
            case .hard: 0.033
            }
        }

        var maxShots: Int { self == .easy ? 3 : 2 }
    }

    public var difficulty: Difficulty

    public init(difficulty: Difficulty = .normal) { self.difficulty = difficulty }

    public var recordMode: String { difficulty.rawValue }
}

/// Um inseto da fileira, identificado pelo lugar na formação.
public struct Bug: Codable, Equatable, Sendable {
    public var column: Int
    public var row: Int

    public init(column: Int, row: Int) {
        self.column = column
        self.row = row
    }
}

/// O vaga-lume que cruza o alto e vale mais.
public struct Firefly: Codable, Equatable, Sendable {
    public var x: Double
    public var velocity: Double

    public init(x: Double, velocity: Double) {
        self.x = x
        self.velocity = velocity
    }
}

public struct InvasionState: Codable, Equatable, Sendable {
    public static let width = 28.0
    public static let height = 24.0
    public static let columns = 9
    public static let rows = 5
    public static let columnSpacing = 2.4
    public static let rowSpacing = 1.7
    public static let bugWidth = 1.6
    public static let bugHeight = 1.1
    public static let playerY = 22.4
    public static let playerHalfWidth = 0.95
    public static let cellSize = 0.6
    public static let fireflyY = 1.5

    public var difficulty: InvasionOptions.Difficulty
    public var bugs: [Bug] = []
    /// Centro do inseto da coluna 0 e linha 0.
    public var origin = Vector.zero
    /// 1 para a direita, -1 para a esquerda.
    public var march = 1.0
    public var playerX = width / 2
    public var push = 0
    public var target: Double?
    public var keyFire = false
    public var mouseFire = false
    public var reload = 0
    public var shots: [Vector] = []
    public var seeds: [Vector] = []
    public var dropTimer = 90
    /// Centros dos blocos de barreira que restam.
    public var barriers: [Vector] = []
    public var firefly: Firefly?
    public var fireflyTimer = 900
    public var lives: Int
    /// Passos em que nada atinge o canhão, depois de perder uma vida.
    public var shield = 0
    public var score = 0
    public var wave = 0
    public var waveTimer = 0
    public var isOver = false
    public var random: SeededGenerator

    public func position(of bug: Bug) -> Vector {
        Vector(origin.x + Double(bug.column) * Self.columnSpacing, origin.y + Double(bug.row) * Self.rowSpacing)
    }

    /// Casas por passo da formação: quanto menos insetos, mais depressa.
    public var marchSpeed: Double {
        let gone = 1 - Double(bugs.count) / Double(Self.columns * Self.rows)
        let faster = 1 + 2.6 * gone * gone + 0.12 * Double(min(max(wave - 1, 0), 8))
        // O último inseto corre.
        return difficulty.marchSpeed * faster * (bugs.count == 1 ? 1.6 : 1)
    }
}

public enum InvasionRules: RealtimeRules {
    public typealias Options = InvasionOptions
    public typealias State = InvasionState

    public enum Input: Codable, Equatable, Sendable {
        /// Teclas seguradas: -1 para a esquerda, 1 para a direita, 0 parado.
        case push(Int)
        case aim(Double)
        case keyFire(Bool)
        case mouseFire(Bool)
    }

    public static let rulesVersion = 1
    public static let defaultOptions = InvasionOptions()

    static let playerSpeed = 0.26
    static let shotSpeed = 0.55
    static let reloadTicks = 18
    static let drop = 0.6
    static let shieldTicks = 120
    static let waveDelay = 90

    public static func newGame(options: InvasionOptions, seed: UInt64) -> InvasionState {
        var state = InvasionState(
            difficulty: options.difficulty, lives: options.difficulty.lives, random: SeededGenerator(seed: seed))
        startWave(&state)
        return state
    }

    public static func apply(_ input: Input, to state: inout InvasionState) -> Bool {
        guard !state.isOver else { return false }
        switch input {
        case .push(let direction):
            guard (-1...1).contains(direction), direction != state.push else { return false }
            state.push = direction
            state.target = nil
        case .aim(let x):
            guard x.isFinite else { return false }
            state.target = min(max(x, 0), InvasionState.width)
        case .keyFire(let isHeld):
            guard isHeld != state.keyFire else { return false }
            state.keyFire = isHeld
            // Atira já: um toque pode começar e terminar entre dois passos.
            if isHeld { shoot(&state) }
        case .mouseFire(let isHeld):
            guard isHeld != state.mouseFire else { return false }
            state.mouseFire = isHeld
            if isHeld { shoot(&state) }
        }
        return true
    }

    public static func status(of state: InvasionState) -> GameStatus {
        state.isOver ? .finished(.lost) : .playing
    }

    public static func tick(_ state: inout InvasionState) {
        guard !state.isOver else { return }
        state.reload = max(0, state.reload - 1)
        state.shield = max(0, state.shield - 1)
        movePlayer(&state)
        march(&state)
        moveShots(&state)
        dropSeeds(&state)
        moveSeeds(&state)
        moveFirefly(&state)
        trample(&state)
        if state.bugs.isEmpty, !state.isOver {
            state.waveTimer += 1
            if state.waveTimer >= waveDelay { startWave(&state) }
        }
    }

    private static func startWave(_ state: inout InvasionState) {
        state.wave += 1
        state.waveTimer = 0
        state.bugs = (0..<InvasionState.rows).flatMap { row in
            (0..<InvasionState.columns).map { Bug(column: $0, row: row) }
        }
        let span = Double(InvasionState.columns - 1) * InvasionState.columnSpacing
        // Cada onda começa um pouco mais baixa, até a sexta.
        state.origin = Vector((InvasionState.width - span) / 2, 3.2 + 0.7 * Double(min(state.wave - 1, 5)))
        state.march = 1
        state.shots = []
        state.seeds = []
        state.dropTimer = 90
        state.barriers = barriers()
    }

    /// Quatro arcos de blocos, refeitos a cada onda.
    public static func barriers() -> [Vector] {
        let shape = [".###.", "#####", "##.##"]
        return (0..<4).flatMap { index in
            let left = 3.5 + Double(index) * 6
            return shape.enumerated().flatMap { row, line in
                line.enumerated().compactMap { column, symbol in
                    symbol == "#"
                        ? Vector(left + (Double(column) + 0.5) * InvasionState.cellSize,
                                 19.4 + (Double(row) + 0.5) * InvasionState.cellSize)
                        : nil
                }
            }
        }
    }

    private static func movePlayer(_ state: inout InvasionState) {
        if state.push != 0 {
            state.playerX += Double(state.push) * playerSpeed
        } else if let target = state.target {
            state.playerX += min(max(target - state.playerX, -playerSpeed), playerSpeed)
        }
        let half = InvasionState.playerHalfWidth
        state.playerX = min(max(state.playerX, half), InvasionState.width - half)
        if state.keyFire || state.mouseFire { shoot(&state) }
    }

    private static func shoot(_ state: inout InvasionState) {
        guard state.reload == 0, state.shots.count < state.difficulty.maxShots else { return }
        state.shots.append(Vector(state.playerX, InvasionState.playerY - 0.8))
        state.reload = reloadTicks
    }

    private static func march(_ state: inout InvasionState) {
        guard !state.bugs.isEmpty else { return }
        state.origin.x += state.march * state.marchSpeed
        let columns = state.bugs.map(\.column)
        let edge = InvasionState.bugWidth / 2 + 0.3
        let left = state.origin.x + Double(columns.min()!) * InvasionState.columnSpacing - edge
        let right = state.origin.x + Double(columns.max()!) * InvasionState.columnSpacing + edge
        if (state.march > 0 && right >= InvasionState.width) || (state.march < 0 && left <= 0) {
            state.march = -state.march
            state.origin.y += drop
        }
    }

    private static func isInside(_ point: Vector, center: Vector, halfWidth: Double, halfHeight: Double) -> Bool {
        abs(point.x - center.x) <= halfWidth && abs(point.y - center.y) <= halfHeight
    }

    /// Tira o bloco atingido por um projétil e diz se havia um.
    private static func chip(_ point: Vector, _ state: inout InvasionState) -> Bool {
        let half = InvasionState.cellSize / 2 + 0.05
        guard let index = state.barriers.firstIndex(where: {
            isInside(point, center: $0, halfWidth: half, halfHeight: half)
        }) else { return false }
        state.barriers.remove(at: index)
        return true
    }

    private static func moveShots(_ state: inout InvasionState) {
        var index = 0
        while index < state.shots.count {
            var shot = state.shots[index]
            var isSpent = false
            // Em dois meios passos, para não saltar um bloco.
            for _ in 0..<2 where !isSpent {
                shot.y -= shotSpeed / 2
                isSpent = hit(shot, &state) || chip(shot, &state)
            }
            if isSpent || shot.y < 0 {
                state.shots.remove(at: index)
            } else {
                state.shots[index] = shot
                index += 1
            }
        }
    }

    private static func hit(_ shot: Vector, _ state: inout InvasionState) -> Bool {
        if let index = state.bugs.firstIndex(where: {
            isInside(shot, center: state.position(of: $0),
                     halfWidth: InvasionState.bugWidth / 2, halfHeight: InvasionState.bugHeight / 2)
        }) {
            state.score += [30, 20, 20, 10, 10][state.bugs[index].row]
            state.bugs.remove(at: index)
            return true
        }
        if let firefly = state.firefly,
           isInside(shot, center: Vector(firefly.x, InvasionState.fireflyY), halfWidth: 1, halfHeight: 0.6) {
            state.score += 150
            state.firefly = nil
            return true
        }
        // Um tiro também derruba uma semente.
        if let index = state.seeds.firstIndex(where: {
            isInside(shot, center: $0, halfWidth: 0.35, halfHeight: 0.5)
        }) {
            state.seeds.remove(at: index)
            return true
        }
        return false
    }

    private static func dropSeeds(_ state: inout InvasionState) {
        guard !state.bugs.isEmpty else { return }
        state.dropTimer -= 1
        guard state.dropTimer <= 0 else { return }
        let base = max(16, state.difficulty.dropInterval - 4 * (state.wave - 1))
        state.dropTimer = base / 2 + state.random.int(below: base)
        guard state.seeds.count < 3 + min(state.wave, 4) else { return }
        // Solta o inseto mais baixo de uma coluna sorteada.
        let columns = (0..<InvasionState.columns).filter { column in state.bugs.contains { $0.column == column } }
        guard let column = state.random.element(of: columns),
              let lowest = state.bugs.filter({ $0.column == column }).max(by: { $0.row < $1.row })
        else { return }
        var point = state.position(of: lowest)
        point.y += InvasionState.bugHeight / 2
        state.seeds.append(point)
    }

    private static func moveSeeds(_ state: inout InvasionState) {
        var index = 0
        while index < state.seeds.count {
            var seed = state.seeds[index]
            seed.y += state.difficulty.seedSpeed
            var isSpent = chip(seed, &state) || seed.y > InvasionState.height
            if !isSpent, state.shield == 0,
               isInside(seed, center: Vector(state.playerX, InvasionState.playerY),
                        halfWidth: InvasionState.playerHalfWidth, halfHeight: 0.5) {
                loseLife(&state)
                return
            }
            if isSpent {
                state.seeds.remove(at: index)
            } else {
                state.seeds[index] = seed
                index += 1
            }
            isSpent = false
        }
    }

    private static func loseLife(_ state: inout InvasionState) {
        state.lives -= 1
        state.seeds = []
        if state.lives <= 0 {
            state.lives = 0
            state.isOver = true
        } else {
            state.shield = shieldTicks
        }
    }

    private static func moveFirefly(_ state: inout InvasionState) {
        if var firefly = state.firefly {
            firefly.x += firefly.velocity
            state.firefly = firefly.x < -2 || firefly.x > InvasionState.width + 2 ? nil : firefly
            return
        }
        state.fireflyTimer -= 1
        guard state.fireflyTimer <= 0 else { return }
        state.fireflyTimer = 900 + state.random.int(below: 600)
        let fromLeft = state.random.chance(1, in: 2)
        state.firefly = Firefly(x: fromLeft ? -1 : InvasionState.width + 1, velocity: fromLeft ? 0.09 : -0.09)
    }

    /// Os insetos esmagam as barreiras que tocam, e a partida acaba se chegarem ao canhão.
    private static func trample(_ state: inout InvasionState) {
        guard let lowestRow = state.bugs.map(\.row).max() else { return }
        let bottom = state.origin.y + Double(lowestRow) * InvasionState.rowSpacing + InvasionState.bugHeight / 2
        if bottom >= InvasionState.playerY - 0.6 {
            state.isOver = true
            return
        }
        guard bottom >= 19.4 else { return }
        let positions = state.bugs.map(state.position(of:))
        state.barriers.removeAll { cell in
            positions.contains {
                isInside(cell, center: $0,
                         halfWidth: InvasionState.bugWidth / 2, halfHeight: InvasionState.bugHeight / 2)
            }
        }
    }
}
