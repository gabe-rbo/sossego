import DefenseKit

// MARK: Inimigos

extension ArraialState {
    private func fighterIndex(_ id: Int) -> Int? { id < 0 ? nil : fighters.firstIndex { $0.id == id } }
    private func enemyIndex(_ id: Int) -> Int? { id < 0 ? nil : enemies.firstIndex { $0.id == id } }

    mutating func moveEnemies() {
        let stage = stage
        for index in enemies.indices {
            let poison = enemies[index].affliction.tick()
            if poison > 0 { hurt(index, poison, .pure) }
            enemies[index].sinceHurt += 1
            enemies[index].cooldown = max(0, enemies[index].cooldown - 1)
            guard enemies[index].health > 0 else { continue }
            usePower(index)

            let holder = fighterIndex(enemies[index].holder)
            if let holder, fighters[holder].isStanding, fighters[holder].target == enemies[index].id,
               !enemies[index].isCharging {
                if !enemies[index].affliction.isStunned { strike(index, holder) }
                continue
            }
            enemies[index].holder = -1
            let speed = enemies[index].stats.speed * enemies[index].affliction.speedFactor / 60
            guard speed > 0 else { continue }
            enemies[index].distance += speed
            let route = stage.routes[enemies[index].route]
            enemies[index].position = route.point(at: enemies[index].distance, offset: enemies[index].offset)
            if enemies[index].distance >= route.length { enemies[index].hasLeaked = true }
        }
    }

    /// O golpe de um inimigo em quem o segura.
    private mutating func strike(_ index: Int, _ holder: Int) {
        let stats = enemies[index].stats
        guard enemies[index].cooldown == 0,
              enemies[index].position.distance(to: fighters[holder].position) < stats.radius + 0.75 else { return }
        let isHeavy = stats.isBoss || enemies[index].kind == .mapinguari
        enemies[index].cooldown = isHeavy ? 110 : 60
        if isHeavy {
            show(.quake, at: enemies[index].position, size: 1.1, life: 18)
            for other in fighters.indices
            where fighters[other].position.distance(to: enemies[index].position) < stats.radius + 0.9 {
                hurtFighter(other, stats.damage)
            }
        } else {
            hurtFighter(holder, stats.damage)
        }
    }

    private mutating func hurtFighter(_ index: Int, _ amount: Double) {
        guard fighters[index].isStanding else { return }
        if case .soldier(let spot, _) = fighters[index].role, towers[spot]?.path == .capoeira,
           random.chance(45, in: 100) { return }
        fighters[index].health -= amount * (1 - fighters[index].armor)
        fighters[index].sinceHurt = 0
        guard fighters[index].health <= 0 else { return }
        fighters[index].health = 0
        fighters[index].target = -1
        fighters[index].isMarching = false
        fighters[index].recovery = fighters[index].isHero ? 15 * 60 : 10 * 60
        show(.fall, at: fighters[index].position, size: 0.3, life: 20)
    }

    private mutating func usePower(_ index: Int) {
        let enemy = enemies[index]
        switch enemy.kind {
        case .lobisomem:
            if enemy.sinceHurt > 90 {
                enemies[index].health = min(enemy.maxHealth, enemy.health + enemy.maxHealth * 0.06 / 60)
            }
            return
        case .feiticeira, .cuca, .boitata: break
        default: return
        }
        guard !enemy.affliction.isStunned else { return }
        enemies[index].power -= 1
        guard enemies[index].power <= 0 else { return }
        switch enemy.kind {
        case .feiticeira:
            enemies[index].power = 150
            var healed = false
            for other in enemies.indices where other != index && enemies[other].health > 0 {
                let target = enemies[other]
                guard !target.stats.isBoss, target.health < target.maxHealth,
                      target.position.distance(to: enemy.position) < 2.2 else { continue }
                enemies[other].health = min(target.maxHealth, target.health + min(90, target.maxHealth * 0.15))
                healed = true
            }
            if healed { show(.heal, at: enemy.position, size: 2.2, life: 30) }
        case .cuca:
            enemies[index].power = 330
            for step in 0..<3 {
                spawn(.visagem, route: enemy.route, distance: enemy.distance + 0.5 * Double(step), isSummoned: true)
            }
            show(.glare, at: enemy.position, size: 1.2, life: 30)
        default:
            // O clarão: cega a torre de tiro mais próxima.
            enemies[index].power = 420
            let spots = stage.spots
            var near = -1
            var nearest = 5.0
            for (spot, tower) in towers.enumerated() {
                guard let tower, tower.kind != .barracks, tower.blindTicks == 0 else { continue }
                let gap = spots[spot].distance(to: enemy.position)
                if gap < nearest { (near, nearest) = (spot, gap) }
            }
            guard near >= 0 else { return }
            towers[near]?.blindTicks = 270
            show(.glare, at: enemy.position, to: spots[near], size: 1.2, life: 36)
        }
    }
}

// MARK: Guardas, vizinhos e herói

extension ArraialState {
    mutating func moveFighters() {
        for index in fighters.indices {
            fighters[index].cooldown = max(0, fighters[index].cooldown - 1)
            fighters[index].sinceHurt += 1
            if fighters[index].stay > 0 { fighters[index].stay -= 1 }
            guard fighters[index].isStanding else {
                recover(index)
                continue
            }
            // Descansado, cura um quinze avos por segundo.
            if fighters[index].sinceHurt > 180, fighters[index].target < 0 {
                fighters[index].health = min(
                    fighters[index].maxHealth, fighters[index].health + fighters[index].maxHealth / 15 / 60)
            }
            if fighters[index].isMarching { march(index) } else { fight(index) }
        }
        fighters.removeAll { $0.role == .villager && ($0.stay == 0 || !$0.isStanding) }
    }

    private mutating func recover(_ index: Int) {
        guard fighters[index].role != .villager else { return }
        fighters[index].recovery -= 1
        guard fighters[index].recovery <= 0 else { return }
        fighters[index].health = fighters[index].maxHealth
        fighters[index].sinceHurt = 0
        if case .soldier(let spot, _) = fighters[index].role {
            fighters[index].position = stage.spots[spot]
            fighters[index].isMarching = true
        } else {
            show(.levelUp, at: fighters[index].position, life: 40)
        }
    }

    private static let walk = 2.5 / 60

    private mutating func march(_ index: Int) {
        fighters[index].position = fighters[index].position.moved(toward: fighters[index].home, by: Self.walk)
        if fighters[index].position == fighters[index].home { fighters[index].isMarching = false }
    }

    /// Até onde ele sai do lugar para pegar um inimigo.
    private func reach(of fighter: Fighter) -> Double {
        fighter.isHero && hero.kind == .jaci ? 0.9 : 1.5
    }

    /// Escolhe quem enfrentar: primeiro quem passa livre, depois ajuda um companheiro.
    private mutating func seek(_ index: Int) {
        let fighter = fighters[index]
        let current = enemyIndex(fighter.target)
        if let current, enemies[current].health > 0, enemies[current].holder == fighter.id { return }
        let reach = reach(of: fighter)
        var best: (index: Int, isFree: Bool, score: Double)?
        for other in enemies.indices {
            let enemy = enemies[other]
            guard enemy.health > 0, !enemy.stats.isFlying, !enemy.isCharging,
                  enemy.position.distance(to: fighter.home) < reach + enemy.stats.radius else { continue }
            let isFree = !enemy.isHeld
            let score = isFree ? enemy.distance : -enemy.position.distance(to: fighter.position)
            if let best, best.isFree && !isFree || best.isFree == isFree && best.score >= score { continue }
            best = (other, isFree, score)
        }
        guard let best else {
            fighters[index].target = -1
            return
        }
        // Já ajudando alguém: só troca por um inimigo livre.
        if let current, enemies[current].health > 0, !best.isFree,
           enemies[current].position.distance(to: fighter.home) < reach + 0.8 { return }
        fighters[index].target = enemies[best.index].id
        if best.isFree { enemies[best.index].holder = fighter.id }
    }

    private mutating func fight(_ index: Int) {
        seek(index)
        let fighter = fighters[index]
        if case .soldier(let spot, _) = fighter.role, towers[spot]?.path == .cowhands { lasso(around: fighter) }
        guard let target = enemyIndex(fighter.target) else {
            if fighter.isHero, hero.stats.range > 0, shootAsHero(index) { return }
            fighters[index].position = fighter.position.moved(toward: fighter.home, by: Self.walk)
            return
        }
        // Quem segurava caiu ou saiu: assume o lugar.
        if !enemies[target].isHeld, !enemies[target].isCharging { enemies[target].holder = fighter.id }
        let stand = standing(index, against: enemies[target])
        fighters[index].position = fighter.position.moved(toward: stand, by: Self.walk)
        guard fighters[index].cooldown == 0,
              fighters[index].position.distance(to: enemies[target].position) < enemies[target].stats.radius + 0.7
        else { return }
        fighters[index].cooldown = fighter.interval
        fighters[index].strikes += 1
        if case .soldier(let spot, _) = fighter.role, towers[spot]?.path == .capoeira,
           fighters[index].strikes.isMultiple(of: 4) {
            show(.spin, at: fighter.position, size: 1.2, life: 18)
            hurtAll(around: fighter.position, radius: 1.2, fighter.damage * 1.5, .physical, hitsAir: false)
        } else {
            hurt(target, fighter.damage, .physical, byHero: fighter.isHero)
        }
    }

    /// Cada um fica de um lado do inimigo, para não se amontoarem.
    private func standing(_ index: Int, against enemy: Enemy) -> Place {
        let slot = switch fighters[index].role {
        case .hero: 0
        case .soldier(_, let slot): slot
        case .villager: 1 + fighters[index].id % 2
        }
        let ahead = stage.routes[enemy.route].heading(at: enemy.distance)
        let side = Place(-ahead.y, ahead.x)
        let gap = enemy.stats.radius + 0.34
        let lean: Double = slot == 0 ? 0 : slot == 1 ? 0.94 : -0.94
        let front: Double = slot == 0 ? 1 : 0.35
        return Place(
            enemy.position.x + (ahead.x * front + side.x * lean) * gap,
            enemy.position.y + (ahead.y * front + side.y * lean) * gap)
    }

    private mutating func lasso(around fighter: Fighter) {
        for index in enemies.indices {
            guard !enemies[index].stats.isFlying, enemies[index].position.distance(to: fighter.position) < 1.4
            else { continue }
            enemies[index].affliction.add(.slowing(enemies[index].stats.isBoss ? 0.15 : 0.4, ticks: 30))
        }
    }

    // MARK: Herói

    private mutating func shootAsHero(_ index: Int) -> Bool {
        let hero = hero.stats
        guard let target = pickTarget(from: fighters[index].position, range: hero.range, hitsAir: true, .first)
        else { return false }
        if fighters[index].cooldown == 0 {
            fighters[index].cooldown = fighters[index].interval
            shots.append(Shot(
                .arrow, from: fighters[index].position, to: enemies[target].position, target: enemies[target].id,
                speed: 11, damage: hero.damage, kind: .physical))
            gainExperience(hero.damage)
        }
        return true
    }

    mutating func useHeroSkill() -> Bool {
        let stats = hero.stats
        let center = fighters[0].position
        switch hero.kind {
        case .caipora:
            guard enemies.contains(where: { !$0.stats.isFlying && $0.position.distance(to: center) < 2.3 })
            else { return false }
            show(.whistle, at: center, size: 2.3, life: 36)
            hurtAll(around: center, radius: 2.3, stats.skillDamage, .pure, hitsAir: false,
                    affliction: .stunning(ticks: 150), byHero: true)
        case .jaci:
            var near: [(index: Int, gap: Double)] = []
            for index in enemies.indices {
                let gap = enemies[index].position.distance(to: center)
                if gap < 5 { near.append((index, gap)) }
            }
            near.sort { a, b in a.gap != b.gap ? a.gap < b.gap : a.index < b.index }
            guard !near.isEmpty else { return false }
            for step in 0..<12 {
                let enemy = enemies[near[step % near.count].index]
                let shift = Place(Double(step % 4) * 0.2 - 0.3, -0.4 - Double(step / 4) * 0.25)
                shots.append(Shot(
                    .arrow, from: center + shift,
                    to: enemy.position, target: enemy.id, speed: 9, damage: stats.skillDamage, kind: .pure))
            }
            gainExperience(stats.skillDamage * 8)
        }
        hero.skillCooldown = Int(stats.skillSeconds * 60)
        return true
    }
}

// MARK: Torres e tiros

extension ArraialState {
    private func pickTarget(
        from center: Place, range: Double, hitsAir: Bool, _ targeting: Targeting, except: [Int] = []
    ) -> Int? {
        var best: Targeting.Candidate?
        for index in enemies.indices {
            let enemy = enemies[index]
            guard enemy.health > 0, hitsAir || !enemy.stats.isFlying, !except.contains(index) else { continue }
            let gap = enemy.position.distance(to: center)
            guard gap <= range else { continue }
            let candidate = Targeting.Candidate(
                index: index, remaining: stage.routes[enemy.route].length - enemy.distance, health: enemy.health,
                distance: gap)
            if let best, !targeting.prefers(candidate, over: best) { continue }
            best = candidate
        }
        return best?.index
    }

    mutating func fireTowers() {
        let spots = stage.spots
        for spot in towers.indices {
            guard let tower = towers[spot], tower.kind != .barracks else { continue }
            if tower.blindTicks > 0 {
                towers[spot]?.blindTicks -= 1
                continue
            }
            if tower.cooldown > 0 {
                towers[spot]?.cooldown -= 1
                continue
            }
            guard !enemies.isEmpty else { continue }
            let stats = tower.stats(options.talents)
            guard let target = pickTarget(
                from: spots[spot], range: stats.range, hitsAir: stats.hitsAir, tower.targeting) else { continue }
            towers[spot]?.cooldown = Int((stats.interval * 60).rounded()) - 1
            fire(tower, stats, from: spots[spot], at: target)
        }
    }

    private mutating func fire(_ tower: Tower, _ stats: TowerStats, from spot: Place, at target: Int) {
        let enemy = enemies[target]
        let mouth = spot + Place(0, -0.7)
        func shot(_ look: ShotLook, _ speed: Double, damage: Double? = nil) -> Shot<ShotLook> {
            Shot(look, from: mouth, to: enemy.position, target: enemy.id, speed: speed,
                 damage: damage ?? stats.damage, kind: stats.damageKind, affliction: stats.affliction)
        }
        switch (tower.kind, tower.path) {
        case (.watch, .hunters):
            let isCritical = random.chance(1, in: 4)
            shots.append(shot(.heavyArrow, 15, damage: stats.damage * (isCritical ? 2.5 : 1)))
            if isCritical { show(.critical, at: enemy.position, life: 24) }
        case (.watch, .blowpipes): shots.append(shot(.dart, 13))
        case (.watch, _): shots.append(shot(.arrow, 11))
        case (.healer, .thunder): chain(from: mouth, at: target, stats)
        case (.healer, .prayer): shots.append(shot(.prayer, 8))
        case (.healer, _): shots.append(shot(.spark, 7))
        case (.mortar, .pestle):
            show(.quake, at: spot, size: stats.range, life: 26)
            hurtAll(around: spot, radius: stats.range, stats.damage, stats.damageKind, hitsAir: false,
                    affliction: stats.affliction)
        case (.mortar, .fireworks):
            var used: [Int] = []
            for step in 0..<stats.volley {
                let next = pickTarget(
                    from: spot, range: stats.range, hitsAir: true, tower.targeting, except: used) ?? target
                used.append(next)
                shots.append(Shot(
                    .rocket, from: mouth + Place(Double(step - 1) * 0.25, 0), to: enemies[next].position,
                    target: enemies[next].id, speed: 6 + Double(step) * 0.7, damage: stats.damage,
                    kind: .blast, splash: stats.splash))
            }
        case (.mortar, _):
            // A bomba vai aonde o inimigo vai estar.
            var bomb = Shot<ShotLook>(
                .bomb, from: mouth, to: enemy.position, speed: 5, damage: stats.damage, kind: .blast,
                splash: stats.splash, hitsAir: false)
            bomb.flight = 44
            if !enemy.isHeld {
                let speed = enemy.stats.speed * enemy.affliction.speedFactor
                bomb.aim = stage.routes[enemy.route].point(
                    at: enemy.distance + speed * Double(bomb.flight) / 60, offset: enemy.offset)
            }
            shots.append(bomb)
        case (.barracks, _): break
        }
    }

    /// O raio perde um quinto da força a cada salto.
    private mutating func chain(from mouth: Place, at first: Int, _ stats: TowerStats) {
        var used = [first]
        var origin = mouth
        var power = stats.damage
        while let current = used.last {
            show(.zap, at: origin, to: enemies[current].position, life: 12)
            origin = enemies[current].position
            hurt(current, power, .magic)
            power *= 0.8
            guard used.count < stats.volley,
                  let next = pickTarget(from: origin, range: 1.9, hitsAir: true, .nearest, except: used) else { break }
            used.append(next)
        }
    }

    mutating func landShots() {
        guard !shots.isEmpty else { return }
        for index in shots.indices {
            shots[index].age += 1
            let target = enemyIndex(shots[index].target)
            if let target { shots[index].aim = enemies[target].position }
            guard shots[index].hasLanded else { continue }
            let shot = shots[index]
            if shot.splash > 0 {
                show(.blast, at: shot.aim, size: shot.splash, life: 18)
                hurtAll(around: shot.aim, radius: shot.splash, shot.damage, shot.kind, hitsAir: shot.hitsAir,
                        affliction: shot.affliction)
            } else if let target {
                hurt(target, shot.damage, shot.kind, affliction: shot.affliction)
            }
        }
        shots.removeAll(where: \.hasLanded)
    }

    mutating func dropBolts() {
        guard !bolts.isEmpty else { return }
        for index in bolts.indices {
            bolts[index].delay -= 1
            guard bolts[index].delay == 0 else { continue }
            show(.bolt, at: bolts[index].position, size: Self.boltRadius, life: 20)
            hurtAll(around: bolts[index].position, radius: Self.boltRadius, boltDamage, .pure, hitsAir: true)
        }
        bolts.removeAll { $0.delay <= 0 }
    }
}
