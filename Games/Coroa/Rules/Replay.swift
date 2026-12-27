import SuiteCore

/// A batalha como aparece na tela, acompanhando os acontecimentos um por um.
///
/// `CoroaState` já traz o fim da jogada. Aqui se parte de antes dela e se chega ao mesmo lugar.
public struct Replay: Equatable, Sendable {
    public struct Fighter: Equatable, Sendable {
        public internal(set) var life: Int
        public internal(set) var topLife: Int
        public internal(set) var energy = 0
        public internal(set) var topEnergy = 0
        public internal(set) var condition = Condition()
    }

    public internal(set) var heroes: [Fighter]
    public internal(set) var foes: [Fighter]
    public internal(set) var monsters: [Monster]

    /// Como estão agora.
    public init?(_ state: CoroaState) {
        guard let battle = state.battle else { return nil }
        self.init(party: state.party, conditions: battle.heroes)
        foes = battle.foes.map { Fighter(life: $0.life, topLife: $0.topLife, condition: $0.condition) }
        monsters = battle.foes.map(\.kind)
    }

    /// O começo de uma batalha: o grupo de antes dela e os monstros inteiros.
    public init?(before old: CoroaState, opening new: CoroaState) {
        guard let battle = new.battle else { return nil }
        self.init(party: old.party, conditions: old.party.map { _ in Condition() })
        foes = battle.foes.map { Fighter(life: $0.topLife, topLife: $0.topLife) }
        monsters = battle.foes.map(\.kind)
    }

    private init(party: [Hero], conditions: [Condition]) {
        heroes = zip(party, conditions).map { hero, condition in
            let stats = hero.stats
            return Fighter(life: hero.life, topLife: stats.life, energy: hero.energy, topEnergy: stats.energy,
                           condition: condition)
        }
        foes = []
        monsters = []
    }

    public subscript(slot: Slot) -> Fighter {
        get { slot.isFoe ? foes[slot.index] : heroes[slot.index] }
        set { if slot.isFoe { foes[slot.index] = newValue } else { heroes[slot.index] = newValue } }
    }

    public mutating func apply(_ event: BattleEvent) {
        var fighter = self[event.slot]
        switch event.kind {
        case .attack, .item: fighter.condition.isDefending = false
        case .defend: fighter.condition.isDefending = true
        case .skill(let skill):
            fighter.condition.isDefending = false
            fighter.energy = max(0, fighter.energy - skill.spec.cost)
        case .damage(let amount, _, _): fighter.life = max(0, fighter.life - amount)
        case .heal(let amount): fighter.life += amount
        case .energy(let amount): fighter.energy += amount
        case .ailment(let ailment, let turns): fighter.condition.receive(ailment, turns: turns)
        case .boon(let boon, let turns): fighter.condition.receive(boon, turns: turns)
        case .cured: fighter.condition.clear()
        case .fall: fighter.condition = Condition()
        case .rise(let life):
            fighter.life = life
            fighter.condition = Condition()
        case .sleeping:
            fighter.condition.sleep -= 1
            fighter.condition.isDefending = false
        case .woke: fighter.condition.sleep = 0
        case .transform(let monster, let life):
            fighter = Fighter(life: life, topLife: life)
            monsters[event.slot.index] = monster
        case .endTurn: fighter.condition.endTurn()
        case .miss, .unaffected, .stole, .stoleGold, .stoleNothing, .fled, .flightFailed: break
        }
        self[event.slot] = fighter
    }
}
