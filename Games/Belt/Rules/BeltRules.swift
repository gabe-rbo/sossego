import ArcadeKit
import Foundation
import SuiteCore

public enum BeltRules: RealtimeRules {
    public typealias Options = BeltOptions
    public typealias State = BeltState

    public enum Input: Codable, Equatable, Sendable {
        case keys(ShipControls)
        case mouse(thrust: Bool, fire: Bool)
        case aim(Vector)
        /// Salto de emergência para um ponto sorteado.
        case jump
    }

    public static let rulesVersion = 1
    public static let defaultOptions = BeltOptions()

    static let turnRate = 0.085
    static let thrust = 0.0065
    static let drag = 0.991
    static let maxSpeed = 0.24
    static let shotSpeed = 0.45
    static let shotTicks = 52
    static let maxShots = 6
    static let reloadTicks = 11
    static let jumpTicks = 240
    static let respawnTicks = 90
    static let shieldTicks = 150
    static let waveDelay = 120
    static let droneScore = 250

    public static func newGame(options: BeltOptions, seed: UInt64) -> BeltState {
        var state = BeltState(
            difficulty: options.difficulty,
            ship: Ship(position: center, velocity: .zero, angle: -.pi / 2),
            lives: options.difficulty.lives, random: SeededGenerator(seed: seed))
        state.shield = shieldTicks
        startWave(&state)
        return state
    }

    public static func apply(_ input: Input, to state: inout BeltState) -> Bool {
        guard !state.isOver else { return false }
        switch input {
        case .keys(let keys):
            guard (-1...1).contains(keys.turn), keys != state.keys else { return false }
            if keys.turn != 0 { state.aim = nil }
            // Atira já: um toque pode começar e terminar entre dois passos.
            let pressed = keys.fire && !state.keys.fire
            state.keys = keys
            if pressed { shoot(&state) }
        case .mouse(let thrust, let fire):
            let mouse = ShipControls(thrust: thrust, fire: fire)
            guard mouse != state.mouse else { return false }
            let pressed = fire && !state.mouse.fire
            state.mouse = mouse
            if pressed { shoot(&state) }
        case .aim(let point):
            guard point.x.isFinite, point.y.isFinite else { return false }
            state.aim = point
        case .jump:
            guard state.isShipPresent, state.jumpReload == 0 else { return false }
            state.ship.position = Vector(
                Double(state.random.int(below: 320)) / 10, Double(state.random.int(below: 220)) / 10)
            state.ship.velocity = .zero
            state.shield = max(state.shield, 45)
            state.jumpReload = jumpTicks
        }
        return true
    }

    public static func status(of state: BeltState) -> GameStatus {
        state.isOver ? .finished(.lost) : .playing
    }

    public static func tick(_ state: inout BeltState) {
        guard !state.isOver else { return }
        state.reload = max(0, state.reload - 1)
        state.jumpReload = max(0, state.jumpReload - 1)
        state.shield = max(0, state.shield - 1)
        for index in state.sparks.indices { state.sparks[index].ticksLeft -= 1 }
        state.sparks.removeAll { $0.ticksLeft <= 0 }

        moveShip(&state)
        for index in state.rocks.indices {
            state.rocks[index].position = wrapped(state.rocks[index].position + state.rocks[index].velocity)
        }
        moveShots(&state)
        moveDrone(&state)
        moveEnemyShots(&state)
        collideShip(&state)
        awardLives(&state)

        if state.rocks.isEmpty, state.drone == nil, !state.isOver {
            state.waveTimer += 1
            if state.waveTimer >= waveDelay { startWave(&state) }
        }
    }

    // MARK: Geometria

    static let center = Vector(BeltState.width / 2, BeltState.height / 2)

    /// O campo dá a volta: quem sai por um lado entra pelo outro.
    public static func wrapped(_ point: Vector) -> Vector {
        func wrap(_ value: Double, _ limit: Double) -> Double {
            let rest = value.truncatingRemainder(dividingBy: limit)
            return rest < 0 ? rest + limit : rest
        }
        return Vector(wrap(point.x, BeltState.width), wrap(point.y, BeltState.height))
    }

    /// O caminho mais curto de `a` até `b`, contando a volta pelas bordas.
    public static func offset(from a: Vector, to b: Vector) -> Vector {
        var delta = b - a
        if delta.x > BeltState.width / 2 { delta.x -= BeltState.width }
        if delta.x < -BeltState.width / 2 { delta.x += BeltState.width }
        if delta.y > BeltState.height / 2 { delta.y -= BeltState.height }
        if delta.y < -BeltState.height / 2 { delta.y += BeltState.height }
        return delta
    }

    private static func touching(_ a: Vector, _ b: Vector, _ distance: Double) -> Bool {
        offset(from: a, to: b).length < distance
    }

    private static func unit(_ angle: Double) -> Vector { Vector(cos(angle), sin(angle)) }

    // MARK: Nave

    private static func moveShip(_ state: inout BeltState) {
        if state.respawn > 0 {
            state.respawn -= 1
            guard state.respawn == 0 else { return }
            // Só volta quando o centro está livre.
            if state.rocks.contains(where: { touching($0.position, center, $0.radius + 4) }) {
                state.respawn = 1
            } else {
                state.ship = Ship(position: center, velocity: .zero, angle: -.pi / 2)
                state.shield = shieldTicks
            }
            return
        }
        if state.keys.turn != 0 {
            state.ship.angle += Double(state.keys.turn) * turnRate
        } else if let aim = state.aim {
            let delta = offset(from: state.ship.position, to: aim)
            if delta.length > 0.2 {
                let difference = (atan2(delta.y, delta.x) - state.ship.angle).remainder(dividingBy: 2 * .pi)
                state.ship.angle += min(max(difference, -turnRate), turnRate)
            }
        }
        state.ship.angle = state.ship.angle.remainder(dividingBy: 2 * .pi)
        if state.isThrusting { state.ship.velocity += unit(state.ship.angle) * thrust }
        state.ship.velocity = state.ship.velocity * drag
        let speed = state.ship.velocity.length
        if speed > maxSpeed { state.ship.velocity = state.ship.velocity * (maxSpeed / speed) }
        state.ship.position = wrapped(state.ship.position + state.ship.velocity)

        if state.keys.fire || state.mouse.fire { shoot(&state) }
    }

    private static func shoot(_ state: inout BeltState) {
        guard state.isShipPresent, state.reload == 0, state.shots.count < maxShots else { return }
        let heading = unit(state.ship.angle)
        state.shots.append(Shot(
            position: wrapped(state.ship.position + heading * 0.7),
            velocity: heading * shotSpeed + state.ship.velocity, ticksLeft: shotTicks))
        state.reload = reloadTicks
    }

    private static func collideShip(_ state: inout BeltState) {
        guard state.isShipPresent, state.shield == 0 else { return }
        let position = state.ship.position
        if let index = state.rocks.firstIndex(where: {
            touching($0.position, position, $0.radius * 0.9 + BeltState.shipRadius * 0.8)
        }) {
            breakRock(index, &state)
            destroyShip(&state)
        } else if let drone = state.drone,
                  touching(drone.position, position, BeltState.droneRadius + BeltState.shipRadius) {
            destroyDrone(&state)
            destroyShip(&state)
        }
    }

    private static func destroyShip(_ state: inout BeltState) {
        state.sparks.append(Spark(position: state.ship.position, radius: 1.4))
        state.lives -= 1
        if state.lives <= 0 {
            state.lives = 0
            state.isOver = true
        } else {
            state.respawn = respawnTicks
        }
    }

    // MARK: Tiros e pedras

    private static func moveShots(_ state: inout BeltState) {
        var index = 0
        while index < state.shots.count {
            var shot = state.shots[index]
            var isSpent = false
            // Meio passo por vez, para não atravessar uma pedra pequena.
            for _ in 0..<2 where !isSpent {
                shot.position = wrapped(shot.position + shot.velocity * 0.5)
                if let rock = state.rocks.firstIndex(where: {
                    touching($0.position, shot.position, $0.radius + 0.12)
                }) {
                    state.score += [100, 50, 20][state.rocks[rock].size - 1]
                    breakRock(rock, &state)
                    isSpent = true
                } else if let drone = state.drone,
                          touching(drone.position, shot.position, BeltState.droneRadius + 0.12) {
                    state.score += droneScore
                    destroyDrone(&state)
                    isSpent = true
                }
            }
            shot.ticksLeft -= 1
            if isSpent || shot.ticksLeft <= 0 {
                state.shots.remove(at: index)
            } else {
                state.shots[index] = shot
                index += 1
            }
        }
    }

    private static func breakRock(_ index: Int, _ state: inout BeltState) {
        let rock = state.rocks.remove(at: index)
        state.sparks.append(Spark(position: rock.position, radius: rock.radius))
        guard rock.size > 1 else { return }
        for _ in 0..<2 {
            let speed = max(rock.velocity.length, state.difficulty.rockSpeed)
                * (1.2 + Double(state.random.int(below: 50)) / 100)
            state.rocks.append(Rock(
                position: rock.position, velocity: unit(randomAngle(&state)) * speed,
                size: rock.size - 1, shape: state.random.int(below: 1000)))
        }
    }

    private static func randomAngle(_ state: inout BeltState) -> Double {
        Double(state.random.int(below: 3600)) / 3600 * 2 * .pi
    }

    private static func startWave(_ state: inout BeltState) {
        state.wave += 1
        state.waveTimer = 0
        let count = min(state.difficulty.firstWave + state.wave - 1, 9)
        let speed = state.difficulty.rockSpeed * (1 + 0.06 * Double(min(state.wave - 1, 10)))
        for _ in 0..<count {
            // Nasce na borda, longe da nave.
            var position = Vector.zero
            repeat {
                position = state.random.chance(1, in: 2)
                    ? Vector(Double(state.random.int(below: 320)) / 10, 0)
                    : Vector(0, Double(state.random.int(below: 220)) / 10)
            } while touching(position, state.ship.position, 7)
            let velocity = unit(randomAngle(&state)) * (speed * (0.8 + Double(state.random.int(below: 50)) / 100))
            state.rocks.append(Rock(
                position: position, velocity: velocity, size: 3, shape: state.random.int(below: 1000)))
        }
    }

    // MARK: Drone

    private static func moveDrone(_ state: inout BeltState) {
        guard var drone = state.drone else {
            state.droneTimer -= 1
            if state.droneTimer <= 0, !state.rocks.isEmpty {
                let fromLeft = state.random.chance(1, in: 2)
                let height = 2 + Double(state.random.int(below: 180)) / 10
                state.drone = Drone(
                    position: Vector(fromLeft ? 0 : BeltState.width - 0.01, height),
                    velocity: Vector(fromLeft ? 0.07 : -0.07, state.random.chance(1, in: 2) ? 0.02 : -0.02),
                    reload: 90)
            }
            return
        }
        let next = drone.position + drone.velocity
        // Atravessa o campo uma vez e vai embora.
        if next.x < 0 || next.x >= BeltState.width {
            state.drone = nil
            state.droneTimer = 1200 + state.random.int(below: 900)
            return
        }
        drone.position = wrapped(next)
        drone.reload -= 1
        if drone.reload <= 0, state.isShipPresent {
            drone.reload = 100
            let delta = offset(from: drone.position, to: state.ship.position)
            let scatter = Double(state.random.int(below: 2001) - 1000) / 1000 * state.difficulty.droneScatter
            state.enemyShots.append(Shot(
                position: drone.position,
                velocity: unit(atan2(delta.y, delta.x) + scatter) * 0.17, ticksLeft: 120))
        }
        state.drone = drone
    }

    private static func destroyDrone(_ state: inout BeltState) {
        guard let drone = state.drone else { return }
        state.sparks.append(Spark(position: drone.position, radius: 1.2))
        state.drone = nil
        state.droneTimer = 1200 + state.random.int(below: 900)
    }

    private static func moveEnemyShots(_ state: inout BeltState) {
        var index = 0
        while index < state.enemyShots.count {
            var shot = state.enemyShots[index]
            shot.position = wrapped(shot.position + shot.velocity)
            shot.ticksLeft -= 1
            var isSpent = shot.ticksLeft <= 0
            if state.isShipPresent, state.shield == 0,
               touching(state.ship.position, shot.position, BeltState.shipRadius + 0.12) {
                destroyShip(&state)
                isSpent = true
            }
            if isSpent {
                state.enemyShots.remove(at: index)
            } else {
                state.enemyShots[index] = shot
                index += 1
            }
        }
    }

    private static func awardLives(_ state: inout BeltState) {
        while state.score >= state.nextLifeScore {
            state.lives += 1
            state.nextLifeScore += 5000
        }
    }
}
