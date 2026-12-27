@testable import NascenteRules
import SuiteCore
import SuiteTestSupport
import Testing

typealias Rules = NascenteRules

func randomMove(_ state: NascenteState, _ random: inout SeededGenerator) -> NascenteMove? {
    let moves = Rules.legalMoves(in: state)
    // Tomar e fundar quase sempre, e passar a vez de vez em quando, para a partida andar.
    if let grab = moves.first(where: { switch $0 { case .take, .found: true; default: false } }), random.int(below: 5) > 0 { return grab }
    if moves.last == .endTurn, random.int(below: 6) == 0 { return .endTurn }
    let strikes = moves.filter { if case .strike = $0 { true } else { false } }
    return random.element(of: strikes.isEmpty || random.int(below: 3) == 0 ? moves : strikes)
}

func variants() -> [NascenteOptions] {
    var all: [NascenteOptions] = []
    for players in NascenteOptions.playerRange {
        for size in NascenteOptions.Size.allCases {
            var options = NascenteOptions()
            (options.players, options.size) = (players, size)
            (options.aim, options.rounds) = size == .small ? (.conquest, 40) : (.prestige, size == .medium ? 15 : 25)
            all.append(options)
        }
    }
    return all
}

/// Um campo aberto e sem nada, com as capitais longe e tropas postas à mão.
func field(_ troops: [Troop], food: Int = 50, _ change: (inout NascenteState) -> Void = { _ in }) -> NascenteState {
    var options = NascenteOptions()
    options.players = 2
    var state = try! Rules.newGame(options: options, seed: 1)
    let count = options.grid.count
    state.terrain = Array(repeating: .field, count: count)
    state.goods = Array(repeating: .none, count: count)
    state.owner = Array(repeating: -1, count: count)
    state.home = Array(repeating: -1, count: count)
    state.villages = [Village(tile: 0, owner: 0, isCapital: true), Village(tile: count - 1, owner: 1, isCapital: true)]
    for (seat, village) in state.villages.enumerated() { for tile in state.grid.disk(village.tile, 1) { (state.owner[tile], state.home[tile]) = (Int8(seat), Int16(village.tile)) } }
    state.troops = troops.sorted { $0.tile < $1.tile }
    state.seen = [TileSet(all: count), TileSet(all: count)]
    (state.turn, state.first, state.food, state.skills) = (0, 0, [food, food], [0, 0])
    change(&state)
    return state
}

func troop(_ kind: UnitKind, _ tile: Int, _ owner: Int = 0, health: Int = 20) -> Troop { Troop(tile: tile, owner: owner, kind: kind, health: health, home: -1) }

struct RulesTests {
    /// O prestígio é somado aos poucos. Aqui, contado de novo, de uma vez.
    private func prestige(_ state: NascenteState, _ seat: Int, rewards: Int) -> Int {
        state.villages.filter { $0.owner == seat }.reduce(0) { $0 + 40 + 15 * ($1.level - 1) } + 3 * state.owner.count { Int($0) == seat }
            + Skill.allCases.filter { state.knows($0, seat) }.reduce(0) { $0 + $1.prestige }
            + state.troops.filter { $0.owner == seat }.reduce(0) { $0 + $1.kind.stats.cost } + state.seen[seat].count + rewards
    }

    @Test func randomGames() throws {
        var falls = 0, strikes = 0
        for options in variants() {
            for seed in 0..<6 {
                let last = try checkRules(Rules.self, options: options, seed: UInt64(seed), maxMoves: 900, choose: randomMove) { state in
                    let tiles = state.troops.map(\.tile)
                    try #require(tiles == Set(tiles).sorted())
                    try #require(state.villages.map(\.tile) == state.villages.map(\.tile).sorted())
                    try #require(state.troops.allSatisfy { (1...20).contains($0.health) && state.isPassable($0.tile, for: $0.owner) && state.isAlive[$0.owner] && state.seen[$0.owner].contains($0.tile) })
                    try #require(state.food.allSatisfy { $0 >= 0 })
                    for tile in state.owner.indices where state.home[tile] >= 0 {
                        try #require(state.village(at: Int(state.home[tile]))?.owner == Int(state.owner[tile]))
                    }
                    for seat in state.seats where state.isAlive[seat] {
                        try #require(state.villages.count { $0.owner == seat && $0.isCapital } == 1)
                        // Monumentos e povos derrubados somam 40 e 50: o resto tem de bater.
                        let extra = state.prestige[seat] - prestige(state, seat, rewards: 0)
                        try #require(extra >= 0 && extra % 10 == 0, "\(extra)")
                    }
                    try #require(state.isOver == Rules.legalMoves(in: state).isEmpty)
                    if !state.isOver { try #require(state.isAlive[state.turn] && state.round <= options.rounds) }
                }
                falls += last.state.isAlive.count { !$0 }
                strikes += last.state.troops.count
            }
        }
        #expect(falls > 0)
    }

    // MARK: Andar

    @Test func terrainSlowsTroops() {
        let start = 14 * 4 + 6, east = start + 1
        func reach(_ kind: UnitKind, _ change: (inout NascenteState) -> Void = { _ in }) -> [Int] {
            let state = field([troop(kind, start)], change)
            return state.reach(of: state.troops[0])
        }
        #expect(reach(.spear).count == 18, "duas casas de campo")
        #expect(reach(.rider).count == 36, "três")
        #expect(reach(.engine).count == 6)
        let wood = reach(.spear) { $0.terrain[east] = .wood }
        #expect(wood.contains(east) && !wood.contains(start + 2))
        #expect(!reach(.spear) { $0.terrain[east] = .hill }.contains(east))
        #expect(reach(.engine) { $0.terrain[east] = .hill; $0.skills[0] = Skill.climbing.bit }.contains(east), "com o passo inteiro, sempre uma casa")
        #expect(!reach(.rider) { $0.terrain[east] = .water }.contains(east))
        let road = reach(.spear) { for tile in 0...5 { $0.roads.insert(start + tile) } }
        #expect(road.contains(start + 4) && !road.contains(start + 5))
        #expect(!reach(.spear) { $0.seen[0] = TileSet(); $0.seen[0].insert(start); $0.seen[0].insert(start + 2) }.contains(start + 2), "não atravessa o que não descobriu")
    }

    @Test func enemiesStopWhoPasses() {
        let start = 14 * 4 + 4
        let state = field([troop(.rider, start), troop(.spear, start + 2, 1), troop(.spear, start - 1)])
        let reach = state.reach(of: state.troop(at: start)!)
        #expect(reach.contains(start + 1) && !reach.contains(start + 2) && !reach.contains(start + 3))
        #expect(!reach.contains(start - 1) && reach.contains(start - 2), "passa pelos seus, sem parar neles")
    }

    // MARK: Lutar

    @Test func strikesAreForeseen() {
        let a = 14 * 4 + 4, b = a + 1
        func strike(_ x: Troop, _ y: Troop, _ change: (inout NascenteState) -> Void = { _ in }) -> Strike {
            let state = field([x, y], change), result = state.forecast(x, on: y), next = Rules.applying(.strike(from: x.tile, to: y.tile), to: state)!
            #expect(next.troops.count == 2 - (result.killsDefender ? 1 : 0) - (result.killsAttacker ? 1 : 0))
            if !result.killsDefender { #expect(next.troop(at: y.tile)!.health == y.health - result.damage) }
            return result
        }
        let even = strike(troop(.spear, a), troop(.spear, b, 1))
        #expect(even.damage == 10 && even.answer == 5)
        #expect(strike(troop(.spear, a), troop(.spear, b, 1)) { $0.terrain[b] = .wood }.damage == 7)
        #expect(strike(troop(.spear, a, health: 2), troop(.spear, b, 1)).damage < 7)
        #expect(strike(troop(.archer, a), troop(.spear, a + 2, 1)).answer == 0, "de longe não há resposta")
        #expect(strike(troop(.archer, a), troop(.archer, a + 2, 1)).answer > 0)
        #expect(strike(troop(.engine, a), troop(.spear, a + 3, 1)).damage == 19)
        let kill = strike(troop(.spear, a), troop(.spear, b, 1, health: 5))
        #expect(kill.killsDefender && kill.answer == 0 && kill.damage == 5)
    }

    @Test func wallsAndVillagesProtect() {
        let a = 14 * 4 + 4, b = a + 1
        var state = field([troop(.spear, a), troop(.spear, b, 1)]) { $0.villages.insert(Village(tile: b, owner: 1), at: 1) }
        #expect(state.forecast(state.troops[0], on: state.troops[1]).damage == 7)
        state.villages[1].hasWall = true
        #expect(state.forecast(state.troops[0], on: state.troops[1]).damage == 5)
        state.villages[1].owner = 0
        #expect(state.forecast(state.troops[0], on: state.troops[1]).damage == 10, "a vila alheia não protege quem a cerca")
    }

    @Test func winnersAdvanceOnlyFromUpClose() {
        let a = 14 * 4 + 4
        let near = field([troop(.spear, a), troop(.spear, a + 1, 1, health: 1)])
        #expect(Rules.applying(.strike(from: a, to: a + 1), to: near)!.troops.map(\.tile) == [a + 1])
        let far = field([troop(.archer, a), troop(.spear, a + 2, 1, health: 1)])
        #expect(Rules.applying(.strike(from: a, to: a + 2), to: far)!.troops.map(\.tile) == [a])
        let hill = field([troop(.spear, a), troop(.spear, a + 1, 1, health: 1)]) { $0.terrain[a + 1] = .hill }
        #expect(Rules.applying(.strike(from: a, to: a + 1), to: hill)!.troops.map(\.tile) == [a], "sem Escalada não entra na serra")
    }

    @Test func enginesStandStill() {
        let a = 14 * 4 + 4
        let state = field([troop(.engine, a), troop(.spear, a + 3, 1)]), moved = Rules.applying(.step(from: a, to: a + 1), to: state)!
        #expect(!state.targets(of: state.troops[0]).isEmpty)
        #expect(moved.targets(of: moved.troop(at: a + 1)!).isEmpty)
        #expect(Rules.applying(.strike(from: a + 1, to: a + 3), to: moved) == nil)
    }

    @Test func restHeals() {
        let a = 14 * 4 + 4
        let state = field([troop(.spear, a, health: 5), troop(.spear, 1, health: 5), troop(.spear, a + 14, health: 5)])
        let next = Rules.applying(.endTurn, to: Rules.applying(.step(from: a + 14, to: a + 28), to: state)!)!
        #expect(next.troop(at: a)!.health == 9 && next.troop(at: 1)!.health == 12 && next.troop(at: a + 28)!.health == 5)
    }

    // MARK: Vilas

    @Test func foundingClaimsLand() {
        let a = 14 * 4 + 4
        let state = field([troop(.spear, a)]) { $0.goods[a] = .spring }
        let next = Rules.applying(.found(a), to: state)!
        #expect(next.food[0] == 46 && next.villageCount(0) == 2 && next.owner.count { $0 == 0 } == state.owner.count { $0 == 0 } + 7)
        #expect(next.goods[a] == .none && Rules.applying(.step(from: a, to: a + 1), to: next) == nil)
        #expect(next.prestige[0] == state.prestige[0] + 40 + 21)
        #expect(Rules.applying(.found(a), to: field([troop(.spear, a)], food: 3) { $0.goods[a] = .spring }) == nil)
    }

    @Test func villagesFallAfterOneTurn() {
        let a = 14 * 4 + 4
        let state = field([troop(.spear, a - 1)]) {
            $0.villages.insert(Village(tile: a, owner: 1, level: 2, hasWall: true), at: 1)
            for tile in $0.grid.disk(a, 1) { ($0.owner[tile], $0.home[tile]) = (1, Int16(a)) }
        }
        let inside = Rules.applying(.step(from: a - 1, to: a), to: state)!
        #expect(Rules.applying(.take(a), to: inside) == nil)
        #expect(inside.income(1) == state.income(1) - 2, "a vila cercada não rende")
        let again = Rules.applying(.endTurn, to: Rules.applying(.endTurn, to: inside)!)!
        let taken = Rules.applying(.take(a), to: again)!
        #expect(taken.village(at: a)!.owner == 0 && !taken.village(at: a)!.hasWall && taken.isAlive[1] && !taken.isOver)
        #expect(taken.prestige[1] == again.prestige[1] - 76 && taken.owner[a + 1] == 0)
    }

    @Test func losingTheCapitalEndsAPeople() {
        var options = NascenteOptions()
        options.players = 3
        var state = try! Rules.newGame(options: options, seed: 3)
        (state.turn, state.first) = (0, 0)
        let capital = state.villages.first { $0.owner == 1 }!.tile, spring = state.goods.firstIndex(of: .spring)!
        state.villages.append(Village(tile: spring, owner: 1))
        state.villages.sort { $0.tile < $1.tile }
        state.troops = [troop(.spear, capital), troop(.spear, spring, 1), troop(.spear, state.villages.first { $0.owner == 2 }!.tile, 2)].sorted { $0.tile < $1.tile }
        let next = Rules.applying(.take(capital), to: state)!
        #expect(!next.isAlive[1] && next.troops.allSatisfy { $0.owner != 1 } && next.village(at: spring)!.owner == NascenteState.nobody && !next.isOver)
        #expect(!next.village(at: capital)!.isCapital && next.villages.count { $0.owner == 0 } == 2)
        // A vila sem povo se toma na hora, mesmo por quem acabou de chegar.
        var free = next
        free.troops.append(Troop(tile: spring, owner: 0, kind: .spear, home: -1, hasMoved: true))
        free.troops.sort { $0.tile < $1.tile }
        #expect(Rules.applying(.take(spring), to: free)!.village(at: spring)!.owner == 0)
        // A vez pula quem caiu.
        #expect(Rules.applying(.endTurn, to: next)!.turn == 2)
        state.isPerson = [false, true, false]
        #expect(Rules.applying(.take(capital), to: state)!.isOver, "sem mais pessoas, a partida acaba")
        state.isPerson = [false, true, true]
        #expect(!Rules.applying(.take(capital), to: state)!.isOver, "quem ficou continua jogando")
    }

    /// Avisa só na vez seguinte à perda, seja qual for o lugar de quem perdeu e de quem começou.
    @Test(arguments: 0..<3, 0..<3) func lossesAreToldOnce(first: Int, victim: Int) {
        var options = NascenteOptions()
        options.players = 3
        var state = try! Rules.newGame(options: options, seed: 3)
        let taker = (victim + 1) % 3, spring = state.goods.firstIndex(of: .spring)!
        (state.turn, state.first) = (taker, first)
        state.villages.append(Village(tile: spring, owner: victim))
        state.villages.sort { $0.tile < $1.tile }
        state.troops.append(troop(.spear, spring, taker))
        state.troops.sort { $0.tile < $1.tile }
        state.seen[victim].insert(spring)
        state = Rules.applying(.take(spring), to: state)!
        func told(_ state: NascenteState) -> Int {
            #expect(state.losses(of: victim).count == Rules.view(of: state, for: Seat(victim)).losses(of: 0).count)
            return state.losses(of: victim).count
        }
        while state.turn != victim { state = Rules.applying(.endTurn, to: state)! }
        #expect(told(state) == 1)
        var back = state
        back.villages[back.index(ofVillage: spring)!].owner = victim
        #expect(told(back) == 0, "a vila retomada não é mais uma perda")
        repeat { state = Rules.applying(.endTurn, to: state)! } while state.turn != victim
        #expect(told(state) == 0)
    }

    @Test func villagesGrowAndChoose() {
        var state = field([]) { ($0.goods[1], $0.goods[14]) = (.soil, .fruit); $0.skills[0] = Skill.farming.bit }
        state = Rules.applying(.work(.farm, at: 1), to: state)!
        #expect(state.villages[0].growth == 2 && state.food[0] == 46 && state.works[1] == .farm)
        #expect(Rules.applying(.work(.farm, at: 1), to: state) == nil)
        state = Rules.applying(.work(.gather, at: 14), to: state)!
        #expect(state.phase == .choose(village: 0) && state.villages[0].level == 2 && state.villages[0].growth == 0)
        #expect(Rules.applying(.endTurn, to: state) == nil && Rules.applying(.choose(.borders), to: state) == nil)
        #expect(Rules.legalMoves(in: state) == [.choose(.granary), .choose(.bounty)])
        #expect(Rules.applying(.choose(.bounty), to: state)!.food[0] == state.food[0] + 5)
        #expect(Rules.applying(.choose(.granary), to: state)!.income(0) == state.income(0) + 1)
    }

    @Test func roadsAndMarketsPay() {
        let state = field([]) {
            $0.villages.insert(Village(tile: 3, owner: 0), at: 1)
            for tile in [2, 3, 4] { ($0.owner[tile], $0.home[tile]) = (0, 3) }
            $0.skills[0] = Skill.riding.bit | Skill.roads.bit | Skill.farming.bit | Skill.feasts.bit | Skill.trade.bit
            ($0.goods[4], $0.works[4]) = (.none, .farm)
        }
        #expect(state.income(0) == 4 && state.linked(0).isEmpty)
        let half = Rules.applying(.work(.road, at: 1), to: state)!, road = Rules.applying(.work(.road, at: 2), to: half)!
        #expect(half.linked(0).isEmpty && road.linked(0) == [3] && road.income(0) == 5)
        var couriers = road
        couriers.skills[0] |= Skill.couriers.bit
        #expect(couriers.income(0) == 6)
        #expect(Rules.applying(.work(.market, at: 2), to: road)!.income(0) == 5, "a feira não toca a roça")
    }

    @Test func skillsFollowTheirBranch() {
        let state = field([])
        #expect(Rules.applying(.study(.feasts), to: state) == nil)
        let next = Rules.applying(.study(.farming), to: state)!
        #expect(next.food[0] == 45 && next.knows(.farming, 0) && Rules.applying(.study(.farming), to: next) == nil)
        #expect(next.cost(of: .feasts, for: 0) == 9)
        var school = next
        school.lessons[0] = 1
        #expect(Rules.applying(.study(.feasts), to: school)!.food[0] == 40)
    }

    @Test func everyoneGetsTheSameTurns() throws {
        var options = NascenteOptions()
        options.rounds = 15
        for seed in 0..<4 {
            var state = try Rules.newGame(options: options, seed: UInt64(seed)), turns = [0, 0, 0]
            while !state.isOver {
                turns[state.turn] += 1
                state = Rules.applying(.endTurn, to: state)!
            }
            #expect(turns == [15, 15, 15])
        }
    }

    /// A lista perde o começo quando a rodada vira, e a mesma jogada pode acrescentar algo no fim.
    @Test func freshNewsSurvivesTrimming() {
        func news(_ rounds: ClosedRange<Int>) -> [News] { rounds.map { News(event: .founded(0, at: $0), round: $0, witnesses: 1) } }
        #expect(News.fresh(from: news(1...4), to: news(1...6)) == news(5...6))
        #expect(News.fresh(from: news(1...4), to: news(3...5)) == news(5...5))
        #expect(News.fresh(from: news(1...4), to: news(3...4)).isEmpty)
        #expect(News.fresh(from: news(1...4), to: news(1...2)).isEmpty && News.fresh(from: news(1...4), to: []).isEmpty)
        #expect(News.fresh(from: [], to: news(1...2)) == news(1...2))
    }

    @Test func conquestCountsVillages() {
        func last(_ aim: NascenteOptions.Aim) -> NascenteState {
            var options = NascenteOptions()
            (options.players, options.aim, options.rounds) = (2, aim, 15)
            var state = try! Rules.newGame(options: options, seed: 2)
            (state.round, state.turn, state.first, state.prestige) = (15, 1, 0, [100, 900])
            state.villages.append(Village(tile: options.grid.count - 1, owner: 0))
            return Rules.applying(.endTurn, to: state)!
        }
        #expect(last(.prestige).phase == .over(winners: [1]) && last(.conquest).phase == .over(winners: [0]))
    }

    @Test func shotsShowWhereTheyCameFrom() {
        let a = 14 * 4 + 4
        let state = field([troop(.engine, a), troop(.spear, a + 3, 1)]) { $0.seen[1] = TileSet(); $0.seen[1].insert(a + 3) }
        let next = Rules.applying(.strike(from: a, to: a + 3), to: state)!
        #expect(next.seen[1].contains(a) && !next.seen[1].contains(a + 1) && Rules.view(of: next, for: Seat(1)).news.count == 1)
    }

    @Test func revealingCannotBeUndone() {
        let a = 14 * 4 + 4
        let known = field([troop(.spear, a)]), step = NascenteMove.step(from: a, to: a + 1)
        #expect(!Rules.reveals(step, from: known, to: Rules.applying(step, to: known)!))
        let dark = field([troop(.spear, a)]) { $0.seen[0] = TileSet(); for tile in $0.grid.disk(a, 1) { $0.seen[0].insert(tile) } }
        #expect(Rules.reveals(step, from: dark, to: Rules.applying(step, to: dark)!))
        #expect(Rules.reveals(.endTurn, from: known, to: Rules.applying(.endTurn, to: known)!))
    }
}
