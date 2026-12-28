import Foundation
import SuiteCore
import SuiteTestSupport
import Testing
@testable import CoroaRules

private struct Broken: Error { let text: String }

/// O que vale em toda posição, em qualquer lugar da aventura.
private func check(_ state: CoroaState) throws {
    func require(_ holds: Bool, _ text: String) throws { if !holds { throw Broken(text: "\(text) em \(state.spot), \(state.scene)") } }
    try require((2...4).contains(state.party.count) && Set(state.party.map(\.kind)).count == state.party.count, "grupo")
    for hero in state.party {
        try require((0...hero.stats.life).contains(hero.life), "vida de \(hero)")
        try require((0...hero.stats.energy).contains(hero.energy), "energia de \(hero)")
        try require((1...Hero.topLevel).contains(hero.level) && hero.experience >= 0, "nível de \(hero)")
        for slot in GearSlot.allCases { if let item = hero[slot] { try require(item.slot == slot && item.fits(hero.kind), "equipamento de \(hero)") } }
    }
    try require(state.gold >= 0, "ouro")
    let order = state.bag.map { Item.allCases.firstIndex(of: $0.item)! }
    try require(zip(order, order.dropFirst()).allSatisfy(<) && state.bag.allSatisfy { $0.count > 0 }, "bolsa")
    try require(state.chart.tile(state.spot.point)?.isWalkable == true && !state.isBlocked(state.spot.point), "lugar")
    if let battle = state.battle {
        try require(battle.heroes.count == state.party.count, "estados")
        try require(battle.foes.allSatisfy { (0...$0.topLife).contains($0.life) }, "vida dos monstros")
        if battle.outcome == nil {
            guard let turn = battle.turn else { throw Broken(text: "ninguém decide") }
            try require(!state.party[turn].isDown && battle.heroes[turn].sleep == 0, "vez de quem não pode agir")
            try require(battle.foes.contains { $0.life > 0 }, "sem inimigos")
            try require(state.turnOrder(5).first == .hero(turn), "ordem")
        } else {
            try require(battle.turn == nil, "vez depois do fim")
        }
    } else {
        try require(state.party.allSatisfy { !$0.isDown }, "alguém caído fora da batalha")
    }
    try require(state.marks.isSuperset(of: Mark.shards) || state.scene != .ended, "fim sem a coroa")
}

/// Uma jogada ao acaso que a regra aceita.
private func pick(_ state: CoroaState, _ random: inout SeededGenerator) -> CoroaRules.Move? {
    var moves: [CoroaRules.Move] = []
    let kinds = state.party.map(\.kind)
    switch state.scene {
    case .field:
        if random.chance(4, in: 5) { moves = GridDirection.allCases.map { .walk($0) } + [.interact, .interact] }
        else {
            for stack in state.bag {
                for kind in kinds {
                    moves.append(.use(stack.item, kind))
                    if let slot = stack.item.slot { moves.append(.equip(kind, slot, stack.item)) }
                }
            }
            for kind in kinds {
                for slot in GearSlot.allCases { moves.append(.equip(kind, slot, nil)) }
                for skill in Skill.allCases { moves += kinds.map { .cast(skill, by: kind, on: $0) } }
            }
            moves += Place.towns.map { .travel($0) }
        }
    case .message: moves = [.proceed]
    case .shop(let shop):
        moves = [.leave] + shop.items.map { .buy($0, 1) } + state.bag.map { .sell($0.item, $0.count) }
    case .inn: moves = [.leave, .rest]
    case .battle(let battle):
        if battle.outcome != nil { moves = [.collect] } else {
            for index in 0..<4 {
                moves += [.fight(.attack(index)), .fight(.attack(index))]
                moves += Skill.allCases.map { .fight(.skill($0, index)) }
                moves += state.bag.map { .fight(.item($0.item, index)) }
            }
            moves += [.fight(.defend), .fight(.flee)]
        }
    case .ended: return nil
    }
    moves = moves.filter { CoroaRules.applying($0, to: state) != nil }
    return random.element(of: moves)
}

/// Todas as posições de uma aventura inteira.
private func walkthrough(_ options: CoroaOptions = CoroaOptions(), _ style: Bot.Style = .careful, seed: UInt64 = 3,
                         _ watch: @escaping (CoroaState) -> Void) throws -> Bot.Report {
    try Bot.adventure(options, style, seed: seed, withDragon: true, watch: watch)
}

@Suite struct AdventureTests {
    /// Vale também num sistema em inglês, que escreveria "1,000".
    @Test func amountsAreWrittenInPortuguese() {
        #expect(counted(1000, "moeda", "moedas") == "1.000 moedas" && counted(1, "moeda", "moedas") == "1 moeda")
    }

    /// De cada trecho da aventura, um passeio ao acaso, com salvar, abrir, desfazer e refazer.
    @Test func randomPlayKeepsTheRules() throws {
        var starts: [CoroaState] = [], count = 0
        _ = try walkthrough { state in
            count += 1
            if count % 450 == 0 { starts.append(state) }
        }
        #expect(starts.count >= 10)
        for (seed, start) in starts.enumerated() {
            let options = CoroaOptions(difficulty: CoroaOptions.Difficulty.allCases[seed % 3], journey: Journey(start))
            try checkRules(CoroaRules.self, options: options, seed: UInt64(seed), maxMoves: 250, choose: pick, invariant: check)
        }
        for seed in 0..<6 as Range<UInt64> {
            try checkRules(CoroaRules.self, seed: seed, maxMoves: 400, choose: pick, invariant: check)
        }
    }

    /// A tela conta a batalha acontecimento por acontecimento e tem de chegar ao mesmo lugar que a regra.
    @Test func replayEndsWhereTheRulesDo() throws {
        var old: CoroaState?, turns = 0, failure: String?
        let report = try walkthrough { new in
            defer { old = new }
            do { try check(new) } catch { failure = failure ?? "\(error)" }
            guard failure == nil, let old, let battle = new.battle, var end = Replay(new) else { return }
            guard battle != old.battle, var replay = old.battle == nil ? Replay(before: old, opening: new) : Replay(old) else { return }
            turns += 1
            for event in battle.events { replay.apply(event) }
            // Quem vai decidir já baixou a guarda, e a espera não aparece na tela.
            for slot in replay.heroes.indices.map(Slot.hero) + replay.foes.indices.map(Slot.foe) {
                for keep in [false] {
                    replay[slot].condition.isDefending = keep
                    end[slot].condition.isDefending = keep
                }
                replay[slot].condition.wait = 0
                end[slot].condition.wait = 0
            }
            var same = replay.foes == end.foes && replay.monsters == end.monsters
            // Vencer sobe de nível e levanta quem caiu, o que a tela mostra depois.
            if case .won = battle.outcome {} else { same = same && replay.heroes == end.heroes }
            if !same { failure = "\(battle.events)\n\(replay)\n\(end)" }
        }
        #expect(failure == nil)
        #expect(turns > 500)
        #expect(report.isDone)
    }

    /// Abrir uma partida refaz as jogadas; por isso cada mapa começa um histórico novo.
    @Test func savedGamesStaySmall() throws {
        var biggest = 0
        var states: [CoroaState] = []
        _ = try walkthrough { state in if state.scene == .field, state.steps % 500 == 0 { states.append(state) } }
        for state in states { biggest = max(biggest, try JSONEncoder().encode(state).count) }
        #expect(biggest > 0 && biggest < 8000)
    }

    /// Faixas largas em volta do que foi medido, para um ajuste não estragar a dificuldade sem ninguém ver.
    @Test(arguments: CoroaOptions.Difficulty.allCases)
    func difficultyStaysInItsBand(_ difficulty: CoroaOptions.Difficulty) throws {
        var falls = 0
        for seed in 1...4 as ClosedRange<UInt64> {
            for style in [Bot.Style.novice, .careful] {
                let report = try Bot.adventure(CoroaOptions(difficulty: difficulty), style, seed: seed)
                #expect(report.isDone)
                #expect((80...1500).contains(report.fights))
                falls += report.state.defeats
            }
        }
        let band = switch difficulty {
        case .easy: 0...8
        case .normal: 2...28
        case .hard: 12...80
        }
        #expect(band.contains(falls), "\(falls) quedas em oito aventuras")
    }

    @Test(arguments: CoroaOptions.Encounters.allCases)
    func everyEncounterRateCanBeFinished(_ encounters: CoroaOptions.Encounters) throws {
        #expect(try Bot.adventure(CoroaOptions(encounters: encounters), .careful, seed: 5).isDone)
    }
}

@Suite struct KingdomTests {
    /// Casas aonde se chega a pé, com ou sem a grade aberta. Baús, pessoas e chefes ocupam a casa.
    private func reach(_ chart: Chart, from start: GridPoint, opensGate: Bool, beatsBoss: Bool = true) -> Set<GridPoint> {
        var seen: Set = [start], queue = [start]
        while let point = queue.popLast() {
            for direction in GridDirection.allCases {
                let next = point.moved(direction)
                guard !seen.contains(next), chart.tile(next)?.isWalkable == true else { continue }
                switch chart.thing(next) {
                case nil: break
                case .gate where opensGate, .boss where beatsBoss, .barrier where opensGate: break
                default:
                    seen.insert(next)
                    continue
                }
                seen.insert(next)
                queue.append(next)
            }
        }
        return seen
    }

    @Test(arguments: Place.allCases)
    func everythingCanBeReached(_ place: Place) throws {
        let chart = Atlas.chart(place)
        let doors = chart.things.filter { if case .passage = $0.value { true } else { false } }.map(\.key)
        #expect(!doors.isEmpty)
        for door in doors {
            let all = reach(chart, from: door, opensGate: true)
            #expect(chart.things.keys.allSatisfy(all.contains), "\(place) a partir de \(door)")
        }
        let levers = chart.things.filter { if case .lever = $0.value { true } else { false } }.map(\.key)
        let gates = chart.things.values.count { if case .gate = $0 { true } else { false } }
        #expect(levers.count == min(1, gates))
        // A alavanca fica do lado de quem entra; quem não venceu o chefe também chega a ela.
        if let lever = levers.first, let entry = chart.letters["X"] ?? chart.letters["D"] {
            #expect(reach(chart, from: entry, opensGate: false, beatsBoss: false).contains(lever))
        }
    }

    /// Cada passagem leva a uma casa que traz de volta.
    @Test func everyPassageReturns() {
        for place in Place.allCases {
            for (point, thing) in Atlas.chart(place).things {
                guard case .passage(let other, let letter) = thing else { continue }
                let there = Atlas.chart(other).letters[letter]
                guard let there, case .passage(let back, let home) = Atlas.chart(other).thing(there) else {
                    Issue.record("\(place) \(point) não tem volta")
                    continue
                }
                #expect(back == place && Atlas.chart(back).letters[home] == point)
            }
        }
    }

    @Test func everythingIsDescribed() {
        for item in Item.allCases {
            #expect(!item.name.isEmpty && !item.text.isEmpty)
            #expect(item.salePrice < item.price)
            if item.slot != nil { #expect(HeroKind.allCases.contains(where: item.fits)) }
        }
        for skill in Skill.allCases { #expect(!skill.name.isEmpty) }
        for monster in Monster.allCases {
            #expect(monster.stats.life > 0 && monster.experience > 0 && !monster.name.isEmpty)
            #expect(!monster.resistances.contains { $0 == monster.weakness })
        }
        for hero in HeroKind.allCases { #expect(hero.lessons.map(\.level) == hero.lessons.map(\.level).sorted()) }
    }
}

@Suite struct BattleTests {
    private func start(_ level: Int = 12, _ kinds: [HeroKind] = HeroKind.allCases, _ options: CoroaOptions = CoroaOptions()) throws -> CoroaState {
        var state = try CoroaRules.newGame(options: options, seed: 7)
        state.scene = .field
        state.party = kinds.map { Hero($0, level: level) }
        return state
    }

    private func fight(_ monsters: [Monster], in state: CoroaState, boss: GridPoint? = nil) -> CoroaState {
        Arena.begin(monsters, bossAt: boss, in: state)
    }

    private func play(_ command: Command, _ state: CoroaState) throws -> CoroaState {
        try #require(CoroaRules.applying(.fight(command), to: state))
    }

    /// Defende até a vez de um herói.
    private func wait(for kind: HeroKind, _ state: CoroaState) throws -> CoroaState {
        var state = state
        for _ in 0..<40 {
            let turn = try #require(state.battle?.turn)
            if state.party[turn].kind == kind { return state }
            state = try play(.defend, state)
        }
        throw Broken(text: "\(kind) não joga")
    }

    @Test func seedIsStableForever() throws {
        var state = fight([.wolf, .slime], in: try start(3, [.tome, .lia]))
        var lives: [Int] = []
        while state.battle?.outcome == nil {
            let target = try #require(state.battle?.foes.firstIndex { $0.life > 0 })
            state = try play(.attack(target), state)
            lives += state.battle!.foes.map(\.life)
        }
        let all = lives + state.party.map(\.life)
        #expect(all == [25, 15, 22, 15, 12, 15, 9, 15, 0, 15, 0, 10, 0, 0, 27, 14])
    }

    @Test func fallingCostsHalfTheGoldAndNothingElse() throws {
        for difficulty in CoroaOptions.Difficulty.allCases {
            var state = try start(1, [.tome, .lia], CoroaOptions(difficulty: difficulty))
            state.gold = 101
            state.party[0].experience = 9
            state.party[0].life = 1
            state.party[1].life = 1
            state.spot = Spot(place: .ruins1, point: Atlas.chart(.ruins1).letters["X"]!)
            state = fight([.blackKnight, .blackKnight], in: state)
            while state.battle?.outcome == nil { state = try play(.defend, state) }
            #expect(state.battle?.outcome == .lost)
            state = try #require(CoroaRules.applying(.collect, to: state))
            #expect(state.gold == (difficulty == .easy ? 101 : 51))
            #expect(state.spot == state.haven && state.party[0].experience == 9 && state.defeats == 1)
            #expect(state.party.allSatisfy { $0.life == $0.stats.life })
        }
    }

    @Test func innsAndSpringsRestoreAndBecomeHome() throws {
        var state = try start()
        state.spot = Spot(place: .ruins2, point: GridPoint(0, 0))
        let spring = Atlas.chart(.ruins2).letters["F"]!
        let side = try #require(GridDirection.allCases.first { !state.isBlocked(spring.moved($0)) })
        state.spot.point = spring.moved(side)
        state.facing = side.opposite
        state.party[0].life = 1
        state.party[1].energy = 0
        let rested = try #require(CoroaRules.applying(.interact, to: state))
        #expect(rested.haven == state.spot)
        #expect(rested.party.allSatisfy { $0.life == $0.stats.life && $0.energy == $0.stats.energy })
        state.scene = .inn(Inn(keeper: "", greeting: "", price: 61))
        #expect(CoroaRules.applying(.rest, to: state) == nil)
        state.gold = 61
        #expect(CoroaRules.applying(.rest, to: state)?.gold == 0)
    }

    @Test func fleeingPicksUpTheFallen() throws {
        var state = try start(20)
        state.party[2].life = 0
        state = fight([.slime], in: state)
        while state.battle?.outcome == nil { state = try play(.flee, state) }
        #expect(state.battle?.outcome == .fled)
        state = try #require(CoroaRules.applying(.collect, to: state))
        #expect(state.party[2].life == 1 && state.scene == .field)
    }

    @Test func aFoeIsRobbedOnlyOnce() throws {
        var state = fight([.blackKnight], in: try start(20))
        var thefts = 0
        for _ in 0..<12 {
            state = try wait(for: .nina, state)
            state = try play(.skill(.steal, 0), state)
            guard state.battle?.outcome == nil else { break }
            thefts += state.battle!.events.count { if case .stole = $0.kind { true } else if case .stoleGold = $0.kind { true } else { false } }
        }
        #expect(thefts == 1)
    }

    /// O que Nina tirou é do grupo na hora, mesmo que depois ele fuja.
    @Test func stolenGoldSurvivesAnEscape() throws {
        var found = 0
        for seed in 0..<60 as Range<UInt64> {
            var state = try start(30)
            state.random = SeededGenerator(seed: seed)
            state = try wait(for: .nina, fight([.blackKnight], in: state))
            let gold = state.gold
            state = try play(.skill(.steal, 0), state)
            guard let stolen = state.battle!.events.lazy.compactMap({ if case .stoleGold(let gold) = $0.kind { gold } else { nil } }).first,
                  state.battle?.outcome == nil else { continue }
            while state.battle?.outcome == nil { state = try play(.flee, state) }
            guard state.battle?.outcome == .fled else { continue }
            state = try #require(CoroaRules.applying(.collect, to: state))
            #expect(state.gold == gold + stolen)
            found += 1
        }
        #expect(found > 0)
    }

    @Test func bossesCannotBeFledOrPutToSleep() throws {
        var state = fight([.dragon], in: try start(25), boss: GridPoint(1, 1))
        #expect(CoroaRules.applying(.fight(.flee), to: state) == nil)
        for _ in 0..<4 {
            state = try wait(for: .lia, state)
            state = try play(.skill(.lull, nil), state)
            #expect(state.battle?.foes[0].condition.sleep == 0)
        }
    }

    @Test func nervalTurnsIntoHisShadow() throws {
        var state = try start(30)
        state = fight([.nerval], in: state, boss: GridPoint(1, 1))
        guard case .battle(var battle) = state.scene else { return }
        battle.foes[0].life = 1
        state.scene = .battle(battle)
        while state.battle?.foes[0].kind == .nerval { state = try play(.attack(0), state) }
        let foe = try #require(state.battle?.foes[0])
        #expect(foe.kind == .shadowKing && foe.life > foe.topLife / 2 && state.battle?.outcome == nil)
    }

    @Test func theFallenRiseWithSaltsOrRouse() throws {
        for usesSalts in [true, false] {
            var state = try start(16)
            state.add(.salts)
            state.party[1].life = 0
            state = fight([.slime], in: state)
            #expect(CoroaRules.applying(.fight(.item(.salts, 0)), to: state) == nil)
            #expect(CoroaRules.applying(.fight(.item(.herb, 1)), to: state) == nil)
            state = try wait(for: .bento, state)
            state = try play(usesSalts ? .item(.salts, 1) : .skill(.rouse, 1), state)
            #expect(!state.party[1].isDown)
        }
    }

    @Test func weaknessesHurtMore() throws {
        let state = try wait(for: .lia, fight([.slime, .crab], in: start(12)))
        func damage(_ foe: Int) throws -> (Int, Bool)? {
            try play(.skill(.spark, foe), state).battle!.events.lazy.compactMap { event -> (Int, Bool)? in
                if case .damage(let amount, _, let isWeak) = event.kind, event.slot == .foe(foe) { (amount, isWeak) } else { nil }
            }.first
        }
        let (slime, crab) = (try #require(try damage(0)), try #require(try damage(1)))
        #expect(slime.1 && !crab.1 && slime.0 > crab.0 * 2)
    }

    @Test func provokingDrawsTheBlows() throws {
        var onTome = 0, onOthers = 0
        var state = fight([.livingArmor, .livingArmor], in: try start(18))
        for _ in 0..<10 {
            state = try wait(for: .tome, state)
            state.party[0].restore()
            state = try play(.skill(.taunt, nil), state)
            for event in state.battle!.events { if case .damage = event.kind, !event.slot.isFoe { if event.slot.index == 0 { onTome += 1 } else { onOthers += 1 } } }
        }
        #expect(onTome > onOthers)
    }

    @Test func everyoneLearnsFromAVictoryAndNobodyStaysDown() throws {
        var state = try start(5)
        state.party[1].life = 0
        state = fight([.slime], in: state)
        while state.battle?.outcome == nil { state = try play(.attack(0), state) }
        guard case .won(let spoils) = state.battle?.outcome else { throw Broken(text: "não venceu") }
        #expect(spoils.experience > 0 && state.party.allSatisfy { !$0.isDown && $0.experience == spoils.experience })
    }

    @Test func chestsOpenOnceAndAJourneyContinues() throws {
        var state = try start()
        let chest = Atlas.chart(.ruins1).letters["2"]!
        state.spot = Spot(place: .ruins1, point: chest)
        let side = try #require(GridDirection.allCases.first { !state.isBlocked(chest.moved($0)) })
        state.spot.point = chest.moved(side)
        state.facing = side.opposite
        let gold = state.gold
        state = try #require(CoroaRules.applying(.interact, to: state))
        state = try #require(CoroaRules.applying(.proceed, to: state))
        #expect(state.gold == gold + 80)
        #expect(CoroaRules.applying(.interact, to: state) == nil)
        let again = try CoroaRules.newGame(options: CoroaOptions(difficulty: .hard, journey: Journey(state)), seed: 99)
        #expect(again.gold == state.gold && again.marks == state.marks && again.difficulty == .hard)
    }

    @Test func barriersOpenWithTheirShards() throws {
        var state = try start()
        state.spot = Spot(place: .world, point: Atlas.chart(.world).letters["1"]!)
        for (letter, marks) in [("B", [Mark.ruby]), ("R", [Mark.sapphire]), ("S", Mark.shards)] as [(Character, [String])] {
            let point = Atlas.chart(.world).letters[letter]!
            state.marks = []
            #expect(state.isBlocked(point))
            state.marks = Set(marks)
            #expect(!state.isBlocked(point))
        }
    }

    /// Sem uma moeda, ainda dá para lutar, cair, acordar curado e juntar ouro.
    @Test func aPennilessPartyCanGoOn() throws {
        var state = try start(1, [.tome, .lia])
        (state.gold, state.bag) = (0, [])
        var bot = try Bot(CoroaOptions(), .careful, seed: 2)
        bot.state = state
        try bot.train(to: 4, near: .village)
        #expect(bot.state.gold > 0)
    }

    @Test func routesStopBesideThings() throws {
        var state = try start()
        state.spot = Spot(place: .village, point: GridPoint(12, 8))
        let elder = Atlas.chart(.village).letters["E"]!
        for step in try #require(state.route(to: elder)).dropLast() { state = try #require(CoroaRules.applying(.walk(step), to: state)) }
        #expect(GridDirection.allCases.contains { state.spot.point.moved($0) == elder })
        #expect(state.route(to: GridPoint(-1, 0)) == nil)
    }
}
