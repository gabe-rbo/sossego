import SuiteCore

/// Armas: disparam sozinhas.
public enum Arm: String, CaseIterable, Codable, Sendable {
    case tomato, broom, coconut, oil, shout, pineapple, fish, pigeon

    /// O sexto nível é o último comum; o sétimo é a versão especial.
    public static let topLevel = 6
    public static let special = 7

    public var name: String {
        switch self {
        case .tomato: "Tomates"
        case .broom: "Vassoura"
        case .coconut: "Cocos"
        case .oil: "Óleo de pastel"
        case .shout: "Pregão"
        case .pineapple: "Abacaxi"
        case .fish: "Sardinha"
        case .pigeon: "Pombos"
        }
    }

    public var specialName: String {
        switch self {
        case .tomato: "Tomatada"
        case .broom: "Rodopio"
        case .coconut: "Coqueiral"
        case .oil: "Fritura geral"
        case .shout: "Megafone"
        case .pineapple: "Abacaxi coroado"
        case .fish: "Cardume"
        case .pigeon: "Revoada"
        }
    }

    public var note: String {
        switch self {
        case .tomato: "Voam em quem está mais perto."
        case .broom: "Varre para o lado de quem está mais perto e empurra."
        case .coconut: "Giram em volta de você."
        case .oil: "Poças quentes debaixo da multidão."
        case .shout: "Fere e empurra quem chega perto."
        case .pineapple: "Cai do alto e estoura."
        case .fish: "Vai, vira e volta, batendo em todos."
        case .pigeon: "Bicam quem estiver na tela."
        }
    }

    public var specialNote: String {
        switch self {
        case .tomato: "Cada tomate estoura e respinga."
        case .broom: "Varre em toda a volta e devolve vida."
        case .coconut: "Seis cocos que nunca param."
        case .oil: "Poças enormes, que também seguram os pés."
        case .shout: "Alcança longe e deixa todos lentos."
        case .pineapple: "A coroa se abre em espinhos."
        case .fish: "Sardinhas grandes para todos os lados."
        case .pigeon: "O céu inteiro desce."
        }
    }

    /// Com este apetrecho e a arma no nível 6, um caixote traz a versão especial.
    public var partner: Gear {
        switch self {
        case .tomato: .lunch
        case .broom: .juice
        case .coconut: .coffee
        case .oil: .apron
        case .shout: .umbrella
        case .pineapple: .magnet
        case .fish: .sandals
        case .pigeon: .clover
        }
    }

    public struct Stats: Equatable, Sendable {
        public var damage: Double
        /// Passos entre um uso e o seguinte.
        public var interval: Int
        public var count = 1
        /// Raio ou alcance, em casas.
        public var size = 0.0
        /// Quantos atravessa, ou passos que dura, conforme a arma.
        public var extra = 0
    }

    public func stats(level: Int) -> Stats {
        let i = min(max(level, 1), Self.special) - 1
        return switch self {
        case .tomato:
            Stats(damage: [11, 12, 15, 17, 20, 25, 34][i], interval: [56, 52, 48, 44, 40, 36, 30][i],
                  count: [1, 2, 2, 3, 3, 4, 5][i], size: i == 6 ? 1.3 : 0, extra: [0, 0, 1, 1, 2, 2, 0][i])
        case .broom:
            Stats(damage: [24, 29, 36, 45, 56, 70, 100][i], interval: [72, 70, 66, 62, 58, 52, 46][i],
                  count: i == 0 ? 1 : 2, size: [2.9, 3, 3.2, 3.4, 3.6, 3.9, 4.4][i])
        case .coconut:
            Stats(damage: [13, 16, 20, 25, 31, 39, 56][i], interval: [290, 290, 290, 290, 290, 290, 1][i],
                  count: [3, 3, 4, 4, 5, 5, 6][i], size: [2.1, 2.2, 2.3, 2.4, 2.5, 2.7, 3][i],
                  extra: [220, 225, 230, 240, 245, 255, 1][i])
        case .oil:
            Stats(damage: [6, 7, 8, 10, 12, 15, 23][i], interval: [150, 145, 140, 130, 120, 110, 95][i],
                  count: [1, 1, 2, 2, 3, 3, 4][i], size: [1.4, 1.6, 1.6, 1.8, 1.8, 2, 2.6][i],
                  extra: [180, 190, 200, 210, 220, 240, 300][i])
        case .shout:
            Stats(damage: [6, 8, 10, 13, 17, 22, 34][i], interval: [36, 36, 34, 34, 32, 30, 28][i],
                  size: [2, 2.2, 2.4, 2.7, 2.9, 3.2, 4.4][i])
        case .pineapple:
            Stats(damage: [24, 30, 37, 46, 56, 70, 105][i], interval: [130, 125, 120, 112, 104, 96, 84][i],
                  count: [1, 1, 2, 2, 3, 3, 4][i], size: [1.6, 1.7, 1.8, 1.9, 2, 2.2, 2.6][i])
        case .fish:
            Stats(damage: [13, 16, 20, 25, 31, 39, 58][i], interval: [105, 100, 96, 90, 84, 78, 64][i],
                  count: [1, 1, 2, 2, 3, 3, 6][i], size: [0.55, 0.6, 0.6, 0.65, 0.7, 0.75, 1][i])
        case .pigeon:
            Stats(damage: [13, 16, 19, 23, 28, 35, 52][i], interval: [100, 96, 92, 88, 82, 76, 56][i],
                  count: [2, 2, 3, 3, 4, 5, 8][i], size: [0.7, 0.7, 0.8, 0.8, 0.9, 1, 1.2][i])
        }
    }

    /// O que o nível `level` traz de novo, em poucas palavras.
    public func gain(level: Int) -> String {
        guard level > 1 else { return note }
        guard level < Self.special else { return specialNote }
        let (old, new) = (stats(level: level - 1), stats(level: level))
        var parts: [String] = []
        let power = Int(((new.damage / old.damage - 1) * 100).rounded())
        if power > 0 { parts.append("Mais \(power)% de dano") }
        if new.count > old.count { parts.append(self == .broom ? "varre dos dois lados" : "mais \(new.count - old.count) por vez") }
        if new.size > old.size { parts.append("alcance maior") }
        if self == .tomato, new.extra > old.extra { parts.append("atravessa mais um") }
        if parts.count < 3, Double(new.interval) < Double(old.interval) * 0.95 { parts.append("mais rápido") }
        return parts.joined(separator: ", ")
    }
}

/// Apetrechos: melhoram você inteiro.
public enum Gear: String, CaseIterable, Codable, Sendable {
    case lunch, juice, coffee, apron, umbrella, magnet, sandals, clover

    public static let topLevel = 4

    public var name: String {
        switch self {
        case .lunch: "Marmita"
        case .juice: "Caldo de cana"
        case .coffee: "Cafezinho"
        case .apron: "Avental"
        case .umbrella: "Guarda-sol"
        case .magnet: "Ímã de geladeira"
        case .sandals: "Chinelo novo"
        case .clover: "Trevo"
        }
    }

    public var note: String {
        switch self {
        case .lunch: "Mais 12% de dano por nível."
        case .juice: "Mais 15% de vida, e ela volta aos poucos."
        case .coffee: "Armas 8% mais rápidas por nível."
        case .apron: "Cada pancada tira 1 a menos por nível."
        case .umbrella: "Áreas 10% maiores por nível."
        case .magnet: "Puxa sementes de mais longe e rende mais 5% de experiência."
        case .sandals: "Mais 8% de velocidade por nível."
        case .clover: "Mais sorte: quarta oferta, quitutes e trocados."
        }
    }

    /// A arma que este apetrecho torna especial.
    public var partner: Arm { Arm.allCases.first { $0.partner == self }! }
}

public struct Owned<Kind: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    public var kind: Kind
    public var level = 1
    /// Passos até o próximo uso.
    var rest = 20
    /// Passos que o uso atual ainda dura.
    var active = 0
}

/// Uma carta oferecida ao subir de nível ou o que veio em um caixote.
public enum Offer: Codable, Equatable, Sendable {
    case arm(Arm, level: Int)
    case gear(Gear, level: Int)
    /// Quando não há mais o que melhorar.
    case snack
    case coins

    public var name: String {
        switch self {
        case .arm(let arm, let level): level == Arm.special ? arm.specialName : arm.name
        case .gear(let gear, _): gear.name
        case .snack: "Pastel de feira"
        case .coins: "Troco"
        }
    }

    public var note: String {
        switch self {
        case .arm(let arm, let level): arm.gain(level: level)
        case .gear(let gear, _): gear.note
        case .snack: "Recupera 40 de vida."
        case .coins: "Quinze trocados."
        }
    }

    public var level: Int? {
        switch self {
        case .arm(_, let level), .gear(_, let level): level
        case .snack, .coins: nil
        }
    }
}

/// Tudo o que multiplica o herói: quem ele é, os apetrechos e as melhorias da barraca.
public struct Power: Codable, Equatable, Sendable {
    public var might = 1.0
    public var area = 1.0
    /// Multiplica os intervalos: menor é mais rápido.
    public var pace = 1.0
    /// Casas por segundo.
    public var speed = 4.0
    public var maxHealth = 100.0
    /// Vida por segundo.
    public var regrowth = 0.0
    public var armor = 0.0
    /// Raio em que as sementes vêm sozinhas.
    public var pull = 1.5
    public var growth = 1.0
    public var luck = 0
    public var greed = 1.0

    init(_ options: XepaOptions, _ gear: [Owned<Gear>]) {
        switch options.hero {
        case .nair: might += 0.1
        case .tiao: (maxHealth, speed, armor) = (130, 3.7, 1)
        case .juca: area += 0.15
        case .bibi: (maxHealth, speed, luck) = (85, 4.5, 1)
        }
        might += 0.06 * Double(options.level(of: .muscle))
        maxHealth *= 1 + 0.1 * Double(options.level(of: .breath))
        speed *= 1 + 0.04 * Double(options.level(of: .legs))
        pull += 0.5 * Double(options.level(of: .reach))
        growth += 0.06 * Double(options.level(of: .custom))
        greed += 0.15 * Double(options.level(of: .till))
        for item in gear {
            let level = Double(item.level)
            switch item.kind {
            case .lunch: might += 0.12 * level
            case .juice:
                maxHealth *= 1 + 0.15 * level
                regrowth += 0.35 * level
            case .coffee: pace *= 1 - 0.08 * level
            case .apron: armor += level
            case .umbrella: area += 0.1 * level
            case .magnet:
                pull *= 1 + 0.4 * level
                growth += 0.05 * level
            case .sandals: speed *= 1 + 0.08 * level
            case .clover:
                luck += item.level
                greed += 0.1 * level
            }
        }
    }
}
