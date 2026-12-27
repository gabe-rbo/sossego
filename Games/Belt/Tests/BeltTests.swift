import ArcadeKit
import BeltRules
import Foundation
import SuiteCore
import Testing

private typealias Rules = BeltRules

/// Uma partida sem pedras sorteadas, com a nave no centro e sem escudo.
private func empty(_ rocks: [Rock] = [Rock(position: Vector(1, 1), velocity: .zero, size: 1)]) -> BeltState {
    var state = Rules.newGame(options: BeltOptions(), seed: 1)
    state.rocks = rocks
    state.shield = 0
    return state
}

private func run(_ state: inout BeltState, _ ticks: Int) {
    for _ in 0..<ticks { Rules.tick(&state) }
}

@Suite struct BeltTests {
    @Test func seedIsStableForever() {
        let rocks = Rules.newGame(options: BeltOptions(), seed: 7).rocks
        #expect(rocks.map(\.shape) == [990, 151, 451, 133])
        #expect(rocks.map(\.position) == [Vector(0, 6.1), Vector(0, 1.3), Vector(0, 16.1), Vector(0, 5.6)])
    }

    @Test func wavesStartAwayFromTheShip() {
        for seed in UInt64(0)..<100 {
            let state = Rules.newGame(options: BeltOptions(), seed: seed)
            #expect(state.rocks.count == 4 && state.wave == 1)
            #expect(state.rocks.allSatisfy { Rules.offset(from: $0.position, to: state.ship.position).length >= 7 })
        }
    }

    @Test func theFieldWrapsAround() {
        #expect(Rules.wrapped(Vector(-1, 23)) == Vector(31, 1))
        #expect(Rules.offset(from: Vector(31, 1), to: Vector(1, 21)) == Vector(2, -2))
    }

    @Test func thrustPushesAndTheShipSlowsDown() {
        var state = empty()
        let applied = Rules.apply(.keys(ShipControls(thrust: true)), to: &state)
        run(&state, 30)
        #expect(applied && state.ship.velocity.y < -0.1 && abs(state.ship.velocity.x) < 1e-9)
        _ = Rules.apply(.keys(ShipControls()), to: &state)
        let speed = state.ship.velocity.length
        run(&state, 120)
        #expect(state.ship.velocity.length < speed / 2)
    }

    @Test func keysTurnAndTheMouseAims() {
        var state = empty()
        _ = Rules.apply(.keys(ShipControls(turn: 1)), to: &state)
        run(&state, 5)
        #expect(state.ship.angle > -.pi / 2)
        _ = Rules.apply(.keys(ShipControls()), to: &state)
        _ = Rules.apply(.aim(Vector(26, 11)), to: &state)
        run(&state, 60)
        #expect(abs(state.ship.angle) < 0.001)
        let bad = Rules.apply(.aim(Vector(.nan, 0)), to: &state)
        #expect(!bad)
    }

    @Test func shotsSplitRocksUntilTheyVanish() {
        var state = empty([Rock(position: Vector(16, 6), velocity: .zero, size: 3)])
        _ = Rules.apply(.mouse(thrust: false, fire: true), to: &state)
        run(&state, 12)
        #expect(state.score == 20 && state.rocks.map(\.size) == [2, 2])

        var small = empty([
            Rock(position: Vector(16, 6), velocity: .zero, size: 1),
            Rock(position: Vector(1, 1), velocity: .zero, size: 1),
        ])
        _ = Rules.apply(.keys(ShipControls(fire: true)), to: &small)
        run(&small, 12)
        #expect(small.score == 100 && small.rocks.count == 1)
    }

    @Test func holdingFireRespectsTheReloadAndTheLimit() {
        var state = empty()
        _ = Rules.apply(.keys(ShipControls(fire: true)), to: &state)
        run(&state, 1)
        #expect(state.shots.count == 1)
        for _ in 0..<300 {
            Rules.tick(&state)
            #expect(state.shots.count <= 6)
        }
    }

    @Test func aTapShorterThanATickStillFires() {
        var state = empty()
        _ = Rules.apply(.mouse(thrust: false, fire: true), to: &state)
        _ = Rules.apply(.mouse(thrust: false, fire: false), to: &state)
        #expect(state.shots.count == 1)
    }

    @Test func crashingCostsALifeAndTheShipReturnsWhenItIsSafe() {
        var state = empty([Rock(position: Vector(16, 11), velocity: .zero, size: 1),
                           Rock(position: Vector(19, 11), velocity: .zero, size: 3)])
        run(&state, 1)
        #expect(state.lives == 2 && !state.isShipPresent)
        run(&state, 300)
        #expect(!state.isShipPresent, "a pedra ainda está no centro")
        state.rocks = [Rock(position: Vector(1, 1), velocity: .zero, size: 1)]
        run(&state, 2)
        #expect(state.isShipPresent && state.shield > 0)
    }

    @Test func theShieldProtectsAndTheLastLifeEndsTheGame() {
        var state = empty([Rock(position: Vector(16, 11), velocity: .zero, size: 3)])
        state.shield = 10
        run(&state, 9)
        #expect(state.lives == 3)
        state.lives = 1
        run(&state, 1)
        #expect(Rules.status(of: state) == .finished(.lost) && state.lives == 0)
    }

    @Test func jumpingHasToRecharge() {
        var state = empty()
        let first = Rules.apply(.jump, to: &state)
        let second = Rules.apply(.jump, to: &state)
        #expect(first && !second && state.shield > 0)
        run(&state, 240)
        let third = Rules.apply(.jump, to: &state)
        #expect(third)
    }

    @Test func clearingTheFieldBringsABiggerWaveAndPointsBringLives() {
        var state = empty([])
        state.score = 5000
        run(&state, 120)
        #expect(state.wave == 2 && state.rocks.count == 5 && state.lives == 4)
    }

    @Test func theDroneShootsAndCanBeShot() {
        var state = empty()
        state.drone = Drone(position: Vector(16, 4), velocity: .zero, reload: 1)
        run(&state, 1)
        #expect(state.enemyShots.count == 1)
        state.enemyShots = []
        _ = Rules.apply(.keys(ShipControls(fire: true)), to: &state)
        run(&state, 20)
        #expect(state.drone == nil && state.score == 250)
    }

    /// Um jogador que mira na pedra mais próxima limpa as primeiras ondas.
    @Test func aSimpleBotClearsWaves() {
        var state = Rules.newGame(options: BeltOptions(difficulty: .easy), seed: 5)
        _ = Rules.apply(.mouse(thrust: false, fire: true), to: &state)
        for _ in 0..<60 * 600 where state.wave < 3 && !state.isOver {
            let ship = state.ship.position
            if let rock = state.rocks.min(by: {
                Rules.offset(from: ship, to: $0.position).length < Rules.offset(from: ship, to: $1.position).length
            }) {
                _ = Rules.apply(.aim(ship + Rules.offset(from: ship, to: rock.position)), to: &state)
                if Rules.offset(from: ship, to: rock.position).length < rock.radius + 2.5 {
                    _ = Rules.apply(.jump, to: &state)
                }
            }
            Rules.tick(&state)
        }
        #expect(state.wave >= 3, "onda \(state.wave), vidas \(state.lives), pontos \(state.score)")
    }

    @Test(arguments: [UInt64(1), 2, 3, 4, 5, 6])
    func sameInputsSameGame(seed: UInt64) throws {
        try checkRealtime(Rules.self, options: BeltOptions(difficulty: .hard), seed: seed, ticks: 4_000,
                          input: { _, random in
            guard random.chance(1, in: 12) else { return nil }
            switch random.int(below: 4) {
            case 0: return .keys(ShipControls(
                turn: random.int(below: 3) - 1, thrust: random.chance(1, in: 2), fire: random.chance(2, in: 3)))
            case 1: return .mouse(thrust: random.chance(1, in: 3), fire: random.chance(1, in: 2))
            case 2: return .aim(Vector(Double(random.int(below: 32)), Double(random.int(below: 22))))
            default: return .jump
            }
        }, invariant: { state in
            let inside = { (p: Vector) in p.x >= 0 && p.x <= BeltState.width && p.y >= 0 && p.y <= BeltState.height }
            #expect(inside(state.ship.position) && state.rocks.allSatisfy { inside($0.position) })
            #expect(state.ship.velocity.length <= 0.2401 && state.lives >= 0)
        })
    }
}
