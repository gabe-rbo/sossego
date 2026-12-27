/// Quem anda no grupo, na ordem em que entra.
public enum HeroKind: String, Codable, CaseIterable, Sendable {
    case tome, lia, bento, nina

    public var name: String {
        switch self {
        case .tome: "Tomé"
        case .lia: "Lia"
        case .bento: "Bento"
        case .nina: "Nina"
        }
    }

    public var role: String {
        switch self {
        case .tome: "Guerreiro"
        case .lia: "Maga"
        case .bento: "Curandeiro"
        case .nina: "Ladina"
        }
    }

    /// Valor no nível 1 e quanto cresce por nível, em décimos.
    private var growth: (life: (Int, Int), energy: (Int, Int), force: (Int, Int), magic: (Int, Int),
                         agility: (Int, Int), defense: (Int, Int), spirit: (Int, Int)) {
        switch self {
        case .tome: ((340, 90), (60, 16), (100, 24), (30, 6), (70, 11), (50, 15), (30, 9))
        case .lia: ((230, 58), (160, 40), (50, 10), (110, 25), (80, 14), (30, 10), (60, 16))
        case .bento: ((280, 70), (140, 35), (70, 15), (90, 21), (60, 10), (40, 13), (60, 16))
        case .nina: ((270, 72), (100, 24), (80, 20), (50, 10), (110, 21), (40, 12), (40, 11))
        }
    }

    func stats(level: Int) -> Stats {
        func value(_ pair: (Int, Int)) -> Int { (pair.0 + pair.1 * (level - 1)) / 10 }
        let growth = growth
        return Stats(life: value(growth.life), energy: value(growth.energy), attack: value(growth.force),
                     defense: value(growth.defense), magic: value(growth.magic), spirit: value(growth.spirit),
                     agility: value(growth.agility))
    }

    /// Técnicas e o nível em que cada uma aparece.
    public var lessons: [(level: Int, skill: Skill)] {
        switch self {
        case .tome:
            [(2, .heavyBlow), (4, .taunt), (7, .wideCut), (10, .warCry), (15, .lionStrike)]
        case .lia:
            [(1, .spark), (3, .shard), (5, .lull), (6, .bolt), (8, .blaze), (9, .homeward), (11, .blizzard),
             (14, .storm), (18, .comet)]
        case .bento:
            [(1, .mend), (4, .relief), (6, .flash), (8, .ward), (10, .rouse), (12, .mendAll), (15, .dawn)]
        case .nina:
            [(1, .steal), (1, .twinCut), (6, .venom), (12, .dust), (14, .weakPoint), (17, .knives)]
        }
    }

    public var usesHeavyArmor: Bool { self == .tome || self == .bento }
}

public struct Stats: Equatable, Sendable {
    public var life = 0
    public var energy = 0
    public var attack = 0
    public var defense = 0
    public var magic = 0
    public var spirit = 0
    public var agility = 0

    public static let zero = Stats()

    public static func + (a: Stats, b: Stats) -> Stats {
        Stats(life: a.life + b.life, energy: a.energy + b.energy, attack: a.attack + b.attack,
              defense: a.defense + b.defense, magic: a.magic + b.magic, spirit: a.spirit + b.spirit,
              agility: a.agility + b.agility)
    }
}

public struct Hero: Codable, Equatable, Sendable {
    public let kind: HeroKind
    public internal(set) var level: Int
    /// Experiência já juntada para o próximo nível.
    public internal(set) var experience: Int
    public internal(set) var life: Int
    public internal(set) var energy: Int
    public internal(set) var weapon: Item?
    public internal(set) var armor: Item?
    public internal(set) var charm: Item?

    init(_ kind: HeroKind, level: Int) {
        self.kind = kind
        self.level = level
        experience = 0
        life = 0
        energy = 0
        switch kind {
        case .tome: (weapon, armor) = (.trainingSword, .leather)
        case .lia: (weapon, armor) = (.twig, .cloak)
        case .bento: (weapon, armor) = (.club, .chain)
        case .nina: (weapon, armor) = (.dagger, .vest)
        }
        life = stats.life
        energy = stats.energy
    }

    public static let topLevel = 30

    /// Experiência para sair de um nível.
    public static func needed(at level: Int) -> Int { 10 * level * level + 10 * level }

    public var stats: Stats {
        [weapon, armor, charm].reduce(kind.stats(level: level)) { $0 + ($1?.bonus ?? Stats()) }
    }

    public var skills: [Skill] { kind.lessons.filter { $0.level <= level }.map(\.skill) }
    public var isDown: Bool { life == 0 }

    public subscript(slot: GearSlot) -> Item? {
        get {
            switch slot {
            case .weapon: weapon
            case .armor: armor
            case .charm: charm
            }
        }
        set {
            switch slot {
            case .weapon: weapon = newValue
            case .armor: armor = newValue
            case .charm: charm = newValue
            }
            // Um amuleto a menos pode baixar o máximo.
            life = min(life, stats.life)
            energy = min(energy, stats.energy)
        }
    }

    mutating func gain(_ amount: Int) -> LevelUp? {
        guard level < Self.topLevel else { return nil }
        let before = (level, stats, skills)
        experience += amount
        while level < Self.topLevel, experience >= Self.needed(at: level) {
            experience -= Self.needed(at: level)
            level += 1
        }
        if level == Self.topLevel { experience = 0 }
        guard level > before.0 else { return nil }
        // Subir de nível também recupera o que cresceu.
        if !isDown { life += stats.life - before.1.life }
        energy += stats.energy - before.1.energy
        return LevelUp(hero: kind, level: level, skills: skills.filter { !before.2.contains($0) })
    }

    mutating func restore() {
        life = stats.life
        energy = stats.energy
    }
}

public struct LevelUp: Codable, Equatable, Sendable {
    public let hero: HeroKind
    public let level: Int
    public let skills: [Skill]
}
