import ArcadeKit
import InvasionRules
import SuiteCore
import Testing

private typealias Rules = InvasionRules

private func newGame(_ difficulty: InvasionOptions.Difficulty = .normal) -> InvasionState {
    Rules.newGame(options: InvasionOptions(difficulty: difficulty), seed: 1)
}

private func run(_ state: inout InvasionState, _ ticks: Int) {
    for _ in 0..<ticks { Rules.tick(&state) }
}

@Suite struct InvasionTests {
    @Test func seedIsStableForever() {
        var state = Rules.newGame(options: InvasionOptions(), seed: 7)
        run(&state, 90)
        #expect(state.seeds.count == 1 && state.dropTimer == 72)
        #expect(state.seeds.allSatisfy { ($0 - Vector(11.45, 10.7)).length < 1e-9 })
    }

    @Test func startsWithAFullFormationAndFourBarriers() {
        let state = newGame()
        #expect(state.bugs.count == 45 && state.wave == 1 && state.lives == 3)
        #expect(state.barriers.count == 4 * 12)
        #expect(state.position(of: Bug(column: 8, row: 0)).x < InvasionState.width)
    }

    @Test func marchesTurnsAndComesDownAtTheEdge() {
        var state = newGame()
        let start = state.origin
        run(&state, 1)
        #expect(state.origin.x > start.x && state.origin.y == start.y)
        run(&state, 200)
        #expect(state.march == -1 && state.origin.y > start.y)
    }

    @Test func fewerBugsMarchFaster() {
        var state = newGame()
        let full = state.marchSpeed
        state.bugs = Array(state.bugs.prefix(1))
        #expect(state.marchSpeed > full * 3)
    }

    @Test func shotsScoreByRowAndBreakBarriers() {
        for (row, points) in [(0, 30), (2, 20), (4, 10)] {
            var state = newGame()
            state.bugs = [Bug(column: 4, row: row), Bug(column: 0, row: 0)]
            state.barriers = []
            state.playerX = state.position(of: state.bugs[0]).x
            state.shots = [state.position(of: state.bugs[0]) + Vector(0, 1)]
            run(&state, 3)
            #expect(state.score == points && state.bugs.count == 1)
        }
        var state = newGame()
        state.playerX = state.barriers[5].x
        let count = state.barriers.count
        _ = Rules.apply(.keyFire(true), to: &state)
        run(&state, 8)
        #expect(state.barriers.count == count - 1 && state.bugs.count == 45)
    }

    @Test func firingHasAReloadAndALimit() {
        var state = newGame()
        state.barriers = []
        state.playerX = 1
        _ = Rules.apply(.mouseFire(true), to: &state)
        run(&state, 1)
        #expect(state.shots.count == 1)
        for _ in 0..<100 {
            Rules.tick(&state)
            #expect(state.shots.count <= 2)
        }
    }

    @Test func aTapShorterThanATickStillFires() {
        var state = newGame()
        _ = Rules.apply(.mouseFire(true), to: &state)
        _ = Rules.apply(.mouseFire(false), to: &state)
        #expect(state.shots.count == 1)
    }

    @Test func seedsHurtOnceAndThenTheCannonIsSafe() {
        var state = newGame()
        state.seeds = [Vector(state.playerX, InvasionState.playerY - 0.3)]
        run(&state, 1)
        #expect(state.lives == 2 && state.shield > 0 && state.seeds.isEmpty)
        state.seeds = [Vector(state.playerX, InvasionState.playerY - 0.3)]
        run(&state, 1)
        #expect(state.lives == 2)
    }

    @Test func theGameEndsWithoutLivesOrWhenTheBugsLand() {
        var state = newGame()
        state.lives = 1
        state.seeds = [Vector(state.playerX, InvasionState.playerY - 0.3)]
        run(&state, 1)
        #expect(Rules.status(of: state) == .finished(.lost))

        var landed = newGame()
        landed.origin.y = InvasionState.playerY - 4 * InvasionState.rowSpacing - 1
        run(&landed, 1)
        #expect(Rules.status(of: landed) == .finished(.lost))
    }

    @Test func aClearedWaveBringsTheNextOneLower() {
        var state = newGame()
        let height = state.origin.y
        state.bugs = []
        state.barriers = []
        run(&state, 90)
        #expect(state.wave == 2 && state.bugs.count == 45 && state.origin.y > height && !state.barriers.isEmpty)
    }

    @Test func theFireflyIsWorthMore() {
        var state = newGame()
        state.firefly = Firefly(x: 14, velocity: 0)
        state.bugs = [Bug(column: 0, row: 4)]
        state.shots = [Vector(14, InvasionState.fireflyY + 1)]
        run(&state, 3)
        #expect(state.score == 150 && state.firefly == nil)
    }

    /// Um jogador que anda até o inseto mais baixo, atira sempre e desvia limpa a primeira onda.
    @Test func aSimpleBotClearsTheFirstWave() {
        var state = newGame(.easy)
        _ = Rules.apply(.mouseFire(true), to: &state)
        for _ in 0..<60 * 600 where state.wave < 2 && !state.isOver {
            let lowest = state.bugs.max { state.position(of: $0).y < state.position(of: $1).y }
            var goal = lowest.map { state.position(of: $0).x + state.march * state.marchSpeed * 30 } ?? 14
            if let seed = state.seeds.first(where: { $0.y > 17 && abs($0.x - state.playerX) < 1.3 }) {
                goal = state.playerX + (seed.x > state.playerX ? -3 : 3)
            }
            _ = Rules.apply(.aim(goal), to: &state)
            Rules.tick(&state)
        }
        #expect(state.wave == 2, "restaram \(state.bugs.count) insetos, vidas \(state.lives)")
    }

    @Test(arguments: [UInt64(1), 2, 3, 4, 5, 6])
    func sameInputsSameGame(seed: UInt64) throws {
        try checkRealtime(Rules.self, options: InvasionOptions(difficulty: .hard), seed: seed, ticks: 4_000,
                          input: { _, random in
            guard random.chance(1, in: 12) else { return nil }
            switch random.int(below: 4) {
            case 0: return .push(random.int(below: 3) - 1)
            case 1: return .aim(Double(random.int(below: 28)))
            case 2: return .keyFire(random.chance(2, in: 3))
            default: return .mouseFire(random.chance(1, in: 2))
            }
        }, invariant: { state in
            #expect(state.playerX >= 0 && state.playerX <= InvasionState.width)
            #expect(state.bugs.count <= 45 && state.lives >= 0 && state.shots.count <= 2)
        })
    }
}
