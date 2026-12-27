import ArcadeKit
import DefenseKit
import Foundation
import SuiteCore
import Testing
@testable import XepaRules

private func quiet(_ options: XepaOptions = XepaOptions(), arm: Arm? = nil, level: Int = 1) -> XepaState {
    var state = XepaRules.newGame(options: options, seed: 1)
    state.arms = arm.map { [Owned(kind: $0, level: level)] } ?? []
    return state
}

/// Passa o tempo sem que entre mais ninguém.
private func run(_ state: inout XepaState, _ ticks: Int) {
    for _ in 0..<ticks {
        XepaRules.tick(&state)
        state.offers = []
        state.pendingLevels = 0
    }
}

@Suite struct RulesTests {
    @Test(arguments: Venue.allCases) func isDeterministicAndSurvivesSaving(venue: Venue) throws {
        for seed in 1...3 {
            let options = XepaOptions(hero: HeroKind.allCases[seed], venue: venue, difficulty: .easy, talents: Talent.allCases.map(\.topLevel))
            let end = try checkRealtime(
                XepaRules.self, options: options, seed: UInt64(seed), ticks: 9000,
                input: { state, random in
                    if state.isChoosing { return random.chance(1, in: 5) ? .swap : .choose(random.int(below: state.offers.count)) }
                    return random.chance(1, in: 20) ? .steer(Turn.direction(random.int(below: Turn.full))) : nil
                },
                invariant: { state in
                    try #require(state.hero.health <= state.power.maxHealth && state.hero.health.isFinite)
                    try #require(state.arms.count <= XepaState.slots && state.gear.count <= XepaState.slots)
                    try #require(state.mobs.count < 330 && state.seeds.count <= 221 && state.missiles.count <= 220)
                    try #require(venue.contains(state.hero.position))
                    try #require(state.mobs.allSatisfy { $0.position.x.isFinite && $0.position.y.isFinite })
                })
            #expect(end.kills > 0)
        }
    }

    @Test func choosingStopsTheClock() {
        var state = quiet(arm: .tomato)
        state.offers = [.gear(.juice, level: 1), .arm(.oil, level: 1)]
        let before = state
        XepaRules.tick(&state)
        #expect(state == before)
        #expect(!XepaRules.apply(.choose(2), to: &state))
        #expect(XepaRules.apply(.choose(0), to: &state))
        #expect(state.gear.map(\.kind) == [.juice] && !state.isChoosing)
        #expect(abs(state.power.maxHealth - 115) < 0.001 && state.hero.health == state.power.maxHealth)
    }

    @Test func swapsRunOut() {
        var state = quiet(arm: .tomato)
        state.pendingLevels = 1
        state.offerIfDue()
        #expect(state.swaps == 2 && state.offers.count == 3)
        #expect(XepaRules.apply(.swap, to: &state) && XepaRules.apply(.swap, to: &state))
        #expect(!XepaRules.apply(.swap, to: &state))
    }

    @Test func offersAreAlwaysUsable() {
        var random = SeededGenerator(seed: 9)
        for _ in 0..<300 {
            var state = quiet(arm: random.element(of: Arm.allCases)!)
            for _ in 0..<60 {
                let offers = state.drawOffers()
                for (index, offer) in offers.enumerated() {
                    #expect(offers.firstIndex(of: offer) == index)
                    switch offer {
                    case .arm(let kind, let level):
                        #expect(level == (state.arms.first { $0.kind == kind }?.level ?? 0) + 1 && level <= Arm.topLevel)
                    case .gear(let kind, let level):
                        #expect(level == (state.gear.first { $0.kind == kind }?.level ?? 0) + 1 && level <= Gear.topLevel)
                    case .snack, .coins: #expect(state.arms.count == XepaState.slots && state.gear.count == XepaState.slots)
                    }
                }
                state.take(random.element(of: offers)!)
            }
            #expect(state.arms.allSatisfy { $0.level == Arm.topLevel } && state.gear.allSatisfy { $0.level == Gear.topLevel })
        }
    }

    @Test func crateMakesARipeArmSpecial() {
        for arm in Arm.allCases {
            var state = quiet(arm: arm, level: Arm.topLevel)
            state.openCrate()
            #expect(state.arms[0].level == Arm.topLevel)
            state.take(.gear(arm.partner, level: 1))
            #expect(arm.partner.partner == arm)
            state.openCrate()
            #expect(state.arms[0].level == Arm.special && state.found == .arm(arm, level: Arm.special))
        }
    }

    @Test(arguments: Arm.allCases) func everyArmHurtsAndGrows(arm: Arm) {
        var last = 0.0
        for level in 1...Arm.special {
            var state = quiet(arm: arm, level: level)
            for step in 0..<16 {
                state.enter(.cabbage, at: state.hero.position + Turn.direction(step * 64) * 3)
                state.mobs[step].health = 1e6
            }
            state.power.maxHealth = 1e6
            state.hero.health = 1e6
            run(&state, 900)
            let dealt = state.tally.reduce(0, +)
            #expect(dealt == state.tally[XepaState.slot[arm]!])
            // Sorteio e empurrões balançam a medida, mas um nível nunca pode ser pior que o anterior de verdade.
            #expect(dealt > last * 0.95, "\(arm) nível \(level): \(dealt) depois de \(last)")
            if level > 1 { #expect(!arm.gain(level: level).isEmpty) }
            last = dealt
        }
    }

    @Test func wallsHoldEveryone() {
        var state = quiet(XepaOptions(venue: .shed))
        _ = XepaRules.apply(.steer(Place(1, 1)), to: &state)
        run(&state, 900)
        #expect(state.hero.position == Place(23.5, 16.5))
        #expect(state.mobs.allSatisfy { state.options.venue.clamped($0.position, margin: 0.29) == $0.position })
    }

    @Test func armorAndMercyLimitTheBeating() {
        var state = quiet()
        for _ in 0..<30 { state.enter(.onion, at: state.hero.position + Place(0.3, 0)) }
        state.mobs.indices.forEach { state.mobs[$0].health = 1e6 }
        run(&state, 60)
        // Trinta cebolas em volta: no máximo cinco pancadas em um segundo.
        #expect(state.hero.health >= 100 - 5 * 5 && state.hero.health < 100)
        state.gear = [Owned(kind: .apron, level: 4)]
        state.power = Power(state.options, state.gear)
        let before = state.hero.health
        state.nextHurt = 0
        state.hurtHero(5)
        #expect(state.hero.health == before - 1)
    }

    @Test func creditRaisesTheHeroOnce() {
        var state = quiet(XepaOptions(talents: Talent.allCases.map { $0 == .credit ? 1 : 0 }))
        state.hurtHero(500)
        #expect(state.hero.health == 50 && state.revivals == 0 && state.hero.grace > 0)
        #expect(XepaRules.status(of: state) == .playing)
        (state.hero.grace, state.nextHurt) = (0, 0)
        state.hurtHero(500)
        #expect(XepaRules.status(of: state) == .finished(.lost))
    }

    @Test func bossEndsTheClassicAndNotTheEndless() {
        for mode in Mode.allCases {
            var state = quiet(XepaOptions(mode: mode))
            state.enter(.jackfruit, at: Place(5, 0))
            state.mobs[0].health = 0
            state.clearFallen()
            #expect(state.pickups.contains { $0.kind == .crate })
            #expect(XepaRules.status(of: state) == (mode == .classic ? .finished(.solved) : .playing))
        }
    }

    @Test func whistleAndFirecrackerReachTheWholeScreen() {
        var state = quiet()
        for step in 0..<20 { state.enter(.potato, at: Turn.direction(step * 51) * 8) }
        state.enter(.pumpkin, at: Place(0, 6))
        state.seeds = [Seed(position: Place(12, 0), value: 1)]
        state.pickups = [Pickup(kind: .whistle, position: .zero), Pickup(kind: .firecracker, position: .zero)]
        state.gather()
        #expect(state.seeds[0].isPulled)
        state.clearFallen()
        #expect(state.mobs.map(\.kind) == [.pumpkin] && state.kills == 20)
    }

    @Test func steeringIgnoresNonsenseAndKeepsUnitSpeed() {
        var state = quiet()
        #expect(!XepaRules.apply(.steer(Place(.nan, 0)), to: &state))
        #expect(XepaRules.apply(.steer(Place(30, 40)), to: &state))
        run(&state, 60)
        #expect(abs(state.hero.position.length - state.power.speed) < 0.001)
    }
}

@Suite struct ProgressTests {
    @Test func coinsBuyTalentsAndHeroes() {
        var progress = StallProgress(coins: 1000)
        #expect(!progress.hire(.nair) && progress.hire(.juca) && progress.coins == 850)
        #expect(progress.buy(.credit) && !progress.buy(.credit) && progress.coins == 550)
        #expect(progress.buy(.breath) && progress.buy(.breath) && progress.level(of: .breath) == 2)
        progress.refundTalents()
        #expect(progress.coins == 850 && progress.level(of: .breath) == 0 && progress.heroes.contains(.juca))
    }

    @Test func lastingOpensTheNextPlace() {
        var progress = StallProgress()
        var state = quiet()
        state.tick = 6 * 3600
        #expect(progress.record(state) == nil && progress.coins == state.payout && progress.coins > 0)
        state.tick = 7 * 3600
        #expect(progress.record(state) == .alley && progress.record(state) == nil)
        #expect(progress.venues == [.square, .alley])
    }
}

/// Se este teste falhar sem que `Bot.swift` tenha mudado, partidas salvas mudariam de rumo: aumente `rulesVersion`.
@Suite struct PinnedTests {
    @Test func sameSeedSameGame() {
        let end = Bot.play(XepaOptions(), .careful, seed: 42, maxSeconds: 200)
        #expect("\(end.kills) \(end.score) \(end.level) \(end.mobs.count) \(end.tick)" == "557 6800 15 33 12000")
    }
}
