import ArcadeKit
import SuiteCore

public struct BricksOptions: Codable, Hashable, Sendable {
    public enum Difficulty: String, CaseIterable, Codable, Sendable {
        case easy, normal, hard

        public var name: String {
            switch self {
            case .easy: "Fácil"
            case .normal: "Normal"
            case .hard: "Difícil"
            }
        }

        /// Casas por passo na primeira fase.
        var speed: Double {
            switch self {
            case .easy: 0.11
            case .normal: 0.14
            case .hard: 0.175
            }
        }

        var paddleWidth: Double {
            switch self {
            case .easy: 2.9
            case .normal: 2.3
            case .hard: 1.8
            }
        }

        var lives: Int {
            switch self {
            case .easy: 5
            case .normal: 3
            case .hard: 2
            }
        }
    }

    public var difficulty: Difficulty
    /// Depois da última fase o muro volta à primeira, mais depressa.
    public var endless: Bool

    public init(difficulty: Difficulty = .normal, endless: Bool = false) {
        self.difficulty = difficulty
        self.endless = endless
    }

    public var recordMode: String { "\(difficulty.rawValue)-\(endless)" }
}

public struct Brick: Codable, Equatable, Sendable {
    public var column: Int
    public var row: Int
    /// Golpes que ainda aguenta; `nil` não quebra.
    public var hits: Int?

    public init(column: Int, row: Int, hits: Int?) {
        self.column = column
        self.row = row
        self.hits = hits
    }

    public var center: Vector {
        Vector(Double(column) + 0.5, BricksState.wallTop + (Double(row) + 0.5) * BricksState.brickHeight)
    }
}

public struct Ball: Codable, Equatable, Sendable {
    public var position: Vector
    /// Direção de comprimento 1; a velocidade vem da fase.
    public var direction: Vector

    public init(position: Vector, direction: Vector) {
        self.position = position
        self.direction = direction
    }
}

public struct Capsule: Codable, Equatable, Sendable {
    public enum Kind: String, CaseIterable, Codable, Sendable { case wide, triple, slow, life }

    public var position: Vector
    public var kind: Kind

    public init(position: Vector, kind: Kind) {
        self.position = position
        self.kind = kind
    }
}

public struct BricksState: Codable, Equatable, Sendable {
    public static let width = 14.0
    public static let height = 12.0
    public static let wallTop = 1.2
    public static let brickHeight = 0.6
    public static let ballRadius = 0.18
    public static let paddleTop = 11.1
    public static let paddleHeight = 0.34

    public enum End: String, Codable, Sendable { case won, lost }

    public var difficulty: BricksOptions.Difficulty
    public var endless: Bool
    /// Fase atual, começando em zero; no modo sem fim continua subindo.
    public var level = 0
    public var bricks: [Brick] = []
    public var balls: [Ball] = []
    public var capsules: [Capsule] = []
    public var paddleX = width / 2
    /// Tecla segurada: -1, 0 ou 1.
    public var push = 0
    /// Para onde o mouse pede que a raquete vá.
    public var target: Double?
    public var lives: Int
    public var score = 0
    /// Passos até a bola sair sozinha; zero quando ela já está em jogo.
    public var serveTimer = 0
    public var wideTicks = 0
    public var slowTicks = 0
    /// Passos sem tocar na raquete nem quebrar nada, para desfazer um vaivém sem fim.
    public var idleTicks = 0
    public var end: End?
    public var random: SeededGenerator

    public var paddleWidth: Double { difficulty.paddleWidth * (wideTicks > 0 ? 1.55 : 1) }
    public var isServing: Bool { serveTimer > 0 }

    public var speed: Double {
        let faster = 1 + 0.05 * Double(min(level, 12))
        return difficulty.speed * faster * (slowTicks > 0 ? 0.7 : 1)
    }

    public var breakableLeft: Int { bricks.count { $0.hits != nil } }
}

public enum BricksRules: RealtimeRules {
    public typealias Options = BricksOptions
    public typealias State = BricksState

    public enum Input: Codable, Equatable, Sendable {
        /// Teclas seguradas: -1 para a esquerda, 1 para a direita, 0 parada.
        case push(Int)
        /// O ponteiro está nesta coluna do campo.
        case aim(Double)
        case launch
    }

    public static let rulesVersion = 1
    public static let defaultOptions = BricksOptions()

    static let serveTicks = 240
    static let keyStep = 0.24
    static let pointerStep = 0.6
    static let capsuleFall = 0.06
    static let maxBalls = 9
    /// Ângulo máximo em relação à vertical na saída da raquete: 60 graus.
    static let maxSlant = 0.866

    public static func newGame(options: BricksOptions, seed: UInt64) -> BricksState {
        var state = BricksState(
            difficulty: options.difficulty, endless: options.endless, lives: options.difficulty.lives,
            random: SeededGenerator(seed: seed))
        state.bricks = wall(level: 0)
        serve(&state)
        return state
    }

    public static func wall(level: Int) -> [Brick] {
        let pattern = BrickLevels.patterns[level % BrickLevels.patterns.count]
        return pattern.enumerated().flatMap { row, line in
            line.enumerated().compactMap { column, symbol in
                switch symbol {
                case "#": Brick(column: column, row: row, hits: nil)
                case "1", "2", "3": Brick(column: column, row: row, hits: symbol.wholeNumberValue)
                default: nil
                }
            }
        }
    }

    public static func apply(_ input: Input, to state: inout BricksState) -> Bool {
        guard state.end == nil else { return false }
        switch input {
        case .push(let direction):
            guard (-1...1).contains(direction), direction != state.push else { return false }
            state.push = direction
            state.target = nil
        case .aim(let x):
            guard x.isFinite else { return false }
            state.target = min(max(x, 0), BricksState.width)
        case .launch:
            guard state.isServing else { return false }
            launch(&state)
        }
        return true
    }

    public static func tick(_ state: inout BricksState) {
        guard state.end == nil else { return }
        state.wideTicks = max(0, state.wideTicks - 1)
        state.slowTicks = max(0, state.slowTicks - 1)
        movePaddle(&state)
        if state.serveTimer > 0 {
            for index in state.balls.indices { state.balls[index].position = restingSpot(state) }
            state.serveTimer -= 1
            if state.serveTimer == 0 { launch(&state) }
            return
        }
        state.idleTicks += 1
        moveBalls(&state)
        moveCapsules(&state)

        if state.breakableLeft == 0 {
            advanceLevel(&state)
        } else if state.balls.isEmpty {
            state.lives -= 1
            if state.lives == 0 {
                state.end = .lost
            } else {
                state.capsules = []
                state.wideTicks = 0
                state.slowTicks = 0
                serve(&state)
            }
        }
    }

    public static func status(of state: BricksState) -> GameStatus {
        switch state.end {
        case .won: .finished(.solved)
        case .lost: .finished(.lost)
        case nil: .playing
        }
    }

    // MARK: Movimento

    private static func movePaddle(_ state: inout BricksState) {
        let half = state.paddleWidth / 2
        if state.push != 0 {
            state.paddleX += Double(state.push) * keyStep
        } else if let target = state.target {
            state.paddleX += min(max(target - state.paddleX, -pointerStep), pointerStep)
        }
        state.paddleX = min(max(state.paddleX, half), BricksState.width - half)
    }

    private static func restingSpot(_ state: BricksState) -> Vector {
        Vector(state.paddleX, BricksState.paddleTop - BricksState.ballRadius)
    }

    private static func serve(_ state: inout BricksState) {
        state.balls = [Ball(position: restingSpot(state), direction: Vector(0, -1))]
        state.serveTimer = serveTicks
        state.idleTicks = 0
    }

    private static func launch(_ state: inout BricksState) {
        // Entre 15 e 40 graus, para um lado ou outro: nunca reto para cima.
        let slant = 0.26 + Double(state.random.int(below: 1000)) / 1000 * 0.38
        let side = state.random.chance(1, in: 2) ? 1.0 : -1.0
        let direction = Vector(side * slant, -(1 - slant * slant).squareRoot())
        for index in state.balls.indices { state.balls[index].direction = direction }
        state.serveTimer = 0
    }

    private static func moveBalls(_ state: inout BricksState) {
        let speed = state.speed
        // Passos curtos: a bola nunca salta por cima de um tijolo.
        let steps = max(1, Int((speed / 0.07).rounded(.up)))
        var index = 0
        while index < state.balls.count {
            var ball = state.balls[index]
            var isLost = false
            for _ in 0..<steps {
                ball.position += ball.direction * (speed / Double(steps))
                bounceOffWalls(&ball)
                bounceOffPaddle(&ball, &state)
                bounceOffBricks(&ball, &state)
                if ball.position.y - BricksState.ballRadius > BricksState.height {
                    isLost = true
                    break
                }
            }
            if isLost {
                state.balls.remove(at: index)
            } else {
                state.balls[index] = ball
                index += 1
            }
        }
        // Um vaivém entre blocos que não quebram muda um pouco de ângulo depois de 8 segundos.
        if state.idleTicks > 480, !state.balls.isEmpty {
            state.idleTicks = 0
            for index in state.balls.indices {
                let old = state.balls[index].direction
                let x = min(max(old.x + (state.random.chance(1, in: 2) ? 0.2 : -0.2), -maxSlant), maxSlant)
                state.balls[index].direction = Vector(x, (old.y < 0 ? -1 : 1) * (1 - x * x).squareRoot())
            }
        }
    }

    private static func bounceOffWalls(_ ball: inout Ball) {
        let radius = BricksState.ballRadius
        if ball.position.x < radius {
            ball.position.x = radius
            ball.direction.x = abs(ball.direction.x)
        } else if ball.position.x > BricksState.width - radius {
            ball.position.x = BricksState.width - radius
            ball.direction.x = -abs(ball.direction.x)
        }
        if ball.position.y < radius {
            ball.position.y = radius
            ball.direction.y = abs(ball.direction.y)
        }
    }

    private static func bounceOffPaddle(_ ball: inout Ball, _ state: inout BricksState) {
        let radius = BricksState.ballRadius
        let bottom = ball.position.y + radius
        guard ball.direction.y > 0, bottom >= BricksState.paddleTop,
              bottom <= BricksState.paddleTop + BricksState.paddleHeight,
              abs(ball.position.x - state.paddleX) <= state.paddleWidth / 2 + radius
        else { return }
        // Onde a bola bate decide o ângulo de saída.
        let offset = min(max((ball.position.x - state.paddleX) / (state.paddleWidth / 2), -1), 1)
        let x = offset * maxSlant
        ball.direction = Vector(x, -(1 - x * x).squareRoot())
        ball.position.y = BricksState.paddleTop - radius
        state.idleTicks = 0
    }

    private static func bounceOffBricks(_ ball: inout Ball, _ state: inout BricksState) {
        let radius = BricksState.ballRadius
        let (halfWidth, halfHeight) = (0.5, BricksState.brickHeight / 2)
        for index in state.bricks.indices {
            let center = state.bricks[index].center
            let dx = ball.position.x - center.x
            let dy = ball.position.y - center.y
            let nearestX = min(max(dx, -halfWidth), halfWidth)
            let nearestY = min(max(dy, -halfHeight), halfHeight)
            guard Vector(dx - nearestX, dy - nearestY).length < radius else { continue }
            // Devolve pelo lado em que a bola entrou menos.
            if halfWidth + radius - abs(dx) < halfHeight + radius - abs(dy) {
                ball.direction.x = dx < 0 ? -abs(ball.direction.x) : abs(ball.direction.x)
                ball.position.x = center.x + (dx < 0 ? -1 : 1) * (halfWidth + radius)
            } else {
                ball.direction.y = dy < 0 ? -abs(ball.direction.y) : abs(ball.direction.y)
                ball.position.y = center.y + (dy < 0 ? -1 : 1) * (halfHeight + radius)
            }
            strike(index, &state)
            return
        }
    }

    private static func strike(_ index: Int, _ state: inout BricksState) {
        guard let hits = state.bricks[index].hits else { return }
        state.score += 10
        state.idleTicks = 0
        if hits > 1 {
            state.bricks[index].hits = hits - 1
            return
        }
        let brick = state.bricks.remove(at: index)
        guard state.random.chance(1, in: 7) else { return }
        // Vida extra é o prêmio mais raro.
        let kind: Capsule.Kind = switch state.random.int(below: 10) {
        case 0: .life
        case 1...3: .wide
        case 4...6: .triple
        default: .slow
        }
        state.capsules.append(Capsule(position: brick.center, kind: kind))
    }

    private static func moveCapsules(_ state: inout BricksState) {
        var index = 0
        while index < state.capsules.count {
            state.capsules[index].position.y += capsuleFall
            let capsule = state.capsules[index]
            let isCaught = capsule.position.y >= BricksState.paddleTop - 0.2
                && capsule.position.y <= BricksState.paddleTop + BricksState.paddleHeight
                && abs(capsule.position.x - state.paddleX) <= state.paddleWidth / 2 + 0.4
            if isCaught { collect(capsule.kind, &state) }
            if isCaught || capsule.position.y > BricksState.height + 0.5 {
                state.capsules.remove(at: index)
            } else {
                index += 1
            }
        }
    }

    private static func collect(_ kind: Capsule.Kind, _ state: inout BricksState) {
        state.score += 25
        switch kind {
        case .wide: state.wideTicks = 900
        case .slow: state.slowTicks = 600
        case .life: state.lives += 1
        case .triple:
            for ball in state.balls {
                for turn in [-0.35, 0.35] where state.balls.count < maxBalls {
                    let x = min(max(ball.direction.x + turn, -maxSlant), maxSlant)
                    let direction = Vector(x, (ball.direction.y < 0 ? -1 : 1) * (1 - x * x).squareRoot())
                    state.balls.append(Ball(position: ball.position, direction: direction))
                }
            }
        }
    }

    private static func advanceLevel(_ state: inout BricksState) {
        state.score += 100
        if state.level + 1 >= BrickLevels.patterns.count, !state.endless {
            state.end = .won
            return
        }
        state.level += 1
        state.bricks = wall(level: state.level)
        state.capsules = []
        state.wideTicks = 0
        state.slowTicks = 0
        serve(&state)
    }
}
