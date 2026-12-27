import DefenseKit
import Foundation
import SuiteCore
@testable import ArraialRules

/// Jogadores automáticos, para medir o equilíbrio das fases sem tela.
struct Bot {
    enum Style: Equatable {
        /// Constrói ao acaso e não usa herói nem poderes.
        case naive
        /// Escolhe bem o que construir e usa os poderes sem capricho.
        case sensible
        /// Também leva o herói aonde aperta e mira melhor.
        case strong
        /// Como o sensato, mas só com um tipo de torre.
        case only(TowerKind)
        /// Não constrói nada.
        case idle
    }

    let style: Style
    var random: SeededGenerator
    /// Quantas entradas cada ponto alcança, e quanto, por rota.
    private let coverageByRoute: [[Double]]

    init(_ style: Style, stage: Stage, seed: UInt64) {
        self.style = style
        random = SeededGenerator(seed: seed ^ 0xB07)
        coverageByRoute = stage.spots.map { spot in
            stage.routes.map { route in
                Double(route.samples.count { $0.distance(to: spot) < 3.4 && $0.x >= 0 && $0.y >= 0 }) * 0.05
            }
        }
    }

    static func play(
        _ options: ArraialOptions, _ style: Style, seed: UInt64, maxTicks: Int = 60 * 60 * 25,
        scale: Double? = nil, watch: (ArraialState) -> Void = { _ in }
    ) -> ArraialState {
        var state = ArraialRules.newGame(options: options, seed: seed)
        if let scale { state.healthScale = scale }
        var bot = Bot(style, stage: state.stage, seed: seed)
        while !ArraialRules.status(of: state).isFinished, state.tick < maxTicks {
            if state.tick.isMultiple(of: 20) { bot.act(&state) }
            ArraialRules.tick(&state)
            watch(state)
        }
        return state
    }

    mutating func act(_ state: inout ArraialState) {
        switch style {
        case .idle: _ = ArraialRules.apply(.callWave, to: &state)
        case .naive:
            naiveBuild(&state)
            if state.wave == 0 { _ = ArraialRules.apply(.callWave, to: &state) }
        case .sensible, .strong, .only:
            while let input = bestPurchase(state), ArraialRules.apply(input, to: &state) {}
            if state.wave == 0 { _ = ArraialRules.apply(.callWave, to: &state) }
            if case .only = style {} else { usePowers(&state) }
            if style == .strong { leadHero(&state) }
        }
    }

    private mutating func naiveBuild(_ state: inout ArraialState) {
        // Pensa de vez em quando, e escolhe sem critério.
        guard random.chance(1, in: 12) else { return }
        let spot = random.int(below: state.towers.count)
        let input: ArraialInput
        if let tower = state.towers[spot] {
            input = tower.needsPath
                ? .choosePath(spot: spot, tower.kind.paths[random.int(below: 2)]) : .upgrade(spot: spot)
        } else {
            input = .build(spot: spot, TowerKind.allCases[random.int(below: 4)])
        }
        _ = ArraialRules.apply(input, to: &state)
    }

    /// Dano por segundo de uma torre contra um grupo da onda.
    private func power(_ stats: TowerStats, _ kind: TowerKind, against group: Stage.Group) -> Double {
        let enemy = group.kind.stats
        if kind == .barracks {
            guard !enemy.isFlying else { return 0 }
            // Segurar vale mais que ferir: conta a vida da guarda como dano que as torres ganham.
            return (stats.guardHealth / 14 / (1 - stats.guardArmor) + stats.damage * 1.5)
                * (group.kind == .mula ? 0.5 : 1)
        }
        guard stats.hitsAir || !enemy.isFlying else { return 0 }
        let crowd = stats.splash > 0
            ? min(4, 1 + stats.splash * 50 / Double(group.spacing) / enemy.speed) : 1
        let volley = stats.volley == 4 ? min(2.6, 1 + 60 / Double(group.spacing) / enemy.speed) : Double(stats.volley)
        let poison = stats.affliction.poison * 60 * 1.5
        return stats.damage * volley * crowd / stats.interval * enemy.defenses.passing(stats.damageKind) + poison
    }

    /// Compra o que mais ajuda contra as próximas ondas, com retorno decrescente para defesas repetidas.
    private func bestPurchase(_ state: ArraialState) -> ArraialInput? {
        let first = max(0, state.wave - 1)
        let last = min(state.totalWaves, max(state.wave, 1) + 2)
        let groups = state.stage.waves[first..<last].flatMap { $0 }
        let talents = state.options.talents
        func supply(_ spot: Int, _ kind: TowerKind, level: Int, path: TowerPath?) -> [Double] {
            let stats = kind.stats(level: level, path: path, talent: talents[kind.talent])
            return groups.map { group in
                let reach = kind == .barracks ? 4.5 : coverageByRoute[spot][group.route] * stats.range / 3.4
                return power(stats, kind, against: group) * reach
            }
        }
        var total = Array(repeating: 12.0, count: groups.count)
        var each: [Int: [Double]] = [:]
        for (spot, tower) in state.towers.enumerated() {
            guard let tower else { continue }
            each[spot] = supply(spot, tower.kind, level: tower.level, path: tower.path)
            for index in groups.indices { total[index] += each[spot]![index] }
        }
        // O que conta é quanta vida passa por segundo.
        let demand = groups.map { group in
            let stats = group.kind.stats
            return stats.health * stats.speed * Double(stats.lives)
                * Double(group.count).squareRoot() / (Double(group.spacing) / 60).squareRoot()
        }
        func gain(_ new: [Double], replacing old: [Double]?) -> Double {
            groups.indices.reduce(0) { sum, index in
                let before = total[index]
                let after = before + new[index] - (old?[index] ?? 0)
                return sum + demand[index] * log(max(after, 1) / before)
            }
        }
        var offers: [(input: ArraialInput, price: Int, score: Double)] = []
        let kinds: [TowerKind] = if case .only(let kind) = style { [kind] } else { TowerKind.allCases }
        for spot in state.towers.indices {
            if let tower = state.towers[spot] {
                guard let price = tower.upgradePrice else { continue }
                let paths: [TowerPath?] = tower.needsPath ? tower.kind.paths : [tower.path]
                for path in paths {
                    let new = supply(spot, tower.kind, level: tower.level + 1, path: path)
                    let input: ArraialInput = tower.needsPath ? .choosePath(spot: spot, path!) : .upgrade(spot: spot)
                    offers.append((input, price, gain(new, replacing: each[spot]) / Double(price)))
                }
            } else {
                for kind in kinds {
                    let price = kind.price(level: 1)
                    offers.append((.build(spot: spot, kind), price,
                                   gain(supply(spot, kind, level: 1, path: nil), replacing: nil) / Double(price)))
                }
            }
        }
        guard let top = offers.map(\.score).max() else { return nil }
        // Não espera juntar para a melhor compra se outra quase tão boa já cabe.
        let best = offers.filter { $0.price <= state.gold && $0.score >= top * 0.65 }.max { $0.score < $1.score }
        return best?.input
    }

    private func usePowers(_ state: inout ArraialState) {
        if state.stormCooldown == 0, let place = densest(state, radius: 1.6, atLeast: style == .strong ? 260 : 420) {
            _ = ArraialRules.apply(.storm(place), to: &state)
        }
        if state.militiaCooldown == 0,
           let lead = state.enemies.filter({ !$0.stats.isFlying && !$0.isCharging }).max(by: { progress($0, state) < progress($1, state) }),
           progress(lead, state) > (style == .strong ? 0.3 : 0.5) {
            let route = state.stage.routes[lead.route]
            _ = ArraialRules.apply(.militia(route.point(at: lead.distance + 1.2)), to: &state)
        }
        if state.hero.skillCooldown == 0 {
            let center = state.heroFighter.position
            let radius = state.hero.kind == .caipora ? 2.2 : 4.5
            if state.enemies.count(where: { $0.position.distance(to: center) < radius }) >= 4 {
                _ = ArraialRules.apply(.heroSkill, to: &state)
            }
        }
    }

    private func progress(_ enemy: Enemy, _ state: ArraialState) -> Double {
        enemy.distance / state.stage.routes[enemy.route].length
    }

    private func densest(_ state: ArraialState, radius: Double, atLeast: Double) -> Place? {
        var best = (place: Place.zero, mass: atLeast)
        for enemy in state.enemies where progress(enemy, state) > 0.15 {
            let mass = state.enemies.filter { $0.position.distance(to: enemy.position) < radius }
                .reduce(0) { $0 + min($1.health, state.boltDamage * 3) }
            if mass > best.mass { best = (enemy.position, mass) }
        }
        return best.mass > atLeast ? best.place : nil
    }

    /// Leva o herói ao inimigo mais adiantado que passou da metade.
    private func leadHero(_ state: inout ArraialState) {
        let hero = state.heroFighter
        guard hero.isStanding, !hero.isMarching, hero.target < 0 else { return }
        guard let lead = state.enemies.filter({ !$0.stats.isFlying && !$0.isCharging && !$0.isHeld })
            .max(by: { progress($0, state) < progress($1, state) }), progress(lead, state) > 0.35 else { return }
        let route = state.stage.routes[lead.route]
        let spot = route.point(at: min(route.length - 1.5, lead.distance + 2))
        if spot.distance(to: hero.home) > 2 { _ = ArraialRules.apply(.moveHero(spot), to: &state) }
    }
}
