import SuiteCore

/// Um lugar na batalha.
public struct Slot: Codable, Hashable, Sendable {
    public let isFoe: Bool
    public let index: Int

    public static func hero(_ index: Int) -> Slot { Slot(isFoe: false, index: index) }
    public static func foe(_ index: Int) -> Slot { Slot(isFoe: true, index: index) }
}

/// O que cada um carrega só durante a batalha. Os números são turnos que faltam.
public struct Condition: Codable, Equatable, Sendable {
    public internal(set) var isPoisoned = false
    public internal(set) var sleep = 0
    public internal(set) var blind = 0
    public internal(set) var might = 0
    public internal(set) var guarded = 0
    public internal(set) var taunt = 0
    public internal(set) var isDefending = false
    /// Tempo até agir. Age quem tem o menor.
    var wait = 0

    mutating func endTurn() {
        blind = max(0, blind - 1)
        might = max(0, might - 1)
        guarded = max(0, guarded - 1)
        taunt = max(0, taunt - 1)
    }

    mutating func clear() {
        isPoisoned = false
        sleep = 0
        blind = 0
    }

    public mutating func receive(_ ailment: Ailment, turns: Int) {
        switch ailment {
        case .poison: isPoisoned = true
        case .sleep: sleep = turns
        case .blind: blind = turns
        }
    }

    public mutating func receive(_ boon: Boon, turns: Int) {
        switch boon {
        case .might: might = turns
        case .guarded: guarded = turns
        case .taunt:
            taunt = turns
            guarded = max(guarded, turns)
        }
    }
}

public struct Foe: Codable, Equatable, Sendable {
    public internal(set) var kind: Monster
    public internal(set) var life: Int
    public internal(set) var topLife: Int
    public internal(set) var condition = Condition()
    var wasRobbed = false
}

/// O que aconteceu na última jogada, na ordem, para a tela mostrar.
public struct BattleEvent: Codable, Equatable, Sendable {
    public enum Kind: Codable, Equatable, Sendable {
        case attack, defend
        case skill(Skill)
        case item(Item)
        case damage(Int, isCritical: Bool, isWeak: Bool)
        case heal(Int)
        case energy(Int)
        case miss
        /// Tentativa de efeito que não pegou.
        case unaffected
        case ailment(Ailment, turns: Int)
        case cured
        case boon(Boon, turns: Int)
        case fall
        case rise(Int)
        case sleeping
        case woke
        case stole(Item)
        case stoleGold(Int)
        case stoleNothing
        case fled, flightFailed
        case transform(Monster, life: Int)
        /// Fim do turno: os efeitos encurtam.
        case endTurn
    }

    public let kind: Kind
    /// Quem agiu ou em quem o efeito caiu.
    public let slot: Slot
}

public struct Spoils: Codable, Equatable, Sendable {
    public internal(set) var experience = 0
    public internal(set) var gold = 0
    public internal(set) var items: [Item] = []
    public internal(set) var levelUps: [LevelUp] = []
}

public enum Command: Codable, Equatable, Sendable {
    case attack(Int)
    /// O alvo é a posição do inimigo ou do herói, conforme a mira da técnica.
    case skill(Skill, Int?)
    case item(Item, Int?)
    case defend
    case flee
}

public struct Battle: Codable, Equatable, Sendable {
    public enum Outcome: Codable, Equatable, Sendable {
        case won(Spoils)
        case lost
        case fled
    }

    /// Na mesma ordem do grupo.
    public internal(set) var heroes: [Condition]
    public internal(set) var foes: [Foe]
    /// O herói que decide agora.
    public internal(set) var turn: Int?
    public internal(set) var events: [BattleEvent] = []
    public internal(set) var outcome: Outcome?
    /// Onde estava o chefe, no mapa.
    let bossPoint: GridPoint?
    var flightTries = 0
    var stolenGold = 0

    public var isBoss: Bool { bossPoint != nil }
}

// MARK: Contas

/// Aplica as regras de batalha a uma posição que está em batalha.
struct Arena {
    var state: CoroaState
    var battle: Battle

    init(_ state: CoroaState, _ battle: Battle) {
        self.state = state
        self.battle = battle
        self.battle.events = []
    }

    var result: CoroaState {
        var copy = state
        copy.scene = .battle(battle)
        return copy
    }

    static func begin(_ monsters: [Monster], bossAt point: GridPoint?, in state: CoroaState) -> CoroaState {
        var arena = Arena(state, Battle(
            heroes: state.party.map { _ in Condition() },
            foes: monsters.map { kind in
                let life = topLife(kind, state.difficulty)
                return Foe(kind: kind, life: life, topLife: life)
            },
            bossPoint: point))
        arena.state.battles += 1
        for slot in arena.everyone { arena[slot].wait = arena.delay(slot) * (50 + arena.state.random.int(below: 51)) / 100 }
        arena.runUntilHero()
        return arena.result
    }

    static func topLife(_ kind: Monster, _ difficulty: CoroaOptions.Difficulty) -> Int {
        kind.stats.life * difficulty.life / 100
    }

    // MARK: Consulta

    var everyone: [Slot] { state.party.indices.map(Slot.hero) + battle.foes.indices.map(Slot.foe) }
    var standingHeroes: [Int] { state.party.indices.filter { !state.party[$0].isDown } }
    var standingFoes: [Int] { battle.foes.indices.filter { battle.foes[$0].life > 0 } }

    subscript(slot: Slot) -> Condition {
        get { slot.isFoe ? battle.foes[slot.index].condition : battle.heroes[slot.index] }
        set {
            if slot.isFoe { battle.foes[slot.index].condition = newValue } else { battle.heroes[slot.index] = newValue }
        }
    }

    func life(_ slot: Slot) -> Int { slot.isFoe ? battle.foes[slot.index].life : state.party[slot.index].life }
    func topLife(_ slot: Slot) -> Int {
        slot.isFoe ? battle.foes[slot.index].topLife : state.party[slot.index].stats.life
    }

    func stats(_ slot: Slot) -> Stats {
        guard slot.isFoe else { return state.party[slot.index].stats }
        var stats = battle.foes[slot.index].kind.stats
        stats.attack = stats.attack * state.difficulty.power / 100
        stats.magic = stats.magic * state.difficulty.power / 100
        return stats
    }

    func delay(_ slot: Slot) -> Int {
        let actions = slot.isFoe ? battle.foes[slot.index].kind.spec.actions : 1
        return 60_000 / (stats(slot).agility + 25) / actions
    }

    /// Os próximos a agir, se ninguém cair nem mudar de velocidade. O primeiro é quem age agora.
    func order(_ count: Int) -> [Slot] {
        var waits = everyone.filter { life($0) > 0 }.map { (slot: $0, wait: self[$0].wait) }
        guard !waits.isEmpty else { return [] }
        return (0..<count).map { _ in
            let next = waits.indices.min { waits[$0].wait < waits[$1].wait }!
            defer { waits[next].wait += delay(waits[next].slot) }
            return waits[next].slot
        }
    }

    // MARK: Turnos

    mutating func note(_ kind: BattleEvent.Kind, _ slot: Slot) { battle.events.append(BattleEvent(kind: kind, slot: slot)) }

    /// Os monstros agem até chegar a vez de um herói ou a batalha acabar.
    mutating func runUntilHero() {
        battle.turn = nil
        while !settle() {
            let slot = order(1)[0]
            let elapsed = self[slot].wait
            for other in everyone where life(other) > 0 { self[other].wait -= elapsed }
            self[slot].isDefending = false
            if self[slot].isPoisoned {
                let share = slot.isFoe && battle.foes[slot.index].kind.isBoss ? 40 : 12
                hurt(slot, max(1, topLife(slot) / share))
                if life(slot) == 0 { continue }
            }
            if self[slot].sleep > 0 {
                self[slot].sleep -= 1
                note(self[slot].sleep == 0 ? .woke : .sleeping, slot)
                endTurn(slot)
                continue
            }
            if !slot.isFoe {
                battle.turn = slot.index
                return
            }
            foeActs(slot)
            endTurn(slot)
        }
    }

    mutating func endTurn(_ slot: Slot) {
        self[slot].endTurn()
        self[slot].wait += delay(slot)
        note(.endTurn, slot)
    }

    /// Fecha a batalha se um dos lados caiu.
    private mutating func settle() -> Bool {
        if battle.outcome != nil { return true }
        if standingHeroes.isEmpty {
            battle.outcome = .lost
            return true
        }
        guard standingFoes.isEmpty else { return false }
        var spoils = Spoils()
        spoils.gold = battle.stolenGold
        for foe in battle.foes {
            spoils.experience += foe.kind.experience
            spoils.gold += foe.kind.gold
            if state.random.chance(1, in: foe.kind.spec.lootOdds) { spoils.items.append(foe.kind.spec.loot) }
        }
        if !battle.isBoss { spoils.experience = spoils.experience * state.encounters.lesson / 100 }
        if !battle.isBoss { spoils.gold = spoils.gold * state.encounters.lesson / 100 }
        state.gold += spoils.gold
        for item in spoils.items { state.add(item) }
        for index in state.party.indices {
            if state.party[index].isDown { state.party[index].life = 1 }
            if let levelUp = state.party[index].gain(spoils.experience) { spoils.levelUps.append(levelUp) }
        }
        battle.outcome = .won(spoils)
        return true
    }

    // MARK: Efeitos

    mutating func hurt(_ slot: Slot, _ amount: Int, isCritical: Bool = false, isWeak: Bool = false) {
        note(.damage(amount, isCritical: isCritical, isWeak: isWeak), slot)
        let left = max(0, life(slot) - amount)
        if slot.isFoe { battle.foes[slot.index].life = left } else { state.party[slot.index].life = left }
        guard left == 0 else { return }
        let wait = self[slot].wait
        self[slot] = Condition()
        self[slot].wait = wait
        if slot.isFoe, battle.foes[slot.index].kind == .nerval {
            // A segunda forma toma o lugar da primeira.
            let life = Self.topLife(.shadowKing, state.difficulty)
            battle.foes[slot.index] = Foe(kind: .shadowKing, life: life, topLife: life)
            battle.foes[slot.index].condition.wait = delay(slot)
            note(.transform(.shadowKing, life: life), slot)
        } else {
            note(.fall, slot)
        }
    }

    mutating func heal(_ slot: Slot, _ amount: Int) {
        let gained = min(amount, topLife(slot) - life(slot))
        if slot.isFoe { battle.foes[slot.index].life += gained } else { state.party[slot.index].life += gained }
        note(.heal(gained), slot)
    }

    private mutating func wobble(_ value: Double) -> Int {
        max(1, Int(value * Double(90 + state.random.int(below: 21)) / 100))
    }

    private mutating func strike(_ actor: Slot, _ target: Slot, power: Double, pierces: Bool) {
        let isHidden = self[actor].blind > 0 && state.random.chance(1, in: 2)
        if isHidden || (!pierces && state.random.chance(1, in: 28)) { return note(.miss, target) }
        let attack = Double(stats(actor).attack) * (self[actor].might > 0 ? 1.3 : 1)
        let defense = pierces ? 0 : Double(stats(target).defense)
        let odds = actor.isFoe ? 40 : state.party[actor.index].kind == .nina ? 8 : 20
        let isCritical = state.random.chance(1, in: odds)
        let raw = attack * attack / (attack + defense) * power * (isCritical ? 1.6 : 1)
        land(actor, target, raw, isCritical: isCritical, isWeak: false)
    }

    private mutating func land(_ actor: Slot, _ target: Slot, _ raw: Double, isCritical: Bool, isWeak: Bool) {
        var value = raw
        if self[target].guarded > 0 { value *= 0.65 }
        if self[target].isDefending { value *= 0.5 }
        hurt(target, wobble(value), isCritical: isCritical, isWeak: isWeak)
        if self[target].sleep > 0, life(target) > 0 {
            self[target].sleep = 0
            note(.woke, target)
        }
    }

    private mutating func burst(_ actor: Slot, _ target: Slot, raw: Double, element: Element?) {
        var value = raw
        var isWeak = false
        if target.isFoe, let element {
            let kind = battle.foes[target.index].kind
            isWeak = kind.weakness == element
            if isWeak { value *= 1.5 }
            if kind.resistances.contains(element) { value *= 0.5 }
        }
        land(actor, target, value, isCritical: false, isWeak: isWeak)
    }

    private mutating func afflict(_ target: Slot, _ ailment: Ailment, chance: Int) {
        let isImmune = target.isFoe ? battle.foes[target.index].kind.isBoss && ailment != .poison
            : state.party[target.index].charm == .clearAmulet
        guard !isImmune, state.random.chance(chance, in: 100) else { return note(.unaffected, target) }
        let turns = ailment == .poison ? 0 : 2 + state.random.int(below: 2)
        self[target].receive(ailment, turns: turns)
        note(.ailment(ailment, turns: turns), target)
    }

    static func healing(_ stats: Stats, _ power: Double) -> Int { Int((14 + Double(stats.magic) * 1.7) * power) }

    /// Executa uma técnica já paga.
    mutating func perform(_ skill: Skill, by actor: Slot, on targets: [Slot]) {
        let spec = skill.spec
        note(.skill(skill), actor)
        let stats = stats(actor)
        for target in targets {
            if let power = spec.strike {
                for _ in 0..<spec.hits where life(target) > 0 { strike(actor, target, power: power, pierces: spec.pierces) }
            }
            if let power = spec.spell {
                let magic = Double(stats.magic)
                let raw = magic * magic / (magic + Double(self.stats(target).spirit)) * power
                burst(actor, target, raw: raw, element: spec.element)
            }
            if spec.revives {
                raise(target)
            } else if let power = spec.heal {
                heal(target, Self.healing(stats, power))
            }
            if spec.cures {
                self[target].clear()
                note(.cured, target)
            }
            if let boon = spec.boon {
                // O turno em que o efeito nasce não conta.
                let turns = (boon == .taunt ? 3 : 4) + (target == actor ? 1 : 0)
                self[target].receive(boon, turns: turns)
                note(.boon(boon, turns: turns), target)
            }
            if let ailment = spec.ailment, life(target) > 0, spec.strike == nil || !didMiss(target) {
                afflict(target, ailment, chance: spec.chance)
            }
            if spec.steals { steal(from: target) }
        }
    }

    private func didMiss(_ target: Slot) -> Bool { battle.events.last == BattleEvent(kind: .miss, slot: target) }

    private mutating func raise(_ target: Slot) {
        let life = max(1, topLife(target) / 2)
        state.party[target.index].life = life
        self[target] = Condition()
        self[target].wait = delay(target)
        note(.rise(life), target)
    }

    private mutating func steal(from target: Slot) {
        let foe = battle.foes[target.index]
        guard !foe.wasRobbed, state.random.chance(3, in: 5) else { return note(.stoleNothing, target) }
        battle.foes[target.index].wasRobbed = true
        if !foe.kind.isBoss, state.random.chance(1, in: 2) {
            state.add(foe.kind.spec.loot)
            note(.stole(foe.kind.spec.loot), target)
        } else {
            let gold = foe.kind.level * (foe.kind.isBoss ? 15 : 5)
            battle.stolenGold += gold
            note(.stoleGold(gold), target)
        }
    }

    // MARK: Heróis

    /// Quem uma ação pode mirar.
    func targets(_ aim: Aim, by actor: Slot, choice: Int?) -> [Slot]? {
        switch aim {
        case .foe:
            guard let choice, standingFoes.contains(choice) else { return nil }
            return [.foe(choice)]
        case .foes: return standingFoes.map(Slot.foe)
        case .ally:
            guard let choice, standingHeroes.contains(choice) else { return nil }
            return [.hero(choice)]
        case .allies: return standingHeroes.map(Slot.hero)
        case .me: return [actor]
        case .fallen:
            guard let choice, state.party.indices.contains(choice), state.party[choice].isDown else { return nil }
            return [.hero(choice)]
        case .none: return nil
        }
    }

    /// `false` se a ordem não vale agora.
    mutating func command(_ command: Command) -> Bool {
        guard battle.outcome == nil, let index = battle.turn else { return false }
        let actor = Slot.hero(index)
        switch command {
        case .attack(let choice):
            guard let target = targets(.foe, by: actor, choice: choice) else { return false }
            note(.attack, actor)
            strike(actor, target[0], power: 1, pierces: false)
        case .skill(let skill, let choice):
            let spec = skill.spec
            guard spec.worksInBattle, state.party[index].skills.contains(skill), state.party[index].energy >= spec.cost,
                  let targets = targets(spec.aim, by: actor, choice: choice) else { return false }
            state.party[index].energy -= spec.cost
            perform(skill, by: actor, on: targets)
        case .item(let item, let choice):
            guard item.worksInBattle, state.count(item) > 0,
                  let targets = targets(item.aim, by: actor, choice: choice) else { return false }
            state.add(item, -1)
            note(.item(item), actor)
            for target in targets { apply(item, by: actor, to: target) }
        case .defend:
            self[actor].isDefending = true
            note(.defend, actor)
        case .flee:
            guard !battle.isBoss else { return false }
            let foes = standingFoes.map { stats(.foe($0)).agility }.max() ?? 0
            let odds = min(95, max(35, 60 + stats(actor).agility - foes) + battle.flightTries * 20)
            if state.random.chance(odds, in: 100) {
                note(.fled, actor)
                battle.outcome = .fled
                battle.turn = nil
                return true
            }
            battle.flightTries += 1
            note(.flightFailed, actor)
        }
        endTurn(actor)
        runUntilHero()
        return true
    }

    private mutating func apply(_ item: Item, by actor: Slot, to target: Slot) {
        switch item.use {
        case .heal(let amount): heal(target, amount)
        case .energy(let amount): restoreEnergy(target, amount)
        case .full:
            heal(target, topLife(target))
            restoreEnergy(target, state.party[target.index].stats.energy)
        case .cure:
            self[target].clear()
            note(.cured, target)
        case .revive: raise(target)
        case .burn(let amount): burst(actor, target, raw: Double(amount), element: .fire)
        case .travel, .repel, nil: break
        }
    }

    private mutating func restoreEnergy(_ target: Slot, _ amount: Int) {
        let hero = state.party[target.index]
        let gained = min(amount, hero.stats.energy - hero.energy)
        state.party[target.index].energy += gained
        note(.energy(gained), target)
    }

    // MARK: Monstros

    private mutating func foeActs(_ actor: Slot) {
        let habits = battle.foes[actor.index].kind.spec.habits
        var pick = state.random.int(below: habits.reduce(0) { $0 + $1.1 })
        var choice: Skill?
        for (skill, weight) in habits {
            pick -= weight
            if pick < 0 {
                choice = skill
                break
            }
        }
        if let skill = choice {
            switch skill.spec.aim {
            case .foes: return perform(skill, by: actor, on: standingHeroes.map(Slot.hero))
            case .me where self[actor].guarded == 0: return perform(skill, by: actor, on: [actor])
            case .ally:
                let hurt = standingFoes.min {
                    battle.foes[$0].life * battle.foes[$1].topLife < battle.foes[$1].life * battle.foes[$0].topLife
                }
                if let hurt, battle.foes[hurt].life * 10 < battle.foes[hurt].topLife * 6 {
                    return perform(skill, by: actor, on: [.foe(hurt)])
                }
            case .foe: return perform(skill, by: actor, on: [prey()])
            default: break
            }
        }
        note(.attack, actor)
        strike(actor, prey(), power: 1, pierces: false)
    }

    /// Quem provoca vem antes; senão, os da frente apanham mais.
    private mutating func prey() -> Slot {
        let standing = standingHeroes
        if let taunting = standing.first(where: { battle.heroes[$0].taunt > 0 }) { return .hero(taunting) }
        let weights = standing.map { index in
            switch state.party[index].kind {
            case .tome: 4
            case .bento, .nina: 3
            case .lia: 2
            }
        }
        var pick = state.random.int(below: weights.reduce(0, +))
        for (index, weight) in zip(standing, weights) {
            pick -= weight
            if pick < 0 { return .hero(index) }
        }
        return .hero(standing[0])
    }
}

extension CoroaState {
    /// Os próximos a agir na batalha, começando por quem age agora.
    public func turnOrder(_ count: Int) -> [Slot] {
        guard let battle, battle.outcome == nil else { return [] }
        return Arena(self, battle).order(count)
    }

    /// Se a ordem pode ser dada agora, sem olhar o alvo.
    public func canUse(_ skill: Skill) -> Bool {
        guard let battle, let turn = battle.turn else { return false }
        return skill.spec.worksInBattle && party[turn].energy >= skill.spec.cost
    }
}
