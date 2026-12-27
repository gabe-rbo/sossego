/// Monstros. Os números saem do nível e do jeito de cada um, para a dificuldade subir por igual.
public enum Monster: String, Codable, CaseIterable, Sendable {
    // Vale
    case slime, bat, mushroom, wolf, skeleton, spider
    // Costa
    case crab, bandit, blueSlime, jellyfish, fishman
    // Serra
    case snowWolf, goblin, iceShard, gargoyle, acolyte, livingArmor
    // Castelo
    case blackKnight, wraith, imp
    // Chefes
    case golem, seaSerpent, griffin, boneGeneral, nerval, shadowKing, dragon

    struct Spec {
        var name: String
        var level: Int
        var life = 1.0
        var attack = 1.0
        var defense = 1.0
        var magic = 1.0
        var spirit = 1.0
        var agility = 1.0
        var weakness: Element?
        var resists: [Element] = []
        /// O que faz e com que peso; `nil` é o ataque comum.
        var habits: [(Skill?, Int)] = [(nil, 1)]
        var loot: Item = .herb
        /// Uma chance em tantas.
        var lootOdds = 10
        var isBoss = false
        /// Quantas ações por turno.
        var actions = 1
    }

    public var name: String { spec.name }
    public var level: Int { spec.level }
    public var isBoss: Bool { spec.isBoss }
    public var weakness: Element? { spec.weakness }
    public var resistances: [Element] { spec.resists }

    var stats: Stats {
        let spec = spec, level = Double(spec.level)
        func value(_ base: Double, _ slope: Double, _ factor: Double) -> Int { Int((base + slope * level) * factor) }
        return Stats(life: value(9, 6.6, spec.life), energy: 0, attack: value(7, 2.75, spec.attack),
                     defense: value(4, 2, spec.defense), magic: value(8, 2.2, spec.magic),
                     spirit: value(4, 1.7, spec.spirit), agility: value(5, 1.4, spec.agility))
    }

    var experience: Int {
        let value = Double(Hero.needed(at: spec.level)) / 13
        return max(2, Int(isBoss ? value * 11 : value))
    }

    var gold: Int { isBoss ? spec.level * 30 : 3 + spec.level * 4 }

    var spec: Spec { Self.specs[self]! }

    private static let specs: [Monster: Spec] = [
        .slime: Spec(name: "Gosma", level: 1, attack: 0.85, defense: 0.8, weakness: .fire),
        .bat: Spec(name: "Morcego", level: 2, life: 0.7, attack: 0.9, defense: 0.7, agility: 1.8, weakness: .light),
        .mushroom: Spec(name: "Cogumelo", level: 3, attack: 0.85, agility: 0.7, weakness: .fire,
                        habits: [(nil, 3), (.spores, 1)], loot: .bitterHerb, lootOdds: 6),
        .wolf: Spec(name: "Lobo", level: 4, attack: 1.05, defense: 0.9, agility: 1.4, habits: [(nil, 4), (.claw, 1)]),
        .skeleton: Spec(name: "Esqueleto", level: 5, attack: 1.1, defense: 1.1, weakness: .light, resists: [.ice],
                        loot: .salts, lootOdds: 14),
        .spider: Spec(name: "Aranha", level: 5, life: 0.85, agility: 1.3, weakness: .fire,
                      habits: [(nil, 2), (.bite, 2)], loot: .bitterHerb, lootOdds: 6),

        .crab: Spec(name: "Caranguejo", level: 7, life: 0.8, defense: 1.9, spirit: 0.7, agility: 0.7,
                    weakness: .thunder, resists: [.fire]),
        .bandit: Spec(name: "Bandoleiro", level: 8, attack: 1.1, agility: 1.3, habits: [(nil, 3), (.claw, 1)],
                      loot: .potion, lootOdds: 8),
        .blueSlime: Spec(name: "Gosma azul", level: 8, life: 1.2, defense: 0.9, weakness: .thunder, resists: [.ice],
                         habits: [(nil, 2), (.splash, 2)], loot: .clearWater, lootOdds: 9),
        .jellyfish: Spec(name: "Água-viva", level: 9, life: 0.9, attack: 0.9, magic: 1.1, weakness: .thunder,
                         resists: [.ice], habits: [(.bite, 2), (.splash, 2), (nil, 1)], loot: .clearWater, lootOdds: 9),
        .fishman: Spec(name: "Homem-peixe", level: 10, life: 1.1, attack: 1.1, weakness: .thunder, resists: [.ice],
                       habits: [(nil, 3), (.claw, 1)], loot: .potion, lootOdds: 9),

        .snowWolf: Spec(name: "Lobo branco", level: 12, attack: 1.1, agility: 1.4, weakness: .fire, resists: [.ice],
                        habits: [(nil, 3), (.claw, 1)]),
        .goblin: Spec(name: "Duende", level: 12, life: 0.9, attack: 1.05, agility: 1.2, weakness: .light,
                      habits: [(nil, 3), (.claw, 1)], loot: .fireFlask, lootOdds: 7),
        .iceShard: Spec(name: "Cristal vivo", level: 13, life: 0.8, defense: 1.5, magic: 1.1, weakness: .fire,
                        resists: [.ice, .thunder], habits: [(.splash, 2), (.harden, 1), (nil, 1)], loot: .clearWater,
                        lootOdds: 7),
        .gargoyle: Spec(name: "Gárgula", level: 14, attack: 1.1, defense: 1.3, weakness: .thunder, resists: [.fire],
                        habits: [(nil, 3), (.claw, 1)], loot: .potion, lootOdds: 7),
        .acolyte: Spec(name: "Acólito", level: 14, life: 0.85, attack: 0.8, defense: 0.8, magic: 1.1, spirit: 1.3,
                       weakness: .light, habits: [(.shadow, 3), (.foeMend, 1), (.gloom, 1)], loot: .clearWater,
                       lootOdds: 6),
        .livingArmor: Spec(name: "Armadura viva", level: 15, attack: 1.15, defense: 1.6, spirit: 0.7, agility: 0.6,
                           weakness: .thunder, resists: [.fire, .ice], loot: .potion, lootOdds: 6),

        .blackKnight: Spec(name: "Cavaleiro negro", level: 18, life: 1.15, attack: 1.15, defense: 1.3, agility: 0.9,
                           weakness: .light, habits: [(nil, 3), (.claw, 1)], loot: .potion, lootOdds: 5),
        .wraith: Spec(name: "Espectro", level: 17, life: 0.85, defense: 0.9, magic: 1.1, spirit: 1.2, agility: 1.2,
                      weakness: .light, resists: [.ice], habits: [(.shadow, 2), (.gloom, 1), (nil, 1)],
                      loot: .clearWater, lootOdds: 5),
        .imp: Spec(name: "Diabrete", level: 18, life: 0.8, attack: 0.95, magic: 1.0, agility: 1.6, weakness: .ice,
                   resists: [.fire], habits: [(.fireBreath, 1), (nil, 3)], loot: .fireFlask, lootOdds: 6),

        .golem: Spec(name: "Guardião de pedra", level: 6, life: 5.5, attack: 1.1, defense: 1.2, agility: 0.8,
                     weakness: .ice, resists: [.fire], habits: [(nil, 3), (.quake, 2)], loot: .vigorRing,
                     lootOdds: 1, isBoss: true),
        .seaSerpent: Spec(name: "Serpente do mar", level: 11, life: 8.5, attack: 1.15, magic: 1.1,
                          weakness: .thunder, resists: [.ice], habits: [(nil, 3), (.tide, 2), (.bite, 1)],
                          loot: .focusRing, lootOdds: 1, isBoss: true, actions: 2),
        .griffin: Spec(name: "Grifo da tormenta", level: 16, life: 10, attack: 1.15, magic: 1.1, agility: 1.2,
                       weakness: .ice, resists: [.thunder], habits: [(nil, 2), (.claw, 2), (.gust, 2)],
                       loot: .swiftBoots, lootOdds: 1, isBoss: true, actions: 2),
        .boneGeneral: Spec(name: "General de ossos", level: 18, life: 9.5, attack: 1.2, defense: 1.2,
                           weakness: .light, resists: [.ice], habits: [(nil, 3), (.quake, 2), (.harden, 1)],
                           loot: .forceBelt, lootOdds: 1, isBoss: true, actions: 2),
        .nerval: Spec(name: "Nerval, o feiticeiro", level: 20, life: 7, attack: 1, magic: 1.15, spirit: 1.2,
                      weakness: .light, habits: [(.shadow, 2), (.fireBreath, 1), (.frostBreath, 1), (.gloom, 1)],
                      loot: .elixir, lootOdds: 1, isBoss: true, actions: 2),
        .shadowKing: Spec(name: "Sombra de Nerval", level: 21, life: 11, attack: 1.2, magic: 1.15, spirit: 1.1,
                          weakness: .light, habits: [(nil, 2), (.claw, 1), (.darkWave, 2), (.shadow, 1)],
                          loot: .elixir, lootOdds: 1, isBoss: true, actions: 2),
        .dragon: Spec(name: "Dragão ancião", level: 23, life: 13, attack: 1.25, defense: 1.2, magic: 1.2,
                      weakness: .ice, resists: [.fire], habits: [(nil, 2), (.claw, 2), (.fireBreath, 2)],
                      loot: .dragonFang, lootOdds: 1, isBoss: true, actions: 2),
    ]
}
