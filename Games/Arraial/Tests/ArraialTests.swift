import ArcadeKit
import DefenseKit
import Foundation
import SuiteCore
import Testing
@testable import ArraialRules

private typealias Rules = ArraialRules

private func newGame(_ stage: Int = 0, _ hero: HeroKind = .caipora, talents: Talents = Talents()) -> ArraialState {
    var state = Rules.newGame(options: ArraialOptions(stage: stage, hero: hero, talents: talents), seed: 1)
    state.gold = 100_000
    return state
}

private func run(_ state: inout ArraialState, seconds: Double) {
    for _ in 0..<Int(seconds * 60) { Rules.tick(&state) }
}

/// Um inimigo sozinho no meio do caminho, sem onda chamada.
private func place(_ kind: EnemyKind, at distance: Double, in state: inout ArraialState) {
    state.wave = max(state.wave, 1)
    state.spawn(kind, route: 0, distance: distance)
    state.enemies[state.enemies.count - 1].offset = 0
}

/// Afasta o herói para ele não se meter no teste.
private func parkHero(_ state: inout ArraialState) {
    state.fighters[0].position = Place(0.2, 11.8)
    state.fighters[0].home = Place(0.2, 11.8)
}

@Suite struct StageTests {
    @Test func spotsAreUsable() {
        for stage in Stage.all {
            for (index, spot) in stage.spots.enumerated() {
                let gap = stage.nearestPath(to: spot)!.gap
                #expect(gap > 1.05 && gap < 2.05, "\(stage.name) \(index): a \(gap) do caminho")
                #expect(spot.x >= 1 && spot.x <= 19 && spot.y >= 1.3 && spot.y <= 11, "\(stage.name) \(index)")
                // O botão de continuar fica no centro.
                #expect(abs(spot.x - 10) > 1.6 || abs(spot.y - 6) > 1, "\(stage.name) \(index) no centro")
                for other in stage.spots[..<index] { #expect(spot.distance(to: other) > 1.6, "\(stage.name) \(index)") }
            }
            #expect(stage.nearestPath(to: stage.heroStart)!.gap < 0.7, "\(stage.name): herói fora do caminho")
            for wave in stage.waves { for group in wave { #expect(stage.routes.indices.contains(group.route)) } }
        }
    }

    @Test func routesAreMeasuredInWalkedCells() {
        let route = Stage.all[0].routes[0]
        for step in stride(from: 0.0, to: route.length - 1, by: 0.7) {
            let gap = route.point(at: step).distance(to: route.point(at: step + 0.1))
            #expect(abs(gap - 0.1) < 0.01)
        }
        #expect(route.nearest(to: route.point(at: 12.3)).distance.rounded() == 12)
    }
}

@Suite struct RulesTests {
    @Test func buildingCostsAndSellsBack() {
        var state = Rules.newGame(options: ArraialOptions(), seed: 1)
        let start = state.gold
        #expect(Rules.apply(.build(spot: 0, .watch), to: &state))
        #expect(state.gold == start - 70)
        #expect(!Rules.apply(.build(spot: 0, .watch), to: &state), "terreno ocupado")
        #expect(Rules.apply(.sell(spot: 0), to: &state) && state.gold == start, "antes da primeira onda devolve tudo")
        #expect(Rules.apply(.build(spot: 0, .mortar), to: &state) && Rules.apply(.callWave, to: &state))
        #expect(state.refund(at: 0) == 93)
        state.gold = 10
        #expect(!Rules.apply(.build(spot: 1, .watch), to: &state) && !Rules.apply(.upgrade(spot: 0), to: &state))
        #expect(!Rules.apply(.build(spot: 99, .watch), to: &state) && !Rules.apply(.sell(spot: 5), to: &state))
    }

    @Test func fourthLevelNeedsAPathOfTheSameTower() {
        var state = newGame()
        _ = Rules.apply(.build(spot: 0, .healer), to: &state)
        #expect(!Rules.apply(.choosePath(spot: 0, .prayer), to: &state))
        #expect(Rules.apply(.upgrade(spot: 0), to: &state) && Rules.apply(.upgrade(spot: 0), to: &state))
        #expect(!Rules.apply(.upgrade(spot: 0), to: &state))
        #expect(!Rules.apply(.choosePath(spot: 0, .hunters), to: &state))
        #expect(Rules.apply(.choosePath(spot: 0, .prayer), to: &state) && Rules.apply(.upgrade(spot: 0), to: &state))
        #expect(state.towers[0]?.level == 5 && !Rules.apply(.upgrade(spot: 0), to: &state))
    }

    @Test func everyUpgradeIsStronger() {
        for kind in TowerKind.allCases {
            var lines: [[TowerStats]] = []
            for path in kind.paths {
                lines.append((1...5).map { kind.stats(level: $0, path: $0 > 3 ? path : nil) })
            }
            for line in lines {
                for (low, high) in zip(line, line.dropFirst()) {
                    #expect(high.damagePerSecond * (1 + high.splash) + high.affliction.poison * 60 + high.guardHealth
                        > low.damagePerSecond * (1 + low.splash) + low.affliction.poison * 60 + low.guardHealth)
                }
            }
            #expect(kind.stats(level: 2, path: nil, talent: 3).damage > kind.stats(level: 2, path: nil).damage)
        }
    }

    @Test func enemiesFollowTheRoadAndCostLives() {
        var state = newGame()
        parkHero(&state)
        place(.visagem, at: state.stage.routes[0].length - 0.5, in: &state)
        place(.mula, at: state.stage.routes[0].length - 0.5, in: &state)
        run(&state, seconds: 1)
        #expect(state.enemies.isEmpty && state.lives == 20 - 1 - 2)
        place(.boitata, at: state.stage.routes[0].length - 0.1, in: &state)
        run(&state, seconds: 1)
        #expect(state.lives == 0 && Rules.status(of: state) == .finished(.lost))
    }

    @Test func guardsHoldWhoeverPasses() {
        var state = newGame()
        parkHero(&state)
        _ = Rules.apply(.build(spot: 0, .barracks), to: &state)
        #expect(state.fighters.count == 4)
        run(&state, seconds: 3)
        let rally = state.stage.routes[0].nearest(to: state.towers[0]!.rally).distance
        place(.corpoSeco, at: rally - 2, in: &state)
        run(&state, seconds: 4)
        let held = state.enemies[0]
        #expect(held.isHeld && held.distance < rally + 1)
        run(&state, seconds: 1)
        #expect(state.enemies[0].distance == held.distance && state.enemies[0].health < held.health)
    }

    @Test func fliersAndChargingMulesIgnoreGuards() {
        for kind in [EnemyKind.morcego, .mula] {
            var state = newGame()
            parkHero(&state)
            _ = Rules.apply(.build(spot: 0, .barracks), to: &state)
            run(&state, seconds: 3)
            let rally = state.stage.routes[0].nearest(to: state.towers[0]!.rally).distance
            place(kind, at: rally - 2, in: &state)
            run(&state, seconds: 4)
            #expect(!state.enemies[0].isHeld && state.enemies[0].distance > rally + 1)
        }
        var state = newGame()
        parkHero(&state)
        _ = Rules.apply(.build(spot: 0, .barracks), to: &state)
        run(&state, seconds: 3)
        place(.mula, at: state.stage.routes[0].nearest(to: state.towers[0]!.rally).distance - 1, in: &state)
        state.enemies[0].health *= 0.4
        run(&state, seconds: 1.5)
        #expect(state.enemies.first?.isHeld != false, "ferida, ela para")
    }

    @Test func fallenGuardsComeBackAndSoldOnesLeave() {
        var state = newGame()
        _ = Rules.apply(.build(spot: 0, .barracks), to: &state)
        state.fighters[1].health = 0
        state.fighters[1].recovery = 600
        run(&state, seconds: 9)
        #expect(!state.fighters[1].isStanding)
        run(&state, seconds: 1.1)
        #expect(state.fighters[1].isStanding)
        #expect(Rules.apply(.sell(spot: 0), to: &state) && state.fighters.count == 1)
    }

    @Test func rallyStaysOnTheRoadWithinReach() {
        var state = newGame()
        _ = Rules.apply(.build(spot: 0, .barracks), to: &state)
        #expect(!Rules.apply(.setRally(spot: 0, Place(18, 5)), to: &state), "longe demais")
        #expect(!Rules.apply(.setRally(spot: 0, Place(3, 10)), to: &state), "fora do caminho")
        #expect(Rules.apply(.setRally(spot: 0, Place(1.5, 3.4)), to: &state))
        #expect(state.stage.nearestPath(to: state.towers[0]!.rally)!.gap < 0.05)
        run(&state, seconds: 4)
        for guardsman in state.fighters.dropFirst() { #expect(guardsman.position == guardsman.home) }
    }

    @Test func groundWeaponsMissFliers() {
        for (kind, path) in [(TowerKind.mortar, TowerPath?.none), (.mortar, .pestle)] {
            var state = newGame()
            parkHero(&state)
            state.towers[1] = Tower(kind: kind, spent: 0, rally: .zero)
            state.towers[1]?.path = path
            state.towers[1]?.level = path == nil ? 1 : 4
            place(.morcego, at: state.stage.routes[0].nearest(to: state.stage.spots[1]).distance - 1, in: &state)
            run(&state, seconds: 2)
            #expect(state.enemies[0].health == state.enemies[0].maxHealth)
        }
    }

    @Test func eachPathHasItsEffect() {
        func after(_ kind: TowerKind, _ path: TowerPath, _ seconds: Double = 2.6) -> ArraialState {
            var state = newGame()
            parkHero(&state)
            _ = Rules.apply(.build(spot: 1, kind), to: &state)
            _ = Rules.apply(.upgrade(spot: 1), to: &state)
            _ = Rules.apply(.upgrade(spot: 1), to: &state)
            _ = Rules.apply(.choosePath(spot: 1, path), to: &state)
            run(&state, seconds: 3)
            let near = state.stage.routes[0].nearest(to: state.stage.spots[1]).distance
            for step in 0..<4 { place(.mapinguari, at: near - 1.4 + Double(step) * 0.5, in: &state) }
            run(&state, seconds: seconds)
            return state
        }
        #expect(after(.watch, .blowpipes).enemies.contains { $0.affliction.isPoisoned })
        #expect(after(.healer, .prayer).enemies.contains { $0.affliction.isWeakened && $0.affliction.isSlowed })
        #expect(after(.healer, .thunder).enemies.allSatisfy { $0.health < $0.maxHealth }, "o raio salta")
        #expect(after(.mortar, .pestle, 0.2).enemies.count { $0.affliction.isStunned } >= 3)
        #expect(after(.barracks, .cowhands).enemies.contains { $0.affliction.isSlowed })
        #expect(after(.mortar, .fireworks).enemies.count { $0.health < $0.maxHealth } >= 3)
        #expect(after(.watch, .hunters).enemies.contains { $0.health < $0.maxHealth })
        #expect(after(.barracks, .capoeira, 6).enemies.contains { $0.health < $0.maxHealth })
    }

    @Test func creaturesUseTheirPowers() {
        var state = newGame()
        parkHero(&state)
        place(.feiticeira, at: 5, in: &state)
        place(.corpoSeco, at: 5.5, in: &state)
        state.enemies[1].health = 10
        run(&state, seconds: 3.2)
        #expect(state.enemies[1].health > 10, "a feiticeira cura")

        state = newGame()
        parkHero(&state)
        place(.cuca, at: 5, in: &state)
        let gold = state.gold
        run(&state, seconds: 3.2)
        #expect(state.enemies.count == 4 && state.enemies.dropFirst().allSatisfy { $0.kind == .visagem && $0.bounty == 0 })
        state.enemies[1].health = 0
        run(&state, seconds: 0.1)
        #expect(state.gold == gold, "quem ela chama não rende moedas")

        state = newGame()
        parkHero(&state)
        _ = Rules.apply(.build(spot: 0, .watch), to: &state)
        place(.boitata, at: 3, in: &state)
        run(&state, seconds: 3.2)
        #expect(state.towers[0]!.blindTicks > 0)

        state = newGame()
        parkHero(&state)
        place(.lobisomem, at: 3, in: &state)
        state.enemies[0].health = 50
        run(&state, seconds: 4)
        #expect(state.enemies[0].health > 60, "o lobisomem se cura")
    }

    @Test func powersNeedTheirRest() {
        var state = newGame()
        #expect(!Rules.apply(.storm(Place(5, 5)), to: &state), "só depois da primeira onda")
        parkHero(&state)
        place(.visagem, at: 6, in: &state)
        #expect(Rules.apply(.storm(state.enemies[0].position + Place(0.4, 0)), to: &state))
        #expect(!Rules.apply(.storm(Place(5, 5)), to: &state))
        run(&state, seconds: 1.5)
        #expect(state.kills == 1 && state.bolts.isEmpty)
        #expect(!Rules.apply(.militia(Place(3, 10)), to: &state), "fora do caminho")
        #expect(Rules.apply(.militia(Place(3, 3)), to: &state) && state.fighters.count == 3)
        run(&state, seconds: 20.1)
        #expect(state.fighters.count == 1, "os vizinhos vão embora")
    }

    @Test func heroMovesLevelsAndReturns() {
        for kind in HeroKind.allCases {
            var state = newGame(0, kind)
            #expect(Rules.apply(.moveHero(Place(10, 9)), to: &state) && !Rules.apply(.moveHero(Place(30, 9)), to: &state))
            run(&state, seconds: 4)
            #expect(state.heroFighter.position == Place(10, 9))
            #expect(!Rules.apply(.heroSkill, to: &state), "sem ninguém por perto")
            place(.corpoSeco, at: state.stage.routes[0].nearest(to: Place(10, 9)).distance, in: &state)
            #expect(Rules.apply(.heroSkill, to: &state) && state.hero.skillCooldown > 0)
            run(&state, seconds: 20)
            #expect(state.kills == 1 && state.hero.experience > 0)
            state.gainExperience(HeroKind.experience(level: 4))
            #expect(state.hero.level >= 4 && state.heroFighter.maxHealth == kind.stats(level: state.hero.level).health)
            state.fighters[0].health = 0
            state.fighters[0].recovery = 60
            #expect(!Rules.apply(.moveHero(Place(5, 5)), to: &state))
            run(&state, seconds: 1.1)
            #expect(state.heroFighter.isStanding)
        }
    }

    @Test func callingEarlyPaysAndWavesComeAlone() {
        var state = newGame()
        run(&state, seconds: 5)
        #expect(state.wave == 0, "a primeira onda espera o jogador")
        #expect(Rules.apply(.callWave, to: &state) && !Rules.apply(.callWave, to: &state))
        while state.countdown < 0 { Rules.tick(&state) }
        let (gold, bonus) = (state.gold, state.earlyBonus)
        #expect(bonus == state.stage.breakSeconds)
        #expect(Rules.apply(.callWave, to: &state) && state.gold == gold + bonus + state.stage.income)
        while state.countdown != 1 { Rules.tick(&state) }
        Rules.tick(&state)
        #expect(state.wave == 3)
    }
}

@Suite struct RealtimeTests {
    private func input(_ state: ArraialState, _ random: inout SeededGenerator) -> ArraialInput? {
        guard random.chance(1, in: 15) else { return nil }
        let spot = random.int(below: state.towers.count)
        let place = Place(Double(random.int(below: 200)) / 10, Double(random.int(below: 120)) / 10)
        switch random.int(below: 12) {
        case 0...2: return .build(spot: spot, TowerKind.allCases[random.int(below: 4)])
        case 3...4: return .upgrade(spot: spot)
        case 5: return .choosePath(spot: spot, TowerPath.allCases[random.int(below: 8)])
        case 6: return random.chance(1, in: 6) ? .sell(spot: spot) : .setTargeting(spot: spot, .strongest)
        case 7: return .callWave
        case 8: return .storm(place)
        case 9: return .militia(place)
        case 10: return .moveHero(place)
        default: return random.chance(1, in: 2) ? .heroSkill : .setRally(spot: spot, place)
        }
    }

    @Test(arguments: Stage.all.indices) func isDeterministicAndSurvivesSaving(stage: Int) throws {
        for seed in 1...3 as ClosedRange<UInt64> {
            try checkRealtime(
                ArraialRules.self, options: ArraialOptions(stage: stage, hero: seed == 2 ? .jaci : .caipora), seed: seed, ticks: 5000,
                input: input
            ) { state in
                #expect(state.gold >= 0 && state.lives >= 0 && state.effects.count <= 90)
                #expect(state.fighters[0].isHero)
                for enemy in state.enemies {
                    #expect(enemy.health > 0 && enemy.health <= enemy.maxHealth && enemy.position.x.isFinite)
                }
                for (spot, tower) in state.towers.enumerated() {
                    let guards = state.fighters.count { $0.isSoldier(of: spot) }
                    #expect(guards == (tower?.kind == .barracks ? 3 : 0))
                }
            }
        }
    }
}

/// Se este teste falhar sem querer, partidas salvas mudariam de rumo: aumente `rulesVersion`.
@Suite struct PinnedTests {
    @Test func sameSeedSameGame() {
        let end = Bot.play(ArraialOptions(stage: 2), .sensible, seed: 42, maxTicks: 9000)
        #expect("\(end.gold) \(end.lives) \(end.wave) \(end.enemies.count) \(end.tick)" == "63 17 6 3 9000")
    }
}

@Suite struct CampaignTests {
    @Test func starsUnlockAndBuy() {
        var progress = CampaignProgress()
        #expect(progress.isUnlocked(0) && !progress.isUnlocked(1) && progress.available == 0)
        #expect(progress.record(stage: 0, difficulty: .normal, lives: 12) == 2)
        #expect(progress.isUnlocked(1) && progress.frontier == 1)
        #expect(progress.record(stage: 0, difficulty: .easy, lives: 5) == 0, "o melhor resultado fica")
        #expect(progress.record(stage: 0, difficulty: .hard, lives: 20) == 2 && progress.earned == 4)
        progress.buy(.watch)
        progress.buy(.watch)
        #expect(progress.talents[.watch] == 2 && progress.available == 1)
        progress.buy(.watch)
        #expect(progress.talents[.watch] == 2, "faltam estrelas")
        progress.resetTalents()
        #expect(progress.available == 4)
    }
}
