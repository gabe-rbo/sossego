import ArcadeKit
import BricksRules
import SuiteCore
import Testing

private typealias Rules = BricksRules

/// Uma partida com a bola em jogo, no lugar e na direção que o teste quiser, e só os tijolos dados.
private func playing(_ position: Vector, _ direction: Vector, bricks: [Brick] = [Brick(column: 0, row: 0, hits: 1)])
    -> BricksState
{
    var state = Rules.newGame(options: BricksOptions(), seed: 1)
    state.serveTimer = 0
    state.bricks = bricks
    state.balls = [Ball(position: position, direction: direction)]
    return state
}

private func run(_ state: inout BricksState, _ ticks: Int) {
    for _ in 0..<ticks { Rules.tick(&state) }
}

/// Um jogador que segue a bola mais baixa, errando um pouco o centro para variar o ângulo.
private func play(_ state: inout BricksState, until done: (BricksState) -> Bool, limit: Int) -> Int {
    var random = SeededGenerator(seed: 99)
    var offset = 0.0
    for tick in 0..<limit {
        if done(state) { return tick }
        if tick % 45 == 0 { offset = Double(random.int(below: 1001) - 500) / 1000 * state.paddleWidth * 0.8 }
        if let ball = state.balls.max(by: { $0.position.y < $1.position.y }) {
            _ = Rules.apply(.aim(ball.position.x + offset), to: &state)
        }
        Rules.tick(&state)
    }
    return limit
}

@Suite struct BricksTests {
    @Test func seedIsStableForever() {
        var state = Rules.newGame(options: BricksOptions(), seed: 7)
        _ = Rules.apply(.launch, to: &state)
        #expect(abs(state.balls[0].direction.x - 0.526) < 1e-9)
        #expect(abs(state.balls[0].direction.y + 0.8504845677612263) < 1e-9)
    }

    @Test func patternsAreFourteenWideAndBreakable() {
        for level in BrickLevels.patterns.indices {
            #expect(BrickLevels.patterns[level].allSatisfy { $0.count == 14 }, "fase \(level + 1)")
            let wall = Rules.wall(level: level)
            #expect(wall.contains { $0.hits != nil })
            #expect(wall.allSatisfy { $0.center.y < 8 }, "o muro fica longe da raquete")
        }
    }

    @Test func waitsOnThePaddleThenLeavesByItself() {
        var state = Rules.newGame(options: BricksOptions(), seed: 4)
        _ = Rules.apply(.aim(3), to: &state)
        run(&state, 30)
        #expect(state.isServing && state.balls[0].position.x == state.paddleX && state.paddleX == 3)
        run(&state, 220)
        #expect(!state.isServing && state.balls[0].direction.y < 0)
    }

    @Test func launchNeverGoesStraightUp() {
        for seed in UInt64(0)..<200 {
            var state = Rules.newGame(options: BricksOptions(), seed: seed)
            let launched = Rules.apply(.launch, to: &state)
            let direction = state.balls[0].direction
            #expect(launched && abs(direction.x) >= 0.25 && direction.y <= -0.75)
        }
    }

    @Test func keysPushAndThePaddleStaysInside() {
        var state = Rules.newGame(options: BricksOptions(), seed: 1)
        let pushed = Rules.apply(.push(-1), to: &state)
        run(&state, 200)
        #expect(pushed && state.paddleX == state.paddleWidth / 2)
        _ = Rules.apply(.push(0), to: &state)
        let x = state.paddleX
        run(&state, 5)
        #expect(state.paddleX == x)
        let rejected = Rules.apply(.push(7), to: &state)
        let notANumber = Rules.apply(.aim(.nan), to: &state)
        #expect(!rejected && !notANumber)
    }

    @Test func theSpotOnThePaddleSetsTheAngle() {
        for (offset, sign) in [(-1.0, -1.0), (1.0, 1.0)] {
            var state = playing(Vector(7 + offset, 10.8), Vector(0, 1))
            run(&state, 3)
            let direction = state.balls[0].direction
            #expect(direction.y < 0 && direction.x * sign > 0.5)
        }
    }

    @Test func bricksTakeTheirHitsAndSteelStays() {
        for hits in [1, 2, 3, nil] {
            var state = playing(
                Vector(5.5, 4), Vector(0, -1),
                bricks: [Brick(column: 5, row: 0, hits: hits), Brick(column: 0, row: 0, hits: 1)])
            run(&state, 30)
            let struck = state.bricks.first { $0.column == 5 }
            #expect(state.balls[0].direction.y > 0, "a bola volta")
            if let hits {
                #expect(struck?.hits == (hits == 1 ? nil : hits - 1) && state.score == 10)
            } else {
                #expect(struck != nil && state.score == 0)
            }
        }
    }

    @Test func clearingTheWallAdvancesAndTheLastWallWins() {
        var state = playing(Vector(0.5, 3), Vector(0, -1))
        run(&state, 20)
        #expect(state.level == 1 && state.isServing && state.score == 110)

        var last = playing(Vector(0.5, 3), Vector(0, -1))
        last.level = BrickLevels.patterns.count - 1
        var endless = last
        endless.endless = true
        run(&last, 20)
        run(&endless, 20)
        #expect(Rules.status(of: last) == .finished(.solved))
        #expect(endless.end == nil && endless.level == BrickLevels.patterns.count && !endless.bricks.isEmpty)
    }

    @Test func missingCostsALifeAndTheLastOneEndsTheGame() {
        var state = playing(Vector(12, 10.8), Vector(0, 1))
        _ = Rules.apply(.aim(1), to: &state)
        state.paddleX = 2
        run(&state, 30)
        #expect(state.lives == 2 && state.isServing)
        state.lives = 1
        state.serveTimer = 0
        state.balls = [Ball(position: Vector(12, 11), direction: Vector(0, 1))]
        run(&state, 30)
        #expect(Rules.status(of: state) == .finished(.lost))
    }

    @Test func capsulesDoWhatTheySay() {
        for kind in Capsule.Kind.allCases {
            var state = playing(Vector(7, 8), Vector(0.6, -0.8))
            state.capsules = [Capsule(position: Vector(7, 10.9), kind: kind)]
            let width = state.paddleWidth
            let speed = state.speed
            run(&state, 1)
            #expect(state.capsules.isEmpty)
            switch kind {
            case .wide: #expect(state.paddleWidth > width)
            case .triple: #expect(state.balls.count == 3)
            case .slow: #expect(state.speed < speed)
            case .life: #expect(state.lives == 4)
            }
        }
    }

    /// Nenhuma fase prende a bola para sempre: um jogador que só a segue limpa todas.
    @Test(arguments: BrickLevels.patterns.indices)
    func everyWallCanBeCleared(level: Int) {
        var state = Rules.newGame(options: BricksOptions(difficulty: .easy, endless: true), seed: UInt64(level))
        state.level = level
        state.bricks = Rules.wall(level: level)
        state.lives = 1_000
        let ticks = play(&state, until: { $0.level > level }, limit: 60 * 60 * 20)
        #expect(state.level > level, "fase \(level + 1): sobraram \(state.breakableLeft) após \(ticks) passos")
    }

    @Test(arguments: [UInt64(1), 2, 3, 4, 5, 6])
    func sameInputsSameGame(seed: UInt64) throws {
        try checkRealtime(Rules.self, options: BricksOptions(difficulty: .hard), seed: seed, ticks: 3_000,
                          input: { state, random in
            if random.chance(1, in: 30) { return .launch }
            if random.chance(1, in: 20) { return .push(random.int(below: 3) - 1) }
            guard random.chance(9, in: 10), let ball = state.balls.first else { return nil }
            return .aim(ball.position.x)
        }, invariant: { state in
            #expect(state.balls.allSatisfy { $0.position.x >= 0 && $0.position.x <= BricksState.width
                && $0.position.y >= 0 && abs($0.direction.length - 1) < 1e-6 && abs($0.direction.y) >= 0.49 })
            #expect(state.paddleX >= 0 && state.paddleX <= BricksState.width)
        })
    }
}
