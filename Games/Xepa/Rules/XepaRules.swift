import DefenseKit
import SuiteCore

public enum XepaInput: Codable, Equatable, Sendable {
    /// Para onde andar. Zero para.
    case steer(Place)
    /// Escolhe a oferta de índice dado.
    case choose(Int)
    /// Troca todas as ofertas, se ainda há trocas.
    case swap
}

public enum XepaRules: RealtimeRules {
    public typealias Options = XepaOptions
    public typealias State = XepaState
    public typealias Input = XepaInput

    public static let rulesVersion = 1
    public static let defaultOptions = XepaOptions()

    public static func newGame(options: XepaOptions, seed: UInt64) -> XepaState {
        let power = Power(options, [])
        return XepaState(
            options: options, random: SeededGenerator(seed: seed), hero: Hero(health: power.maxHealth), power: power,
            arms: [Owned(kind: options.hero.arm)], swaps: 2 + options.level(of: .swap),
            revivals: options.level(of: .credit))
    }

    public static func status(of state: XepaState) -> GameStatus {
        if state.hero.health <= 0 { return .finished(state.hasBeatenBoss ? .solved : .lost) }
        return state.hasBeatenBoss && state.options.mode == .classic ? .finished(.solved) : .playing
    }

    public static func apply(_ input: XepaInput, to state: inout XepaState) -> Bool {
        switch input {
        case .steer(let way):
            guard way.x.isFinite, way.y.isFinite else { return false }
            state.steering = way.length < 0.05 ? .zero : way.direction
        case .choose(let index):
            guard state.offers.indices.contains(index) else { return false }
            state.take(state.offers[index])
            state.offers = []
            state.offerIfDue()
        case .swap:
            guard state.isChoosing, state.swaps > 0 else { return false }
            state.swaps -= 1
            state.offers = state.drawOffers()
        }
        return true
    }

    public static func tick(_ state: inout XepaState) {
        // A escolha para o tempo: ninguém apanha lendo uma carta.
        guard !state.isChoosing else { return }
        state.tick += 1
        state.moveHero()
        state.bringMobs()
        state.moveMobs()
        let crowd = Crowd(state.mobs, around: state.hero.position)
        state.useArms(crowd)
        state.moveMissiles(crowd)
        state.burnPuddles(crowd)
        state.clearFallen()
        state.gather()
        state.age()
        state.offerIfDue()
    }
}

// MARK: Herói

extension XepaState {
    mutating func moveHero() {
        hero.isWalking = steering != .zero
        if hero.isWalking {
            hero.heading = steering
            hero.position = options.venue.clamped(hero.position + steering * (power.speed / 60), margin: 0.5)
        }
        hero.health = min(power.maxHealth, hero.health + power.regrowth / 60)
        if hero.flash > 0 { hero.flash -= 1 }
        if hero.grace > 0 { hero.grace -= 1 }
    }

    mutating func hurtHero(_ damage: Double) {
        // Cercado, ele apanha no máximo cinco vezes por segundo: dá tempo de sair.
        guard hero.grace == 0, hero.health > 0, tick >= nextHurt else { return }
        nextHurt = tick + 12
        hero.health -= max(1, damage - power.armor)
        hero.flash = 10
        guard hero.health <= 0 else { return }
        hero.health = 0
        guard revivals > 0 else { return }
        revivals -= 1
        hero.health = power.maxHealth / 2
        hero.grace = 150
        show(.flash, at: hero.position, size: 6, life: 30)
        for index in mobs.indices where !mobs[index].kind.isBoss {
            let way = mobs[index].position - hero.position
            if way.length < 7 { mobs[index].push = way.direction * 0.35 }
        }
    }
}

// MARK: Bichados

extension XepaState {
    mutating func bringMobs() {
        if tick % 60 == 0, let event = Timeline.event(second: seconds, mode: options.mode) {
            switch event {
            case .giant(let kind): enter(kind, at: doorway(), isGiant: true)
            case .boss(let kind): enter(kind, at: doorway())
            case .ring(let kind, let count):
                for step in 0..<count {
                    let place = hero.position + Turn.direction(step * Turn.full / count) * 9.5
                    if options.venue.contains(place) { enter(kind, at: place) }
                }
            }
        }
        let phase = Timeline.phase(minute)
        guard tick % phase.interval == 0 else { return }
        let room = min(230, phase.crowd * options.difficulty.crowd * options.venue.crowd) - Double(mobs.count)
        guard room > 0 else { return }
        // Quem limpa a tela depressa recebe mais gente, e mais sementes.
        let batch = min(Int(room.rounded(.up)), room > phase.crowd / 2 ? phase.batch * 2 : phase.batch)
        let total = phase.mix.reduce(0) { $0 + $1.1 }
        for _ in 0..<batch {
            var pick = random.int(below: total)
            let kind = phase.mix.first { pick -= $0.1; return pick < 0 }!.0
            enter(kind, at: doorway())
        }
    }

    /// Um lugar logo fora da tela, dentro do terreno.
    mutating func doorway() -> Place {
        let half = Self.view / 2 + Place(1.2, 1.2)
        var place = hero.position
        for _ in 0..<16 {
            let along = fraction() * 2 - 1, side = random.int(below: 4)
            // Lados maiores recebem mais gente.
            let tall = random.chance(2, in: 5)
            place = hero.position + (tall
                ? Place(side < 2 ? half.x : -half.x, along * half.y) : Place(along * half.x, side < 2 ? half.y : -half.y))
            if options.venue.contains(place) { return place }
        }
        // No canto de um lugar fechado: a parede mais longe do herói.
        let bounds = options.venue.bounds
        let far = Place(hero.position.x > 0 ? -half.x : half.x, (fraction() * 2 - 1) * (bounds.y ?? half.y))
        return options.venue.clamped(Place(hero.position.x + far.x, far.y), margin: 0.6)
    }

    mutating func enter(_ kind: MobKind, at place: Place, isGiant: Bool = false) {
        let stats = kind.stats
        let health = (stats.health * Timeline.health(second: seconds) * (isGiant ? 16 : 1)
            * (kind.isBoss ? 1 / (1 + 0.12 * Double(seconds) / 60) : 1)
            * options.difficulty.health * options.venue.health).rounded()
        var mob = Mob(id: newID(), kind: kind, isGiant: isGiant, position: place, health: health, maxHealth: health)
        mob.rest = 30 + random.int(below: 90)
        mobs.append(mob)
    }

    mutating func moveMobs() {
        let crowd = Crowd(mobs, around: hero.position)
        let half = Self.view / 2 + Place(5, 5)
        for index in mobs.indices {
            var mob = mobs[index]
            let stats = mob.kind.stats
            var gap = hero.position - mob.position
            // Quem ficou para trás volta pela frente.
            if abs(gap.x) > half.x || abs(gap.y) > half.y {
                mob.position = doorway()
                gap = hero.position - mob.position
            }
            let distance = gap.length
            if mob.rest > 0 { mob.rest -= 1 }
            if mob.flash > 0 { mob.flash -= 1 }
            if mob.coconutRest > 0 { mob.coconutRest -= 1 }
            if mob.fishRest > 0 { mob.fishRest -= 1 }
            var speed = stats.speed / 60
            if mob.slowTicks > 0 {
                mob.slowTicks -= 1
                speed *= mob.kind.isBoss ? 0.8 : 0.55
            }
            switch mob.kind {
            case .eggplant, .pumpkin, .jackfruit:
                // Para, avisa e investe em linha reta.
                if mob.dash > 0 {
                    mob.dash -= 1
                    speed *= mob.kind == .eggplant ? 4.2 : 3.6
                    if mob.dash == 0 { mob.rest = mob.kind == .jackfruit ? 150 : 200 }
                } else if mob.dash < 0 {
                    mob.dash += 1
                    speed = 0
                    if mob.dash == 0 { mob.dash = mob.kind == .eggplant ? 34 : 46 }
                } else {
                    mob.heading = gap.direction
                    if mob.rest == 0, distance < 8 {
                        if mob.kind == .jackfruit, random.chance(1, in: 2) {
                            for step in 0..<12 {
                                missiles.append(Missile(
                                    look: .chunk, position: mob.position, velocity: Turn.direction(step * Turn.full / 12 + tick) * 0.075,
                                    damage: damage(of: mob) * 0.6, life: 170, size: 0.35))
                            }
                            mob.rest = 130
                        } else {
                            mob.dash = mob.kind == .eggplant ? -28 : -42
                        }
                    }
                }
            case .corn:
                mob.heading = gap.direction
                if distance < 6.5 { speed *= distance < 5 ? -0.5 : 0 }
                if mob.rest == 0, distance < 9 {
                    mob.rest = 170
                    missiles.append(Missile(
                        look: .kernel, position: mob.position, velocity: gap.direction * 0.085, damage: damage(of: mob), life: 150, size: 0.22))
                }
            default: mob.heading = gap.direction
            }
            var step = mob.heading * speed
            // Não se amontoam: cada um cede a quem está encostado.
            if !mob.kind.isBoss {
                var crush = Place.zero
                crowd.visit(mobs, near: mob.position, radius: 0) { other in
                    guard other != index else { return }
                    let away = mob.position - mobs[other].position
                    let overlap = (mob.radius + mobs[other].radius) * 0.85 - away.length
                    if overlap > 0 { crush += (away == .zero ? Turn.direction(mob.id * 37) : away.direction) * overlap }
                }
                step += crush * 0.12
            }
            step += mob.push
            mob.push *= 0.82
            mob.position = options.venue.clamped(mob.position + step, margin: 0.3)
            if distance < mob.radius + 0.38 { touch(&mob) }
            mobs[index] = mob
        }
    }

    private func damage(of mob: Mob) -> Double {
        mob.kind.stats.damage * (mob.isGiant ? 1.8 : 1) * Timeline.damage(second: seconds) * options.difficulty.damage
    }

    /// Encostar dói, mas cada um só bate de tempos em tempos.
    private mutating func touch(_ mob: inout Mob) {
        guard tick >= mob.nextBite else { return }
        mob.nextBite = tick + 40
        hurtHero(damage(of: mob))
    }
}

// MARK: Armas

extension XepaState {
    mutating func hit(_ index: Int, _ damage: Double, by arm: Arm, from source: Place, push: Double = 0) {
        guard mobs[index].health > 0 else { return }
        let dealt = min(mobs[index].health, damage * power.might)
        mobs[index].health -= damage * power.might
        mobs[index].flash = 6
        tally[Self.slot[arm]!] += dealt
        let light = mobs[index].kind.stats.lightness * (mobs[index].isGiant ? 0.2 : 1)
        if push > 0, light > 0 {
            mobs[index].push = (mobs[index].position - source).direction * (push * light)
            if mobs[index].dash < 0 { mobs[index].dash = 0 }
        }
    }

    static let slot = Dictionary(uniqueKeysWithValues: Arm.allCases.enumerated().map { ($1, $0) })

    /// Quem está na tela, do mais perto ao mais longe.
    private func visible(_ crowd: Crowd, within radius: Double) -> [Int] {
        let half = Self.view / 2
        var found: [(index: Int, gap: Double)] = []
        for index in crowd.near(mobs, hero.position, radius) {
            let gap = mobs[index].position - hero.position
            if abs(gap.x) < half.x, abs(gap.y) < half.y { found.append((index, gap.length)) }
        }
        found.sort { $0.gap != $1.gap ? $0.gap < $1.gap : $0.index < $1.index }
        return found.map(\.index)
    }

    mutating func useArms(_ crowd: Crowd) {
        spin = (spin + Self.spinStep) % Turn.full
        for slot in arms.indices {
            let kind = arms[slot].kind, level = arms[slot].level
            let stats = kind.stats(level: level)
            let isSpecial = level == Arm.special
            if arms[slot].active > 0 { arms[slot].active -= 1 }
            if kind == .coconut { swingCoconuts(crowd, stats, isActive: arms[slot].active > 0 || isSpecial) }
            if arms[slot].rest > 0 {
                arms[slot].rest -= 1
                continue
            }
            var hasFired = true
            switch kind {
            case .tomato:
                let targets = visible(crowd, within: 11)
                hasFired = !targets.isEmpty
                for shot in 0..<stats.count where hasFired {
                    // Sobrando tomates, os outros abrem um leque em volta do alvo.
                    let aim = mobs[targets[shot % targets.count]].position - hero.position
                    let spread = shot / targets.count
                    let way = Turn.rotated(aim.direction, by: (spread + 1) / 2 * (spread.isMultiple(of: 2) ? 45 : -45))
                    missiles.append(Missile(
                        look: .tomato, position: hero.position, velocity: way * 0.19, damage: stats.damage, life: 70, size: 0.24,
                        pierce: stats.extra, splash: stats.size * power.area))
                }
            case .broom: sweep(crowd, stats, isSpecial: isSpecial)
            case .coconut: arms[slot].active = Int(Double(stats.extra) * power.area.squareRoot())
            case .oil:
                let targets = visible(crowd, within: 8)
                hasFired = !targets.isEmpty
                for _ in 0..<stats.count where hasFired {
                    puddles.append(Puddle(
                        position: mobs[targets[random.int(below: targets.count)]].position, radius: stats.size * power.area,
                        damage: stats.damage, life: stats.extra, isSpecial: isSpecial))
                }
            case .shout:
                let radius = stats.size * power.area
                crowd.visit(mobs, near: hero.position, radius: radius) { index in
                    hit(index, stats.damage, by: .shout, from: hero.position, push: 0.08)
                    if isSpecial { mobs[index].slowTicks = 40 }
                }
                show(.ring, at: hero.position, size: radius, life: 18)
            case .pineapple:
                let targets = visible(crowd, within: 9)
                hasFired = !targets.isEmpty
                for _ in 0..<stats.count where hasFired {
                    let aim = mobs[targets[random.int(below: targets.count)]].position
                    missiles.append(Missile(
                        look: .pineapple, position: hero.position, velocity: (aim - hero.position) / 40, damage: stats.damage, life: 40,
                        size: stats.size * power.area, pierce: isSpecial ? 1 : 0))
                }
            case .fish:
                let targets = visible(crowd, within: 10)
                let way = targets.first.map { (mobs[$0].position - hero.position).direction } ?? hero.heading
                for shot in 0..<stats.count {
                    missiles.append(Missile(
                        look: .fish, position: hero.position, velocity: Turn.rotated(way, by: shot * Turn.full / stats.count) * 0.23,
                        damage: stats.damage, life: 150, size: stats.size * power.area))
                }
            case .pigeon:
                var targets = visible(crowd, within: 14)
                hasFired = !targets.isEmpty
                for _ in 0..<stats.count where !targets.isEmpty {
                    let target = targets.remove(at: random.int(below: targets.count))
                    let place = mobs[target].position
                    show(.peck, at: place, size: stats.size, life: 20)
                    crowd.visit(mobs, near: place, radius: stats.size * power.area * 0.7) { hit($0, stats.damage, by: .pigeon, from: place) }
                }
            }
            // Sem ninguém por perto, tenta de novo logo.
            arms[slot].rest = hasFired ? max(6, Int(Double(stats.interval) * power.pace)) : 8
        }
    }

    private mutating func swingCoconuts(_ crowd: Crowd, _ stats: Arm.Stats, isActive: Bool) {
        guard isActive else { return }
        for place in coconuts() {
            crowd.visit(mobs, near: place, radius: 0.42) { index in
                guard mobs[index].coconutRest == 0 else { return }
                mobs[index].coconutRest = 26
                hit(index, stats.damage, by: .coconut, from: hero.position, push: 0.19)
            }
        }
    }

    private mutating func sweep(_ crowd: Crowd, _ stats: Arm.Stats, isSpecial: Bool) {
        let radius = stats.size * power.area
        var struck = 0
        let nearest = crowd.near(mobs, hero.position, radius).min {
            (mobs[$0].position.distance(to: hero.position), $0) < (mobs[$1].position.distance(to: hero.position), $1)
        }
        // Mira em quem está mais perto; sem ninguém, varre para onde ele anda.
        let aim = nearest.map { (mobs[$0].position - hero.position).direction } ?? hero.heading
        crowd.visit(mobs, near: hero.position, radius: radius) { index in
            let gap = mobs[index].position - hero.position
            let way = gap.direction
            let facing = way.x * aim.x + way.y * aim.y
            guard isSpecial || gap.length < mobs[index].radius + 0.6 || facing > 0.35 || stats.count > 1 && facing < -0.35 else { return }
            hit(index, stats.damage, by: .broom, from: hero.position, push: 0.2)
            struck += 1
        }
        if isSpecial {
            hero.health = min(power.maxHealth, hero.health + min(3, Double(struck) * 0.25))
            show(.spin, at: hero.position, size: radius, life: 14, heading: aim)
        } else {
            show(.sweep, at: hero.position, size: radius, life: 12, heading: aim)
            if stats.count > 1 { show(.sweep, at: hero.position, size: radius, life: 12, heading: -aim) }
        }
    }

    mutating func moveMissiles(_ crowd: Crowd) {
        guard !missiles.isEmpty else { return }
        var fresh: [Missile] = []
        for index in missiles.indices {
            var shot = missiles[index]
            shot.age += 1
            switch shot.look {
            case .kernel, .chunk:
                shot.position += shot.velocity
                if shot.position.distance(to: hero.position) < shot.size + 0.32 {
                    hurtHero(shot.damage)
                    shot.age = shot.life
                }
            case .tomato, .thorn:
                shot.position += shot.velocity
                var target: Int?
                crowd.visit(mobs, near: shot.position, radius: shot.size) { other in
                    if mobs[other].health > 0, mobs[other].id != shot.last, target.map({ other < $0 }) ?? true { target = other }
                }
                guard let target else { break }
                shot.last = mobs[target].id
                let arm: Arm = shot.look == .thorn ? .pineapple : .tomato
                hit(target, shot.damage, by: arm, from: shot.position - shot.velocity, push: 0.06)
                if shot.splash > 0 {
                    show(.burst, at: shot.position, size: shot.splash)
                    crowd.visit(mobs, near: shot.position, radius: shot.splash) { other in
                        if other != target { hit(other, shot.damage * 0.7, by: arm, from: shot.position, push: 0.05) }
                    }
                }
                shot.pierce -= 1
                if shot.pierce < 0 { shot.age = shot.life }
            case .pineapple:
                shot.position += shot.velocity
                guard shot.age >= shot.life else { break }
                show(.burst, at: shot.position, size: shot.size, life: 20)
                crowd.visit(mobs, near: shot.position, radius: shot.size) { hit($0, shot.damage, by: .pineapple, from: shot.position, push: 0.12) }
                if shot.pierce > 0 {
                    for step in 0..<8 {
                        fresh.append(Missile(
                            look: .thorn, position: shot.position, velocity: Turn.direction(step * Turn.full / 8 + tick) * 0.2,
                            damage: shot.damage * 0.35, life: 28, size: 0.25, pierce: 2))
                    }
                }
            case .fish:
                // Perde força, vira e volta para a mão.
                if shot.age < 44 {
                    shot.velocity *= 0.965
                } else {
                    let home = hero.position - shot.position
                    shot.velocity = home.direction * min(0.3, 0.05 + Double(shot.age - 44) * 0.008)
                    if home.length < 0.6 { shot.age = shot.life }
                }
                shot.position += shot.velocity
                crowd.visit(mobs, near: shot.position, radius: shot.size) { other in
                    guard mobs[other].fishRest == 0 else { return }
                    mobs[other].fishRest = 16
                    hit(other, shot.damage, by: .fish, from: shot.position - shot.velocity, push: 0.07)
                }
            }
            missiles[index] = shot
        }
        missiles.removeAll { $0.age >= $0.life }
        missiles += fresh
        if missiles.count > 160 { missiles.removeFirst(missiles.count - 160) }
    }

    mutating func burnPuddles(_ crowd: Crowd) {
        for index in puddles.indices {
            puddles[index].age += 1
            guard puddles[index].age % 20 == 1 else { continue }
            let puddle = puddles[index]
            crowd.visit(mobs, near: puddle.position, radius: puddle.radius * 0.95) { other in
                hit(other, puddle.damage, by: .oil, from: puddle.position)
                if puddle.isSpecial { mobs[other].slowTicks = 30 }
            }
        }
        puddles.removeAll { $0.age >= $0.life }
    }
}

// MARK: Quedas e coletas

extension XepaState {
    mutating func clearFallen() {
        guard mobs.contains(where: { $0.health <= 0 }) else { return }
        let gone = mobs.filter { $0.health <= 0 }
        mobs.removeAll { $0.health <= 0 }
        for mob in gone {
            kills += 1
            let value = mob.kind.stats.seeds * (mob.isGiant ? 8 : 1)
            score += value * 10
            show(.juice(mob.kind), at: mob.position, size: mob.radius, life: 18)
            drop(value, at: mob.position)
            if mob.isGiant || mob.kind.isBoss {
                pickups.append(Pickup(kind: .crate, position: options.venue.clamped(mob.position, margin: 0.8)))
                coinCents += Int(500 * power.greed)
            }
            if mob.kind == .jackfruit { hasBeatenBoss = true }
            let chance = random.int(below: 1000)
            let luck = 10 + power.luck
            let extra: Pickup.Kind? = chance < 5 * luck / 10 ? .pastel : chance < 7 * luck / 10 ? .whistle
                : chance < 9 * luck / 10 ? .firecracker : chance < 34 * luck / 10 ? .coin : nil
            if let extra, pickups.count < 40 { pickups.append(Pickup(kind: extra, position: mob.position)) }
        }
    }

    private mutating func drop(_ value: Int, at place: Place) {
        // Chão cheio: junta com a semente mais perto, para não pesar.
        if seeds.count >= 220, let near = seeds.indices.min(by: { seeds[$0].position.distance(to: place) < seeds[$1].position.distance(to: place) }) {
            seeds[near].value += value
        } else {
            seeds.append(Seed(position: options.venue.clamped(place, margin: 0.4), value: value))
        }
    }

    mutating func gather() {
        var gained = 0
        for index in seeds.indices {
            let gap = hero.position - seeds[index].position
            let distance = gap.length
            if !seeds[index].isPulled, distance < power.pull { seeds[index].isPulled = true }
            guard seeds[index].isPulled else { continue }
            if distance < 0.5 {
                gained += seeds[index].value
                seeds[index].value = 0
            } else {
                seeds[index].position += gap.direction * min(distance, 0.2)
            }
        }
        if gained > 0 {
            seeds.removeAll { $0.value == 0 }
            growCents += Double(gained) * power.growth
            let whole = Int(growCents)
            growCents -= Double(whole)
            seedsHeld += whole
            while seedsHeld >= seedsNeeded {
                seedsHeld -= seedsNeeded
                level += 1
                pendingLevels += 1
            }
        }
        for index in pickups.indices.reversed() where pickups[index].position.distance(to: hero.position) < 0.95 {
            let kind = pickups.remove(at: index).kind
            switch kind {
            case .pastel: heal(30)
            case .whistle: for index in seeds.indices { seeds[index].isPulled = true }
            case .firecracker:
                show(.flash, at: hero.position, size: 16, life: 24)
                for index in mobs.indices where !mobs[index].kind.isBoss && mobs[index].position.distance(to: hero.position) < 14 {
                    mobs[index].health -= mobs[index].isGiant ? mobs[index].maxHealth * 0.2 : mobs[index].maxHealth
                }
            case .coin: coinCents += Int(100 * power.greed)
            case .crate: openCrate()
            }
        }
    }

    mutating func heal(_ amount: Double) {
        hero.health = min(power.maxHealth, hero.health + amount)
        show(.heal, at: hero.position, size: 1, life: 30)
    }

    mutating func age() {
        for index in effects.indices { effects[index].age += 1 }
        effects.removeAll { $0.age >= $0.life }
        if foundTicks > 0 {
            foundTicks -= 1
            if foundTicks == 0 { found = nil }
        }
    }
}

// MARK: Escolhas

extension XepaState {
    mutating func offerIfDue() {
        guard offers.isEmpty, pendingLevels > 0, hero.health > 0 else { return }
        pendingLevels -= 1
        offers = drawOffers()
    }

    /// Tudo o que ainda pode melhorar, com o peso de cada um no sorteio.
    private var pool: [(offer: Offer, weight: Int)] {
        var pool: [(Offer, Int)] = []
        for own in arms where own.level < Arm.topLevel { pool.append((.arm(own.kind, level: own.level + 1), 5)) }
        for own in gear where own.level < Gear.topLevel { pool.append((.gear(own.kind, level: own.level + 1), 4)) }
        if arms.count < Self.slots {
            for kind in Arm.allCases where !arms.contains(where: { $0.kind == kind }) { pool.append((.arm(kind, level: 1), 3)) }
        }
        if gear.count < Self.slots {
            for kind in Gear.allCases where !gear.contains(where: { $0.kind == kind }) { pool.append((.gear(kind, level: 1), 3)) }
        }
        return pool
    }

    mutating func drawOffers() -> [Offer] {
        var pool = pool
        var drawn: [Offer] = []
        let count = 3 + (random.int(below: 10) < power.luck * 2 ? 1 : 0)
        while drawn.count < count, !pool.isEmpty {
            var pick = random.int(below: pool.reduce(0) { $0 + $1.weight })
            let index = pool.firstIndex { pick -= $0.weight; return pick < 0 }!
            drawn.append(pool.remove(at: index).offer)
        }
        return drawn.isEmpty ? [.snack, .coins] : drawn
    }

    mutating func take(_ offer: Offer) {
        switch offer {
        case .arm(let kind, let level):
            if let index = arms.firstIndex(where: { $0.kind == kind }) {
                arms[index].level = level
            } else {
                arms.append(Owned(kind: kind))
            }
        case .gear(let kind, let level):
            if let index = gear.firstIndex(where: { $0.kind == kind }) {
                gear[index].level = level
            } else {
                gear.append(Owned(kind: kind))
            }
            let old = power.maxHealth
            power = Power(options, gear)
            // Vida máxima nova já vem cheia.
            hero.health += max(0, power.maxHealth - old)
        case .snack: heal(40)
        case .coins: coinCents += 1500
        }
    }

    /// A arma pronta para virar especial: nível 6, com o apetrecho dela.
    public func isRipe(_ arm: Owned<Arm>) -> Bool {
        arm.level == Arm.topLevel && gear.contains { $0.kind == arm.kind.partner }
    }

    mutating func openCrate() {
        let prize: Offer
        if let ripe = arms.first(where: isRipe) {
            prize = .arm(ripe.kind, level: Arm.special)
        } else {
            // Só melhora o que ele já tem.
            let owned = pool.map(\.offer).filter { ($0.level ?? 0) > 1 }
            prize = random.element(of: owned) ?? .coins
        }
        take(prize)
        (found, foundTicks) = (prize, 210)
        show(.flash, at: hero.position, size: 3, life: 24)
    }
}
