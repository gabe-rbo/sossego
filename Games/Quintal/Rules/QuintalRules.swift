import DefenseKit
import SuiteCore

public enum ShotLook: String, Codable, Sendable { case pebble, water, jackfruit, ice }

public struct Effect: Codable, Equatable, Sendable {
    public enum Look: String, Codable, Sendable { case coins, splat, frost, slap, shock, fall, poof, upgrade, leak }

    public var look: Look
    public var position: Place
    public var end: Place
    public var size: Double
    public var age = 0
    public var life: Int
}

/// Por que uma torre não cabe em um lugar.
public enum Refusal: Equatable, Sendable {
    case outside, occupied, gate, critter, sealed, poor

    public var message: String {
        switch self {
        case .outside: "Fora do quintal"
        case .occupied: "Já tem algo aqui"
        case .gate: "Entradas e saídas ficam livres"
        case .critter: "Um bicho está passando"
        case .sealed: "Fecharia o caminho"
        case .poor: "Faltam moedas"
        }
    }
}

public struct QuintalState: Codable, Equatable, Sendable {
    public static let startingLives = 20
    public static let waveSeconds = 24

    public let options: QuintalOptions
    var random: SeededGenerator

    public internal(set) var tick = 0
    public internal(set) var gold: Int
    public internal(set) var lives = Self.startingLives
    public internal(set) var score = 0
    /// Ondas já chamadas.
    public internal(set) var wave = 0
    /// Passos até a próxima onda, ou -1 antes da primeira e depois da última.
    public internal(set) var countdown = -1
    var spawner = Spawner<CritterKind>()
    public internal(set) var field: Field
    public internal(set) var towers: [Tower] = []
    public internal(set) var critters: [Critter] = []
    public internal(set) var shots: [Shot<ShotLook>] = []
    public internal(set) var effects: [Effect] = []
    public internal(set) var kills = 0
    var nextID = 0
    /// Ajuste da vida, para os testes de equilíbrio.
    var healthScale: Double

    /// Última onda, ou `nil` no modo sem fim.
    public var totalWaves: Int? { options.mode == .endless ? nil : options.difficulty.waves }
    public var canCallWave: Bool { totalWaves.map { wave < $0 } ?? true }
    /// Moedas e pontos por chamar a próxima onda já.
    public var earlyBonus: Int {
        countdown > 0 && options.mode != .treasure ? (countdown / 60) * (10 + wave) / 40 : 0
    }

    public func tower(_ id: Int) -> Tower? { towers.first { $0.id == id } }
    public func refund(_ tower: Tower) -> Int { wave == 0 ? tower.spent : tower.spent * 3 / 4 }

    /// Confere se uma torre cabe com o canto em `corner`. Nunca deixa fechar o caminho de ninguém.
    public func refusal(_ kind: TowerKind, at corner: GridPoint) -> Refusal? {
        guard let cells = Field.footprint(corner) else { return .outside }
        guard cells.allSatisfy(field.isFree) else { return .occupied }
        guard cells.allSatisfy({ !Field.gates.contains($0) }) else { return .gate }
        guard critters.allSatisfy({ $0.stats.isFlying || $0.claimed.allSatisfy { !cells.contains($0) } }) else { return .critter }
        var next = field
        next.occupy(cells, with: 0)
        for crossing in Field.Crossing.allCases where next.bestEntrance(crossing) == nil { return .sealed }
        for critter in critters where !critter.stats.isFlying {
            if !next.reaches(critter.next, critter.crossing) { return .sealed }
        }
        return gold < kind.price ? .poor : nil
    }

    mutating func newID() -> Int {
        nextID += 1
        return nextID
    }

    mutating func show(_ look: Effect.Look, at position: Place, to end: Place? = nil, size: Double = 1, life: Int = 20) {
        guard effects.count < 90 else { return }
        effects.append(Effect(look: look, position: position, end: end ?? position, size: size, life: life))
    }
}

extension Critter {
    /// Casas em que ele pisa agora. Na diagonal, as duas quinas também precisam ficar livres.
    var claimed: [Int] {
        let columns = Field.columns
        let (row, column) = (cell / columns, cell % columns)
        let (nextRow, nextColumn) = (next / columns, next % columns)
        guard row != nextRow, column != nextColumn else { return [cell, next] }
        return [cell, next, row * columns + nextColumn, nextRow * columns + column]
    }
}

extension Field {
    func reaches(_ cell: Int, _ crossing: Crossing) -> Bool { remaining[crossing.rawValue][cell] != Self.unreachable }
}

public enum QuintalInput: Codable, Equatable, Sendable {
    case build(TowerKind, GridPoint)
    case upgrade(Int)
    case sell(Int)
    case setTargeting(Int, Targeting)
    case callWave
}

public enum QuintalRules: RealtimeRules {
    public typealias Options = QuintalOptions
    public typealias State = QuintalState
    public typealias Input = QuintalInput

    public static let rulesVersion = 1
    public static let defaultOptions = QuintalOptions()
    public static let acceptsInputWhilePaused = true

    public static func newGame(options: QuintalOptions, seed: UInt64) -> QuintalState {
        let gold = switch options.mode {
        case .treasure: options.difficulty == .easy ? 3000 : options.difficulty == .normal ? 5000 : 7000
        default: options.difficulty == .easy ? 140 : 110
        }
        return QuintalState(
            options: options, random: SeededGenerator(seed: seed), gold: gold,
            field: Field(obstacles: options.yard.obstacles), healthScale: options.difficulty.healthScale)
    }

    public static func status(of state: QuintalState) -> GameStatus {
        if state.lives <= 0 { return .finished(.lost) }
        let isOver = state.wave == state.totalWaves && state.spawner.isEmpty && state.critters.isEmpty
        return isOver ? .finished(.solved) : .playing
    }

    public static func apply(_ input: QuintalInput, to state: inout QuintalState) -> Bool {
        switch input {
        case .build(let kind, let corner):
            guard state.refusal(kind, at: corner) == nil, let cells = Field.footprint(corner) else { return false }
            let tower = Tower(id: state.newID(), kind: kind, corner: corner, spent: kind.price)
            state.gold -= kind.price
            state.towers.append(tower)
            state.field.occupy(cells, with: tower.id)
            state.refreshBoosts()
            state.show(.poof, at: tower.center)
        case .upgrade(let id):
            guard let index = state.towers.firstIndex(where: { $0.id == id }),
                  let price = state.towers[index].upgradePrice, state.gold >= price else { return false }
            state.gold -= price
            state.towers[index].level += 1
            state.towers[index].spent += price
            state.refreshBoosts()
            state.show(.upgrade, at: state.towers[index].center, life: 32)
        case .sell(let id):
            guard let index = state.towers.firstIndex(where: { $0.id == id }) else { return false }
            let tower = state.towers.remove(at: index)
            state.gold += state.refund(tower)
            state.field.occupy(Field.footprint(tower.corner)!, with: -1)
            state.refreshBoosts()
            state.show(.poof, at: tower.center)
        case .setTargeting(let id, let targeting):
            guard let index = state.towers.firstIndex(where: { $0.id == id }),
                  state.towers[index].targeting != targeting else { return false }
            state.towers[index].targeting = targeting
        case .callWave:
            guard state.canCallWave else { return false }
            state.callWave()
        }
        return true
    }

    public static func tick(_ state: inout QuintalState) {
        state.tick += 1
        state.releaseCritters()
        state.moveCritters()
        state.fireTowers()
        state.landShots()
        state.clearFallen()
        for index in state.effects.indices { state.effects[index].age += 1 }
        state.effects.removeAll { $0.age >= $0.life }
    }
}

extension QuintalState {
    mutating func refreshBoosts() {
        for index in towers.indices {
            towers[index].boost = towers[index].kind == .herb ? 0 : towers.reduce(0) { sum, other in
                other.kind == .herb && other.touches(towers[index]) ? sum + other.kind.stats(level: other.level).boost : sum
            }
        }
    }

    mutating func callWave() {
        let bonus = earlyBonus
        gold += bonus
        score += bonus
        wave += 1
        spawner.start(Waves.groups(wave, crossings: options.difficulty.crossings.count), wave: wave)
        countdown = canCallWave ? Self.waveSeconds * 60 : -1
    }

    mutating func releaseCritters() {
        if countdown > 0 {
            countdown -= 1
            if countdown == 0 { callWave() }
        }
        guard !spawner.isEmpty else { return }
        var arrivals: [(CritterKind, Int, Int)] = []
        spawner.tick { arrivals.append(($0, $1, $2)) }
        for (kind, route, wave) in arrivals { enter(kind, by: options.difficulty.crossings[route], wave: wave) }
    }

    /// Põe um bicho na entrada, em uma casa que alcança a saída.
    mutating func enter(_ kind: CritterKind, by crossing: Field.Crossing, wave: Int) {
        let doors = Field.entrance(crossing).filter { kind.stats.isFlying || field.reaches($0, crossing) }
        guard let door = random.element(of: doors) else { return }
        let ahead = crossing == .across ? Place(1, 0) : Place(0, 1)
        add(kind, crossing, wave: wave, cell: door, next: door, position: Field.center(door) - ahead, heading: ahead)
    }

    mutating func add(
        _ kind: CritterKind, _ crossing: Field.Crossing, wave: Int, cell: Int, next: Int, position: Place, heading: Place
    ) {
        let stats = kind.stats
        let health = max(1, (Waves.health(wave) * stats.health * healthScale).rounded())
        let bounty = options.mode == .treasure ? 0 : max(1, Int((Waves.bounty(wave) * stats.bounty).rounded()))
        critters.append(Critter(
            id: newID(), kind: kind, crossing: crossing, wave: wave, cell: cell, next: next, position: position,
            heading: heading, health: health, maxHealth: health, bounty: bounty, remaining: 100))
    }

    mutating func moveCritters() {
        for index in critters.indices {
            let poison = critters[index].affliction.tick()
            if poison > 0 { critters[index].health -= poison }
            let stats = critters[index].stats
            var step = stats.speed * critters[index].affliction.speedFactor / 60
            guard step > 0 else { continue }
            if stats.isFlying {
                critters[index].position += critters[index].heading * step
                let place = critters[index].position
                critters[index].remaining = critters[index].crossing == .across
                    ? Double(Field.columns) - place.x : Double(Field.rows) - place.y
                if critters[index].remaining <= 0 { critters[index].hasLeaked = true }
                continue
            }
            while step > 0 {
                let goal = Field.center(critters[index].next)
                let gap = critters[index].position.distance(to: goal)
                if gap > step {
                    critters[index].position = critters[index].position.moved(toward: goal, by: step)
                    break
                }
                step -= gap
                critters[index].position = goal
                let last = critters[index].next - critters[index].cell
                critters[index].cell = critters[index].next
                guard let next = field.step(from: critters[index].cell, toward: critters[index].crossing, keeping: last) else {
                    critters[index].hasLeaked = true
                    break
                }
                critters[index].next = next
                critters[index].heading = (Field.center(next) - goal).direction
            }
            let goal = Field.center(critters[index].next)
            critters[index].remaining = Double(field.remaining[critters[index].crossing.rawValue][critters[index].next]) / 10
                + critters[index].position.distance(to: goal)
        }
    }

    // MARK: Torres

    private func targets(from center: Place, _ stats: TowerStats, _ targeting: Targeting, limit: Int) -> [Int] {
        var found: [Targeting.Candidate] = []
        for index in critters.indices {
            let critter = critters[index]
            guard critter.health > 0, critter.stats.isFlying ? stats.hitsAir : stats.hitsGround else { continue }
            let gap = critter.position.distance(to: center)
            guard gap <= stats.range + critter.stats.radius * 0.5 else { continue }
            found.append(.init(index: index, remaining: critter.remaining, health: critter.health, distance: gap))
        }
        guard limit > 1 else {
            return found.min { targeting.prefers($0, over: $1) }.map { [$0.index] } ?? []
        }
        return found.sorted { targeting.prefers($0, over: $1) }.prefix(limit).map(\.index)
    }

    mutating func fireTowers() {
        for index in towers.indices {
            if towers[index].cooldown > 0 {
                towers[index].cooldown -= 1
                continue
            }
            guard towers[index].kind != .herb, !critters.isEmpty else { continue }
            let tower = towers[index]
            let stats = tower.stats
            let center = tower.center
            if tower.kind == .slipper {
                let near = targets(from: center, stats, .nearest, limit: .max)
                guard !near.isEmpty else { continue }
                for target in near {
                    hurt(target, stats, affliction: random.chance(1, in: 6) ? .stunning(ticks: 40) : nil)
                }
                show(.slap, at: center, size: stats.range, life: 14)
            } else {
                let chosen = targets(from: center, stats, tower.targeting, limit: stats.volley)
                guard let first = chosen.first else { continue }
                let aim = critters[first]
                let run = aim.position - center
                towers[index].angle = angle(run)
                switch tower.kind {
                case .racket:
                    for target in chosen {
                        show(.shock, at: center, to: critters[target].position, life: 12)
                        hurt(target, stats)
                    }
                case .jackfruit:
                    var shot = Shot<ShotLook>(
                        .jackfruit, from: center, to: aim.position, speed: 7, damage: stats.damage, kind: stats.kind,
                        splash: stats.splash, hitsAir: false)
                    shot.flight = 40
                    // Mira um pouco à frente de quem anda.
                    shot.aim += aim.heading * (aim.stats.speed * aim.affliction.speedFactor * 0.6)
                    shots.append(shot)
                default:
                    let look: ShotLook = tower.kind == .slingshot ? .pebble : tower.kind == .sprinkler ? .water : .ice
                    shots.append(Shot(
                        look, from: center, to: aim.position, target: aim.id, speed: look == .ice ? 10 : 15,
                        damage: stats.damage, kind: stats.kind, splash: stats.splash, affliction: stats.affliction))
                }
            }
            towers[index].cooldown = Int((stats.interval * 60).rounded()) - 1
        }
    }

    /// Ângulo de um rumo, por uma conta que dá o mesmo valor em qualquer máquina.
    private func angle(_ run: Place) -> Double {
        // Só o desenho usa; oito direções por quadrante bastam.
        let unit = run.direction
        var best = (angle: 0.0, dot: -2.0)
        for step in 0..<32 {
            let direction = Self.compass[step]
            let dot = unit.x * direction.x + unit.y * direction.y
            if dot > best.dot { best = (Double(step) * .pi / 16, dot) }
        }
        return best.angle
    }

    private static let compass: [Place] = {
        // Rotações sucessivas de um dezesseis avos de volta, só com contas básicas.
        let (c, s) = (0.98078528040323044913, 0.19509032201612826785)
        var result = [Place(1, 0)]
        for _ in 1..<32 {
            let last = result[result.count - 1]
            result.append(Place(last.x * c - last.y * s, last.x * s + last.y * c))
        }
        return result
    }()

    private mutating func hurt(_ index: Int, _ damage: Double, _ kind: DamageKind, affliction: Affliction?) {
        guard critters[index].health > 0 else { return }
        let stats = critters[index].stats
        critters[index].health -= damage * stats.defenses.passing(kind, weakening: critters[index].affliction.currentWeakening)
        guard var affliction else { return }
        if stats.resistsCold { affliction.slowTicks = 0 }
        if critters[index].kind == .beetle {
            affliction.slow /= 2
            affliction.stunTicks /= 3
        }
        critters[index].affliction.add(affliction)
    }

    private mutating func hurt(_ index: Int, _ stats: TowerStats, affliction: Affliction? = nil) {
        hurt(index, stats.damage, stats.kind, affliction: affliction ?? stats.affliction)
    }

    mutating func landShots() {
        guard !shots.isEmpty else { return }
        for index in shots.indices {
            shots[index].age += 1
            let target = shots[index].target < 0 ? nil : critters.firstIndex { $0.id == shots[index].target }
            if let target { shots[index].aim = critters[target].position }
            guard shots[index].hasLanded else { continue }
            let shot = shots[index]
            if shot.splash > 0 {
                show(shot.look == .ice ? .frost : .splat, at: shot.aim, size: shot.splash, life: 18)
                for other in critters.indices {
                    let critter = critters[other]
                    guard shot.hitsAir || !critter.stats.isFlying,
                          critter.position.distance(to: shot.aim) <= shot.splash + critter.stats.radius * 0.5 else { continue }
                    hurt(other, shot.damage, shot.kind, affliction: shot.affliction)
                }
            } else if let target {
                hurt(target, shot.damage, shot.kind, affliction: shot.affliction)
            }
        }
        shots.removeAll(where: \.hasLanded)
    }

    mutating func clearFallen() {
        guard critters.contains(where: { $0.health <= 0 || $0.hasLeaked }) else { return }
        let gone = critters.filter { $0.health <= 0 || $0.hasLeaked }
        critters.removeAll { $0.health <= 0 || $0.hasLeaked }
        for critter in gone {
            guard critter.health <= 0 else {
                lives = max(0, lives - critter.stats.lives)
                show(.leak, at: critter.position, life: 36)
                continue
            }
            kills += 1
            gold += critter.bounty
            score += critter.wave
            show(.fall, at: critter.position, size: critter.stats.radius)
            if critter.bounty > 0 { show(.coins, at: critter.position, size: Double(critter.bounty), life: 34) }
            guard critter.kind == .spider else { continue }
            for step in 0..<3 {
                add(.spiderling, critter.crossing, wave: critter.wave, cell: critter.cell, next: critter.next,
                    position: critter.position.moved(toward: Field.center(critter.next), by: Double(step) * 0.2),
                    heading: critter.heading)
            }
        }
    }
}

extension QuintalState {
    /// O caminho de quem entra agora por cada lado, contando mais uma torre em `corner`. Só para o desenho.
    public func routes(with corner: GridPoint? = nil) -> [[Place]] {
        var field = field
        if let corner, let cells = Field.footprint(corner), cells.allSatisfy(field.isFree) { field.occupy(cells, with: 0) }
        return options.difficulty.crossings.compactMap { crossing in
            field.bestEntrance(crossing).map { field.route(from: $0, toward: crossing).map(Field.center) }
        }
    }
}
