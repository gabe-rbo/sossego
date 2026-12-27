import ArcadeKit
import DefenseKit
import Foundation
import SuiteCore
import Testing
@testable import QuintalRules

private typealias Rules = QuintalRules

private func newGame(_ options: QuintalOptions = QuintalOptions(), gold: Int = 100_000) -> QuintalState {
    var state = Rules.newGame(options: options, seed: 1)
    state.gold = gold
    return state
}

private func run(_ state: inout QuintalState, seconds: Double) {
    for _ in 0..<Int(seconds * 60) { Rules.tick(&state) }
}

/// Busca em largura escrita à parte, sem nada do código do jogo: diz se `start` alcança alguma casa de `goals`.
private func canWalk(_ blocked: Set<Int>, from start: Int, to goals: Set<Int>) -> Bool {
    let (columns, rows) = (24, 18)
    var seen: Set<Int> = [start]
    var queue = [start]
    while let cell = queue.popLast() {
        if goals.contains(cell) { return true }
        let (x, y) = (cell % columns, cell / columns)
        for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] where (0..<columns).contains(x + dx) && (0..<rows).contains(y + dy) {
            let next = (y + dy) * columns + x + dx
            if !blocked.contains(next), seen.insert(next).inserted { queue.append(next) }
        }
    }
    return false
}

private func blockedCells(_ state: QuintalState) -> Set<Int> {
    let corners = state.options.yard.obstacles + state.towers.map(\.corner)
    return Set(corners.flatMap { c in [(0, 0), (0, 1), (1, 0), (1, 1)].map { (c.row + $0.0) * 24 + c.column + $0.1 } })
}

@Suite struct FieldTests {
    @Test func yardsLeaveTheGatesOpen() {
        for yard in Yard.allCases {
            let state = newGame(QuintalOptions(yard: yard))
            for crossing in Field.Crossing.allCases {
                #expect(state.field.bestEntrance(crossing) != nil)
                for cell in Field.entrance(crossing) + Field.exit(crossing) { #expect(state.field.isFree(cell)) }
            }
        }
    }

    /// Milhares de tentativas ao acaso, conferidas por uma busca independente: a recusa é exata, nos dois sentidos.
    @Test(arguments: Yard.allCases) func noTowerEverSealsThePath(yard: Yard) {
        var random = SeededGenerator(seed: 99)
        var refused = 0
        for round in 0..<12 {
            var state = newGame(QuintalOptions(yard: yard))
            for _ in 0..<350 {
                let corner = GridPoint(random.int(below: 17), random.int(below: 23))
                let reason = state.refusal(.slingshot, at: corner)
                let before = blockedCells(state)
                let new = Set([(0, 0), (0, 1), (1, 0), (1, 1)].map { (corner.row + $0.0) * 24 + corner.column + $0.1 })
                if reason == nil || reason == .sealed {
                    let after = before.union(new)
                    let isOpen = Field.Crossing.allCases.allSatisfy { crossing in
                        Field.entrance(crossing).contains { canWalk(after, from: $0, to: Set(Field.exit(crossing))) }
                    }
                    #expect(isOpen == (reason == nil), "rodada \(round), \(corner)")
                    if reason == .sealed { refused += 1 }
                }
                #expect(Rules.apply(.build(.slingshot, corner), to: &state) == (reason == nil))
            }
        }
        #expect(refused > 20)
    }

    @Test func nobodyGetsTrappedWhileWalking() {
        var random = SeededGenerator(seed: 5)
        for seed in 1...6 as ClosedRange<UInt64> {
            var state = Rules.newGame(options: QuintalOptions(difficulty: .hard), seed: seed)
            state.gold = 100_000
            state.healthScale = 1000
            state.lives = 100_000
            for tick in 0..<9000 {
                if tick.isMultiple(of: 700) { _ = Rules.apply(.callWave, to: &state) }
                if tick.isMultiple(of: 6) {
                    if random.chance(1, in: 8), let tower = random.element(of: state.towers) {
                        _ = Rules.apply(.sell(tower.id), to: &state)
                    } else {
                        _ = Rules.apply(.build(.herb, GridPoint(random.int(below: 17), random.int(below: 23))), to: &state)
                    }
                }
                Rules.tick(&state)
                let blocked = blockedCells(state)
                for critter in state.critters where !critter.stats.isFlying {
                    let cell = Int(critter.position.y.rounded(.down)) * 24 + Int(critter.position.x.rounded(.down))
                    if critter.position.x >= 0, critter.position.y >= 0 { #expect(!blocked.contains(cell), "bicho dentro de uma torre") }
                    if tick.isMultiple(of: 30) { #expect(canWalk(blocked, from: critter.next, to: Set(Field.exit(critter.crossing)))) }
                }
            }
            #expect(state.lives < 100_000, "alguém precisa chegar")
        }
    }

    @Test func refusalsSayWhy() {
        var state = newGame()
        #expect(state.refusal(.slingshot, at: GridPoint(17, 5)) == .outside)
        #expect(state.refusal(.slingshot, at: GridPoint(8, 0)) == .gate)
        #expect(Rules.apply(.build(.slingshot, GridPoint(4, 4)), to: &state))
        #expect(state.refusal(.slingshot, at: GridPoint(5, 5)) == .occupied)
        state.gold = 4
        #expect(state.refusal(.slingshot, at: GridPoint(9, 9)) == .poor)
        state.gold = 100
        state.enter(.ant, by: .across, wave: 1)
        run(&state, seconds: 3)
        let cell = state.critters[0].cell
        #expect(state.refusal(.slingshot, at: GridPoint(cell / 24, cell % 24)) == .critter)
    }

    @Test func wallsMakeTheWayLonger() {
        var state = newGame()
        func length() -> Int { state.field.remaining[0][state.field.bestEntrance(.across)!] }
        let before = length()
        for row in stride(from: 0, to: 16, by: 2) { #expect(Rules.apply(.build(.slingshot, GridPoint(row, 6)), to: &state)) }
        #expect(!Rules.apply(.build(.slingshot, GridPoint(16, 6)), to: &state), "a última fecharia")
        let after = state.field.route(from: state.field.bestEntrance(.across)!, toward: .across)
        #expect(length() >= before + 45, "quatro casas e meia a mais")
        // Nenhuma diagonal corta a quina de uma torre.
        for (a, b) in zip(after, after.dropFirst()) {
            #expect(state.field.isFree(a / 24 * 24 + b % 24) && state.field.isFree(b / 24 * 24 + a % 24))
        }
    }
}

@Suite struct RulesTests {
    @Test func sellingReturnsThreeQuartersAfterTheStart() {
        var state = newGame(gold: 200)
        #expect(Rules.apply(.build(.popsicle, GridPoint(4, 4)), to: &state) && state.gold == 160)
        #expect(Rules.apply(.sell(state.towers[0].id), to: &state) && state.gold == 200)
        #expect(Rules.apply(.build(.popsicle, GridPoint(4, 4)), to: &state) && Rules.apply(.callWave, to: &state))
        #expect(state.refund(state.towers[0]) == 30)
    }

    @Test func herbStrengthensOnlyWhoTouchesIt() {
        var state = newGame()
        _ = Rules.apply(.build(.herb, GridPoint(4, 4)), to: &state)
        _ = Rules.apply(.build(.slingshot, GridPoint(4, 6)), to: &state)
        _ = Rules.apply(.build(.slingshot, GridPoint(6, 6)), to: &state)
        _ = Rules.apply(.build(.slingshot, GridPoint(4, 9)), to: &state)
        #expect(state.towers.map(\.boost) == [0, 0.3, 0, 0])
        _ = Rules.apply(.upgrade(state.towers[0].id), to: &state)
        #expect(state.towers[1].boost == 0.45)
        _ = Rules.apply(.sell(state.towers[0].id), to: &state)
        #expect(state.towers[0].boost == 0)
    }

    @Test func fliersCrossStraightAndOnlySomeTowersReachThem() {
        for (kind, hits) in [(TowerKind.slingshot, true), (.sprinkler, true), (.racket, true), (.popsicle, true), (.jackfruit, false), (.slipper, false)] {
            var state = newGame()
            _ = Rules.apply(.build(kind, GridPoint(7, 3)), to: &state)
            state.healthScale = 50
            state.enter(.mosquito, by: .across, wave: 1)
            run(&state, seconds: 3)
            #expect((state.critters[0].health < state.critters[0].maxHealth) == hits, "\(kind)")
            #expect(state.critters[0].heading == Place(1, 0))
        }
    }

    @Test func racketIgnoresTheGroundAndColdSlowsAllButSlugs() {
        var state = newGame()
        _ = Rules.apply(.build(.racket, GridPoint(7, 3)), to: &state)
        state.enter(.ant, by: .across, wave: 1)
        run(&state, seconds: 2)
        #expect(state.critters[0].health == state.critters[0].maxHealth)
        for (kind, slows) in [(CritterKind.ant, true), (.slug, false)] {
            state = newGame()
            state.healthScale = 50
            _ = Rules.apply(.build(.popsicle, GridPoint(7, 3)), to: &state)
            state.enter(kind, by: .across, wave: 1)
            run(&state, seconds: 3)
            #expect(state.critters[0].health < state.critters[0].maxHealth && state.critters[0].affliction.isSlowed == slows)
        }
    }

    @Test func spidersLeaveYoungAndBossesCostFiveLives() {
        var state = newGame()
        state.enter(.spider, by: .across, wave: 7)
        run(&state, seconds: 2)
        state.critters[0].health = 0
        run(&state, seconds: 0.1)
        #expect(state.critters.map(\.kind) == [.spiderling, .spiderling, .spiderling])
        state = newGame()
        state.enter(.beetle, by: .down, wave: 10)
        run(&state, seconds: 25)
        #expect(state.critters.isEmpty && state.lives == 15)
    }

    @Test func wavesComeAloneAndEarlyCallsPay() {
        var state = newGame()
        run(&state, seconds: 10)
        #expect(state.wave == 0)
        _ = Rules.apply(.callWave, to: &state)
        state.wave = 20
        let (gold, bonus) = (state.gold, state.earlyBonus)
        #expect(bonus > 0 && Rules.apply(.callWave, to: &state) && state.gold == gold + bonus)
        run(&state, seconds: Double(QuintalState.waveSeconds) + 0.1)
        #expect(state.wave == 22)
    }

    @Test func modesChangeMoneyAndEnd() {
        #expect(Rules.newGame(options: QuintalOptions(mode: .treasure), seed: 1).gold == 5000)
        var state = newGame(QuintalOptions(mode: .treasure))
        state.enter(.ant, by: .across, wave: 1)
        #expect(state.critters[0].bounty == 0)
        state = newGame(QuintalOptions(difficulty: .easy))
        state.wave = 30
        #expect(Rules.status(of: state) == .finished(.solved) && !state.canCallWave)
        state = newGame(QuintalOptions(difficulty: .easy, mode: .endless))
        state.wave = 300
        #expect(Rules.status(of: state) == .playing && state.canCallWave)
    }
}

@Suite struct RealtimeTests {
    @Test(arguments: Yard.allCases) func isDeterministicAndSurvivesSaving(yard: Yard) throws {
        for seed in 1...3 as ClosedRange<UInt64> {
            try checkRealtime(
                QuintalRules.self, options: QuintalOptions(difficulty: Difficulty.allCases[Int(seed) - 1], yard: yard), seed: seed, ticks: 6000,
                input: { state, random in
                    guard random.chance(1, in: 12) else { return nil }
                    let id = random.element(of: state.towers)?.id ?? 0
                    switch random.int(below: 10) {
                    case 0...5: return .build(TowerKind.allCases[random.int(below: 7)], GridPoint(random.int(below: 18), random.int(below: 24)))
                    case 6...7: return .upgrade(id)
                    case 8: return random.chance(1, in: 3) ? .sell(id) : .setTargeting(id, .strongest)
                    default: return random.chance(1, in: 4) ? .callWave : nil
                    }
                }
            ) { state in
                #expect(state.gold >= 0 && state.lives >= 0)
                #expect(Field.Crossing.allCases.allSatisfy { state.field.bestEntrance($0) != nil })
                for critter in state.critters { #expect(critter.health > 0 && critter.position.x.isFinite) }
            }
        }
    }
}

/// Se este teste falhar sem que `Bot.swift` tenha mudado, partidas salvas mudariam de rumo: aumente `rulesVersion`.
@Suite struct PinnedTests {
    @Test func sameSeedSameGame() {
        let end = Bot.play(QuintalOptions(yard: .stones), .sensible, seed: 42, maxWave: 8)
        #expect("\(end.gold) \(end.lives) \(end.score) \(end.towers.count) \(end.tick)" == "4 20 586 26 11520")
    }

    @Test func theDrawnRouteMatchesTheWalk() {
        // A prévia do caminho com uma torre a mais é a mesma de quando ela é posta de verdade.
        var state = QuintalRules.newGame(options: QuintalOptions(), seed: 1)
        let corner = GridPoint(8, 11)
        let preview = state.routes(with: corner)
        #expect(preview != state.routes())
        #expect(QuintalRules.apply(.build(.slingshot, corner), to: &state) && state.routes() == preview)
    }
}
