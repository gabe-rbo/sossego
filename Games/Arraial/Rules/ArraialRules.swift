import DefenseKit
import SuiteCore

public enum ArraialRules: RealtimeRules {
    public typealias Options = ArraialOptions
    public typealias State = ArraialState
    public typealias Input = ArraialInput

    public static let rulesVersion = 1
    public static let defaultOptions = ArraialOptions()
    public static let acceptsInputWhilePaused = true

    public static func newGame(options: ArraialOptions, seed: UInt64) -> ArraialState {
        var options = options
        options.stage = min(max(options.stage, 0), Stage.all.count - 1)
        let stage = Stage.all[options.stage]
        let stats = options.hero.stats(level: 1)
        var state = ArraialState(
            options: options, random: SeededGenerator(seed: seed),
            gold: Int((Double(stage.gold) * options.difficulty.goldScale).rounded()),
            towers: Array(repeating: nil, count: stage.spots.count),
            hero: Hero(kind: options.hero), healthScale: stage.healthScale, income: stage.income)
        state.fighters = [
            Fighter(
                id: state.newID(), role: .hero, position: stage.heroStart, home: stage.heroStart,
                health: stats.health, maxHealth: stats.health, damage: stats.damage, armor: stats.armor,
                interval: Int(stats.interval * 60)),
        ]
        return state
    }

    public static func status(of state: ArraialState) -> GameStatus {
        if state.lives <= 0 { return .finished(.lost) }
        let isOver = state.wave == state.totalWaves && state.spawner.isEmpty && state.enemies.isEmpty
        return isOver ? .finished(.solved) : .playing
    }

    // MARK: Ações

    public static func apply(_ input: ArraialInput, to state: inout ArraialState) -> Bool {
        let stage = state.stage
        switch input {
        case .build(let spot, let kind):
            guard state.towers.indices.contains(spot), state.towers[spot] == nil,
                  state.gold >= kind.price(level: 1) else { return false }
            let price = kind.price(level: 1)
            state.gold -= price
            state.towers[spot] = Tower(kind: kind, spent: price, rally: stage.defaultRally(for: spot))
            if kind == .barracks { state.enlist(at: spot) }
            state.show(.poof, at: stage.spots[spot])
        case .upgrade(let spot):
            guard let tower = state.tower(at: spot), !tower.needsPath else { return false }
            return state.raise(spot, tower, path: tower.path)
        case .choosePath(let spot, let path):
            guard let tower = state.tower(at: spot), tower.needsPath, tower.kind.paths.contains(path)
            else { return false }
            return state.raise(spot, tower, path: path)
        case .sell(let spot):
            guard state.tower(at: spot) != nil else { return false }
            state.gold += state.refund(at: spot)
            state.towers[spot] = nil
            state.fighters.removeAll { $0.isSoldier(of: spot) }
            state.show(.poof, at: stage.spots[spot])
        case .setRally(let spot, let place):
            guard let tower = state.tower(at: spot), tower.kind == .barracks,
                  let rally = state.rally(for: spot, near: place) else { return false }
            state.towers[spot]?.rally = rally
            for index in state.fighters.indices {
                guard case .soldier(spot, let slot) = state.fighters[index].role else { continue }
                state.fighters[index].home = ArraialState.formation(around: rally, slot: slot)
                state.fighters[index].isMarching = true
                state.fighters[index].target = -1
            }
        case .setTargeting(let spot, let targeting):
            guard let tower = state.tower(at: spot), tower.kind != .barracks, tower.targeting != targeting
            else { return false }
            state.towers[spot]?.targeting = targeting
        case .callWave:
            guard state.canCallWave else { return false }
            state.callWave()
        case .storm(let place):
            guard state.stormCooldown == 0, state.hasStarted, place.isOnField else { return false }
            state.stormCooldown = ArraialState.stormSeconds * 60
            for index in 0..<7 {
                // O primeiro cai no centro; os outros se espalham em volta.
                let shift = index == 0 ? Place.zero : state.randomPlace(within: ArraialState.stormRadius)
                state.bolts.append(Bolt(position: place + shift, delay: 6 + index * 9))
            }
        case .militia(let place):
            guard state.militiaCooldown == 0, let spot = stage.nearestPath(to: place), spot.gap < 1.6
            else { return false }
            state.militiaCooldown = ArraialState.militiaSeconds * 60
            state.callMilitia(at: spot.place)
        case .moveHero(let place):
            guard place.isOnField, state.fighters[0].isStanding else { return false }
            state.fighters[0].home = place
            state.fighters[0].isMarching = true
            state.fighters[0].target = -1
        case .heroSkill:
            guard state.hero.skillCooldown == 0, state.fighters[0].isStanding else { return false }
            return state.useHeroSkill()
        }
        return true
    }

    // MARK: Passo

    public static func tick(_ state: inout ArraialState) {
        state.tick += 1
        state.stormCooldown = max(0, state.stormCooldown - 1)
        state.militiaCooldown = max(0, state.militiaCooldown - 1)
        state.hero.skillCooldown = max(0, state.hero.skillCooldown - 1)
        state.releaseEnemies()
        state.moveEnemies()
        state.moveFighters()
        state.fireTowers()
        state.landShots()
        state.dropBolts()
        state.clearFallen()
        for index in state.effects.indices { state.effects[index].age += 1 }
        state.effects.removeAll { $0.age >= $0.life }
    }
}

extension Place {
    /// Dentro do campo.
    var isOnField: Bool { x >= 0 && y >= 0 && x <= ArraialState.width && y <= ArraialState.height }
}

extension Fighter {
    func isSoldier(of spot: Int) -> Bool {
        if case .soldier(spot, _) = role { true } else { false }
    }
}

// MARK: Construção e ondas

extension ArraialState {
    func tower(at spot: Int) -> Tower? { towers.indices.contains(spot) ? towers[spot] : nil }

    mutating func raise(_ spot: Int, _ tower: Tower, path: TowerPath?) -> Bool {
        guard let price = tower.upgradePrice, gold >= price else { return false }
        gold -= price
        towers[spot]?.level += 1
        towers[spot]?.path = path
        towers[spot]?.spent += price
        if tower.kind == .barracks { retrain(at: spot) }
        show(.levelUp, at: stage.spots[spot], life: 40)
        return true
    }

    /// O ponto de reunião mais perto de `place` que o quartel alcança, sempre no caminho.
    public func rally(for spot: Int, near place: Place) -> Place? {
        guard let tower = tower(at: spot), let path = stage.nearestPath(to: place), path.gap < 1.5,
              path.place.distance(to: stage.spots[spot]) <= tower.stats(options.talents).range else { return nil }
        return path.place
    }

    static func formation(around rally: Place, slot: Int) -> Place {
        rally + [Place(0.42, 0), Place(-0.25, 0.4), Place(-0.25, -0.4)][slot % 3]
    }

    mutating func enlist(at spot: Int) {
        guard let tower = towers[spot] else { return }
        let stats = tower.stats(options.talents)
        for slot in 0..<3 {
            let home = Self.formation(around: tower.rally, slot: slot)
            fighters.append(Fighter(
                id: newID(), role: .soldier(spot: spot, slot: slot), position: stage.spots[spot], home: home,
                health: stats.guardHealth, maxHealth: stats.guardHealth, damage: stats.damage,
                armor: stats.guardArmor, interval: Int(stats.interval * 60), isMarching: true))
        }
    }

    /// Uma melhoria vale na hora para quem já está no campo e cura todos.
    mutating func retrain(at spot: Int) {
        guard let stats = towers[spot]?.stats(options.talents) else { return }
        for index in fighters.indices where fighters[index].isSoldier(of: spot) {
            fighters[index].maxHealth = stats.guardHealth
            fighters[index].damage = stats.damage
            fighters[index].armor = stats.guardArmor
            fighters[index].interval = Int(stats.interval * 60)
            if fighters[index].isStanding { fighters[index].health = stats.guardHealth }
        }
    }

    mutating func callWave() {
        let bonus = earlyBonus
        gold += bonus + (wave > 0 ? income : 0)
        stormCooldown = max(0, stormCooldown - bonus * 60)
        militiaCooldown = max(0, militiaCooldown - bonus * 60)
        spawner.start(stage.waves[wave], wave: wave)
        wave += 1
        countdown = -1
    }

    mutating func releaseEnemies() {
        if !spawner.isEmpty {
            var arrivals: [(EnemyKind, Int)] = []
            spawner.tick { kind, route, _ in arrivals.append((kind, route)) }
            for (kind, route) in arrivals { spawn(kind, route: route, distance: 0) }
            if spawner.isEmpty, wave < totalWaves { countdown = stage.breakSeconds * 60 }
        } else if countdown > 0 {
            countdown -= 1
            if countdown == 0 { callWave() }
        }
    }

    mutating func spawn(_ kind: EnemyKind, route: Int, distance: Double, isSummoned: Bool = false) {
        let stats = kind.stats
        let health = (stats.health * options.difficulty.healthScale * healthScale).rounded()
        let spread = stats.isBoss ? 0 : 0.36
        let offset = (Double(random.int(below: 1001)) / 500 - 1) * spread
        enemies.append(Enemy(
            id: newID(), kind: kind, route: route, distance: distance, offset: offset,
            position: stage.routes[route].point(at: distance, offset: offset), health: health, maxHealth: health,
            power: 180, bounty: isSummoned ? 0 : stats.bounty))
    }

    mutating func randomPlace(within radius: Double) -> Place {
        while true {
            let x = Double(random.int(below: 2001)) / 1000 - 1
            let y = Double(random.int(below: 2001)) / 1000 - 1
            if x * x + y * y <= 1 { return Place(x, y) * radius }
        }
    }

    mutating func callMilitia(at place: Place) {
        let grade = Double(options.talents[.militia])
        let health = (55 + 9 * Double(wave)) * (1 + 0.25 * grade)
        let damage = (4 + 0.9 * Double(wave)) * (1 + 0.25 * grade)
        for slot in 0..<(grade >= 3 ? 3 : 2) {
            let home = Self.formation(around: place, slot: slot + 1)
            fighters.append(Fighter(
                id: newID(), role: .villager, position: home, home: home, health: health, maxHealth: health,
                damage: damage, armor: 0.1, interval: 60, stay: 20 * 60))
            show(.poof, at: home, size: 0.5)
        }
    }
}

// MARK: Dano

extension ArraialState {
    /// Fere um inimigo. Quem cai é retirado no fim do passo.
    mutating func hurt(
        _ index: Int, _ amount: Double, _ kind: DamageKind, affliction: Affliction? = nil, byHero: Bool = false
    ) {
        guard enemies[index].health > 0 else { return }
        let passing = enemies[index].stats.defenses.passing(kind, weakening: enemies[index].affliction.currentWeakening)
        let damage = min(enemies[index].health, amount * passing)
        enemies[index].health -= damage
        enemies[index].sinceHurt = 0
        if let affliction {
            var affliction = affliction
            // Chefes não ficam parados.
            if enemies[index].stats.isBoss {
                affliction.stunTicks = 0
                affliction.slow /= 2
            }
            enemies[index].affliction.add(affliction)
        }
        if byHero { gainExperience(damage) }
    }

    mutating func hurtAll(
        around center: Place, radius: Double, _ amount: Double, _ kind: DamageKind, hitsAir: Bool,
        affliction: Affliction? = nil, byHero: Bool = false
    ) {
        for index in enemies.indices {
            guard hitsAir || !enemies[index].stats.isFlying else { continue }
            let gap = enemies[index].position.distance(to: center) - enemies[index].stats.radius * 0.5
            guard gap <= radius else { continue }
            hurt(index, amount, kind, affliction: affliction, byHero: byHero)
        }
    }

    mutating func gainExperience(_ amount: Double) {
        guard hero.level < HeroKind.topLevel else { return }
        hero.experience += amount
        while hero.level < HeroKind.topLevel, hero.experience >= HeroKind.experience(level: hero.level + 1) {
            hero.level += 1
            let stats = hero.stats
            fighters[0].maxHealth = stats.health
            fighters[0].damage = stats.damage
            fighters[0].armor = stats.armor
            if fighters[0].isStanding {
                fighters[0].health = stats.health
                show(.levelUp, at: fighters[0].position, life: 40)
            }
        }
    }

    mutating func clearFallen() {
        var hasFallen = false
        for index in enemies.indices where enemies[index].health <= 0 || enemies[index].hasLeaked {
            hasFallen = true
            let enemy = enemies[index]
            if enemy.health <= 0 {
                kills += 1
                gold += enemy.bounty
                show(.fall, at: enemy.position, size: enemy.stats.radius, life: 20)
                if enemy.bounty > 0 { show(.coins, at: enemy.position, size: Double(enemy.bounty), life: 40) }
                gainExperience(enemy.maxHealth * 0.12)
            } else {
                lives = max(0, lives - enemy.stats.lives)
                show(.leak, at: enemy.position, life: 40)
            }
        }
        if hasFallen { enemies.removeAll { $0.health <= 0 || $0.hasLeaked } }
    }
}
