import Foundation

public enum GearSlot: String, Codable, CaseIterable, Sendable {
    case weapon, armor, charm

    public var name: String {
        switch self {
        case .weapon: "Arma"
        case .armor: "Proteção"
        case .charm: "Amuleto"
        }
    }
}

public enum Item: String, Codable, CaseIterable, Sendable {
    // De usar
    case herb, potion, elixir, clearWater, bitterHerb, salts, feather, incense, fireFlask
    // Armas
    case trainingSword, ironSword, steelSword, silverSword, runeSword, dawnSword
    case twig, oakStaff, coralStaff, crystalStaff, starStaff
    case club, ironMace, tideMace, silverMace, sunMace
    case dagger, seaDagger, frostDagger, shadowDagger, dragonFang
    // Proteções
    case leather, chain, plate, silverPlate, runePlate
    case cloak, vest, seaCape, furCape, starCape
    // Amuletos
    case vigorRing, focusRing, swiftBoots, clearAmulet, forceBelt, sageMedal

    public enum Use: Equatable, Sendable {
        case heal(Int)
        case energy(Int)
        case full
        case cure
        case revive
        case travel
        case repel
        case burn(Int)
    }

    public enum Kind: Equatable, Sendable {
        case consumable(Use)
        case gear(GearSlot)
    }

    struct Spec {
        var name: String
        var text: String
        var price: Int
        var kind: Kind
        var bonus = Stats()
        var wearers = HeroKind.allCases
    }

    public var name: String { Self.specs[self]!.name }
    public var text: String { Self.specs[self]!.text }
    public var price: Int { Self.specs[self]!.price }
    public var salePrice: Int { max(1, price / 2) }
    public var kind: Kind { Self.specs[self]!.kind }
    public var bonus: Stats { Self.specs[self]!.bonus }

    public var slot: GearSlot? { if case .gear(let slot) = kind { slot } else { nil } }
    public var use: Use? { if case .consumable(let use) = kind { use } else { nil } }
    public func fits(_ hero: HeroKind) -> Bool { slot != nil && Self.specs[self]!.wearers.contains(hero) }

    /// Em quem o item age.
    public var aim: Aim {
        switch use {
        case .heal, .energy, .full, .cure: .ally
        case .revive: .fallen
        case .burn: .foes
        case .travel, .repel, nil: .none
        }
    }

    public var worksInBattle: Bool { use != nil && aim != .none }
    public var worksOutside: Bool {
        switch use {
        case .heal, .energy, .full, .travel, .repel: true
        // Fora da batalha ninguém fica caído nem envenenado.
        case .cure, .revive, .burn, nil: false
        }
    }

    private static func tool(_ name: String, _ text: String, _ price: Int, _ use: Use) -> Spec {
        Spec(name: name, text: text, price: price, kind: .consumable(use))
    }

    private static func sword(_ name: String, _ price: Int, _ attack: Int) -> Spec {
        Spec(name: name, text: "Força +\(attack).", price: price, kind: .gear(.weapon),
             bonus: Stats(attack: attack), wearers: [.tome])
    }

    private static func staff(_ name: String, _ price: Int, _ magic: Int) -> Spec {
        Spec(name: name, text: "Magia +\(magic).", price: price, kind: .gear(.weapon),
             bonus: Stats(attack: magic / 2, magic: magic), wearers: [.lia])
    }

    private static func mace(_ name: String, _ price: Int, _ attack: Int) -> Spec {
        Spec(name: name, text: "Força +\(attack), magia +\(attack * 2 / 3).", price: price, kind: .gear(.weapon),
             bonus: Stats(attack: attack, magic: attack * 2 / 3), wearers: [.bento])
    }

    private static func knife(_ name: String, _ price: Int, _ attack: Int, _ agility: Int) -> Spec {
        Spec(name: name, text: "Força +\(attack), agilidade +\(agility).", price: price, kind: .gear(.weapon),
             bonus: Stats(attack: attack, agility: agility), wearers: [.nina])
    }

    private static func heavy(_ name: String, _ price: Int, _ defense: Int) -> Spec {
        Spec(name: name, text: "Defesa +\(defense). Para Tomé e Bento.", price: price, kind: .gear(.armor),
             bonus: Stats(defense: defense, spirit: defense / 4), wearers: [.tome, .bento])
    }

    private static func light(_ name: String, _ price: Int, _ defense: Int) -> Spec {
        Spec(name: name, text: "Defesa +\(defense), espírito +\(defense / 2). Para Lia e Nina.", price: price,
             kind: .gear(.armor), bonus: Stats(defense: defense, spirit: defense / 2), wearers: [.lia, .nina])
    }

    private static func charm(_ name: String, _ text: String, _ price: Int, _ bonus: Stats) -> Spec {
        Spec(name: name, text: text, price: price, kind: .gear(.charm), bonus: bonus)
    }

    private static let specs: [Item: Spec] = [
        .herb: tool("Erva", "Recupera 40 de vida.", 8, .heal(40)),
        .potion: tool("Poção", "Recupera 120 de vida.", 40, .heal(120)),
        .elixir: tool("Elixir", "Recupera toda a vida e a energia.", 400, .full),
        .clearWater: tool("Água clara", "Recupera 30 de energia.", 45, .energy(30)),
        .bitterHerb: tool("Folha amarga", "Tira veneno, sono e cegueira.", 10, .cure),
        .salts: tool("Sais", "Levanta quem caiu, com metade da vida.", 60, .revive),
        .feather: tool("Pena de regresso", "Leva o grupo a uma vila já visitada.", 30, .travel),
        .incense: tool("Incenso", "Afasta os monstros por 120 passos.", 25, .repel),
        .fireFlask: tool("Frasco de fogo", "Queima todos os inimigos: 45 de dano.", 35, .burn(45)),

        .trainingSword: sword("Espada de treino", 20, 4),
        .ironSword: sword("Espada de ferro", 80, 9),
        .steelSword: sword("Espada de aço", 320, 16),
        .silverSword: sword("Espada de prata", 620, 24),
        .runeSword: sword("Espada rúnica", 1400, 33),
        .dawnSword: sword("Espada da alvorada", 3000, 44),
        .twig: staff("Galho", 20, 3),
        .oakStaff: staff("Cajado de carvalho", 80, 7),
        .coralStaff: staff("Cajado de coral", 320, 12),
        .crystalStaff: staff("Cajado de cristal", 620, 18),
        .starStaff: staff("Cajado estelar", 1400, 26),
        .club: mace("Porrete", 60, 6),
        .ironMace: mace("Maça de ferro", 200, 10),
        .tideMace: mace("Maça da maré", 320, 14),
        .silverMace: mace("Maça de prata", 620, 21),
        .sunMace: mace("Maça do sol", 1400, 29),
        .dagger: knife("Adaga", 200, 13, 2),
        .seaDagger: knife("Adaga do mar", 320, 15, 3),
        .frostDagger: knife("Adaga de gelo", 620, 21, 5),
        .shadowDagger: knife("Adaga sombria", 1400, 29, 8),
        .dragonFang: knife("Presa de dragão", 3000, 40, 12),

        .leather: heavy("Couro", 20, 3),
        .chain: heavy("Cota de malha", 75, 8),
        .plate: heavy("Armadura de aço", 300, 14),
        .silverPlate: heavy("Armadura de prata", 580, 21),
        .runePlate: heavy("Armadura rúnica", 1300, 29),
        .cloak: light("Capa", 20, 2),
        .vest: light("Colete", 75, 6),
        .seaCape: light("Manto do mar", 300, 11),
        .furCape: light("Manto de pele", 580, 16),
        .starCape: light("Manto estelar", 1300, 23),

        .vigorRing: charm("Anel de vigor", "Vida +25.", 250, Stats(life: 25)),
        .focusRing: charm("Anel de foco", "Energia +20.", 250, Stats(energy: 20)),
        .swiftBoots: charm("Botas ligeiras", "Agilidade +10.", 300, Stats(agility: 10)),
        .clearAmulet: charm("Amuleto claro", "Espírito +12. Evita veneno, sono e cegueira.", 400, Stats(spirit: 12)),
        .forceBelt: charm("Cinto de força", "Força +10.", 450, Stats(attack: 10)),
        .sageMedal: charm("Medalha do sábio", "Magia +10.", 450, Stats(magic: 10)),
    ]
}

/// Um número com a palavra no singular ou no plural.
public func counted(_ count: Int, _ one: String, _ many: String) -> String { "\(count.formatted(.number.locale(.init(identifier: "pt_BR")))) \(count == 1 ? one : many)" }
