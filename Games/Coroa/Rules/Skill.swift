public enum Element: String, Codable, CaseIterable, Sendable {
    case fire, ice, thunder, light

    public var name: String {
        switch self {
        case .fire: "fogo"
        case .ice: "gelo"
        case .thunder: "raio"
        case .light: "luz"
        }
    }
}

public enum Ailment: String, Codable, Sendable {
    case poison, sleep, blind

    public var name: String {
        switch self {
        case .poison: "veneno"
        case .sleep: "sono"
        case .blind: "cegueira"
        }
    }
}

/// Efeito bom que dura alguns turnos.
public enum Boon: String, Codable, Sendable {
    /// Bate mais forte.
    case might
    /// Sofre menos.
    case guarded
    /// Os inimigos preferem este herói.
    case taunt

    public var name: String {
        switch self {
        case .might: "força"
        case .guarded: "proteção"
        case .taunt: "provocação"
        }
    }
}

/// Em quem uma ação pode cair, do ponto de vista de quem age.
public enum Aim: Sendable {
    case foe, foes, ally, allies, me, fallen, none

    public var needsChoice: Bool { self == .foe || self == .ally || self == .fallen }
}

/// Técnicas do grupo e dos monstros.
public enum Skill: String, Codable, CaseIterable, Sendable {
    // Tomé
    case heavyBlow, taunt, wideCut, warCry, lionStrike
    // Lia
    case spark, shard, lull, bolt, blaze, homeward, blizzard, storm, comet
    // Bento
    case mend, relief, flash, ward, rouse, mendAll, dawn
    // Nina
    case steal, twinCut, venom, dust, weakPoint, knives
    // Monstros
    case bite, spores, claw, splash, tide, quake, gust, frostBreath, fireBreath, shadow, darkWave, gloom, foeMend, harden

    public struct Spec: Sendable {
        public var name: String
        public var text: String
        public var cost = 0
        public var aim = Aim.foe
        /// Golpe físico: quantas vezes o ataque comum.
        var strike: Double?
        var hits = 1
        var pierces = false
        /// Magia: quantas vezes o dano mágico básico.
        var spell: Double?
        public var element: Element?
        /// Cura: quantas vezes a cura básica.
        var heal: Double?
        var cures = false
        var revives = false
        var ailment: Ailment?
        var chance = 100
        var boon: Boon?
        var steals = false
        /// Também serve fora da batalha.
        public var worksOutside = false
        public var worksInBattle = true
    }

    public var spec: Spec { Self.specs[self]! }
    public var name: String { spec.name }

    private static let specs: [Skill: Spec] = [
        .heavyBlow: Spec(name: "Golpe forte", text: "Um golpe com quase o dobro da força.", cost: 3, strike: 1.8),
        .taunt: Spec(name: "Provocar", text: "Por três turnos, os inimigos miram em Tomé, que se protege.", cost: 2,
                     aim: .me, boon: .taunt),
        .wideCut: Spec(name: "Corte largo", text: "Acerta todos os inimigos.", cost: 5, aim: .foes, strike: 0.9),
        .warCry: Spec(name: "Grito de guerra", text: "O grupo todo bate mais forte por quatro turnos.", cost: 7,
                      aim: .allies, boon: .might),
        .lionStrike: Spec(name: "Golpe do leão", text: "Três vezes a força, num golpe só.", cost: 10, strike: 3),

        .spark: Spec(name: "Faísca", text: "Fogo em um inimigo.", cost: 2, spell: 1.4, element: .fire),
        .shard: Spec(name: "Estilhaço", text: "Gelo em um inimigo.", cost: 3, spell: 1.6, element: .ice),
        .lull: Spec(name: "Acalanto", text: "Pode adormecer todos os inimigos.", cost: 5, aim: .foes,
                    ailment: .sleep, chance: 65),
        .bolt: Spec(name: "Raio", text: "Raio forte em um inimigo.", cost: 5, spell: 1.9, element: .thunder),
        .blaze: Spec(name: "Labareda", text: "Fogo em todos os inimigos.", cost: 8, aim: .foes, spell: 1.3,
                     element: .fire),
        .homeward: Spec(name: "Regresso", text: "Leva o grupo a uma vila já visitada.", cost: 6, aim: .none,
                        worksOutside: true, worksInBattle: false),
        .blizzard: Spec(name: "Nevasca", text: "Gelo em todos os inimigos.", cost: 10, aim: .foes, spell: 1.5,
                        element: .ice),
        .storm: Spec(name: "Tempestade", text: "Raios em todos os inimigos.", cost: 13, aim: .foes, spell: 1.8,
                     element: .thunder),
        .comet: Spec(name: "Cometa", text: "Dano enorme em um inimigo, sem elemento.", cost: 18, spell: 3.6),

        .mend: Spec(name: "Cura", text: "Recupera a vida de uma pessoa.", cost: 3, aim: .ally, heal: 1,
                    worksOutside: true),
        .relief: Spec(name: "Alívio", text: "Tira veneno, sono e cegueira de uma pessoa.", cost: 2, aim: .ally,
                      cures: true),
        .flash: Spec(name: "Clarão", text: "Luz em um inimigo.", cost: 5, spell: 1.8, element: .light),
        .ward: Spec(name: "Escudo", text: "O grupo sofre menos dano por quatro turnos.", cost: 6, aim: .allies,
                    boon: .guarded),
        .rouse: Spec(name: "Reerguer", text: "Levanta quem caiu, com metade da vida.", cost: 12, aim: .fallen,
                     revives: true),
        .mendAll: Spec(name: "Cura geral", text: "Recupera a vida do grupo todo.", cost: 10, aim: .allies, heal: 0.8,
                       worksOutside: true),
        .dawn: Spec(name: "Aurora", text: "Luz em todos os inimigos.", cost: 13, aim: .foes, spell: 1.7,
                    element: .light),

        .steal: Spec(name: "Roubar", text: "Bate de leve e pode tirar um item ou ouro do inimigo.", strike: 0.5,
                     steals: true),
        .twinCut: Spec(name: "Corte duplo", text: "Dois golpes rápidos.", cost: 4, strike: 0.85, hits: 2),
        .venom: Spec(name: "Lâmina venenosa", text: "Golpe que envenena.", cost: 4, strike: 1, ailment: .poison,
                     chance: 85),
        .dust: Spec(name: "Poeira", text: "Pode cegar todos os inimigos.", cost: 5, aim: .foes, ailment: .blind,
                    chance: 75),
        .weakPoint: Spec(name: "Ponto fraco", text: "Golpe que ignora a defesa.", cost: 8, strike: 1.6,
                         pierces: true),
        .knives: Spec(name: "Chuva de facas", text: "Acerta todos os inimigos.", cost: 11, aim: .foes, strike: 1.2),

        .bite: Spec(name: "Mordida venenosa", text: "", strike: 0.9, ailment: .poison, chance: 45),
        .spores: Spec(name: "Esporos", text: "", aim: .foes, ailment: .sleep, chance: 35),
        .claw: Spec(name: "Garra feroz", text: "", strike: 1.5),
        .splash: Spec(name: "Jato gelado", text: "", spell: 1.3, element: .ice),
        .tide: Spec(name: "Onda", text: "", aim: .foes, spell: 0.9, element: .ice),
        .quake: Spec(name: "Tremor", text: "", aim: .foes, strike: 0.75),
        .gust: Spec(name: "Vendaval", text: "", aim: .foes, spell: 1.0, element: .thunder),
        .frostBreath: Spec(name: "Sopro gelado", text: "", aim: .foes, spell: 1.0, element: .ice),
        .fireBreath: Spec(name: "Sopro de fogo", text: "", aim: .foes, spell: 1.1, element: .fire),
        .shadow: Spec(name: "Sombra", text: "", spell: 1.5),
        .darkWave: Spec(name: "Onda sombria", text: "", aim: .foes, spell: 1.05),
        .gloom: Spec(name: "Breu", text: "", aim: .foes, ailment: .blind, chance: 45),
        .foeMend: Spec(name: "Cura sombria", text: "", aim: .ally, heal: 0.8),
        .harden: Spec(name: "Endurecer", text: "", aim: .me, boon: .guarded),
    ]
}
