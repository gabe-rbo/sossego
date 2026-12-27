import DefenseKit

public enum HeroKind: String, CaseIterable, Codable, Sendable {
    case caipora, jaci

    public var name: String {
        switch self {
        case .caipora: "Caipora"
        case .jaci: "Jaci"
        }
    }

    public var note: String {
        switch self {
        case .caipora: "Luta de perto, aguenta muito e segura o caminho."
        case .jaci: "Arqueira. Fere de longe, inclusive quem voa."
        }
    }

    public var skillName: String {
        switch self {
        case .caipora: "Assobio"
        case .jaci: "Chuva de flechas"
        }
    }

    public var skillNote: String {
        switch self {
        case .caipora: "Atordoa e fere todos em volta."
        case .jaci: "Doze flechas sobre os inimigos mais próximos."
        }
    }

    public struct Stats: Equatable, Sendable {
        public var health: Double
        public var damage: Double
        public var interval: Double
        public var armor: Double
        /// Alcance do arco; zero para quem só luta de perto.
        public var range: Double
        public var skillDamage: Double
        public var skillSeconds: Double
    }

    public func stats(level: Int) -> Stats {
        let step = Double(level - 1)
        return switch self {
        case .caipora:
            Stats(health: 260 + 62 * step, damage: 13 + 5 * step, interval: 0.9, armor: 0.2 + 0.03 * step,
                  range: 0, skillDamage: 40 + 24 * step, skillSeconds: 24)
        case .jaci:
            Stats(health: 170 + 38 * step, damage: 12 + 4.2 * step, interval: 0.8, armor: 0.05 + 0.02 * step,
                  range: 3.4, skillDamage: 16 + 8 * step, skillSeconds: 22)
        }
    }

    public static let topLevel = 10

    /// Experiência total para chegar ao nível dado.
    public static func experience(level: Int) -> Double {
        let step = Double(level - 1)
        return 180 * step + 130 * step * step
    }
}

/// Quem luta a pé do lado do arraial.
public struct Fighter: Codable, Equatable, Sendable, Identifiable {
    public enum Role: Codable, Equatable, Sendable {
        case hero
        /// Guarda da torre em um ponto de construção, com o lugar dele na formação.
        case soldier(spot: Int, slot: Int)
        /// Vizinho do mutirão, que vai embora depois de um tempo.
        case villager
    }

    public var id: Int
    public var role: Role
    public var position: Place
    /// Onde ele espera quando não há com quem lutar.
    public var home: Place
    public var health: Double
    public var maxHealth: Double
    public var damage: Double
    public var armor: Double
    public var interval: Int
    /// Inimigo que ele enfrenta, ou -1.
    public var target = -1
    public var cooldown = 0
    /// Passos até voltar; só conta enquanto está caído.
    public var recovery = 0
    /// Passos até ir embora, ou -1 para quem fica.
    public var stay = -1
    public var sinceHurt = 0
    /// Está cumprindo uma ordem de andar e não para para lutar.
    public var isMarching = false
    /// Golpes dados, para a roda dos capoeiristas.
    public var strikes = 0

    public var isStanding: Bool { health > 0 }
    public var isHero: Bool { role == .hero }
}

public struct Hero: Codable, Equatable, Sendable {
    public var kind: HeroKind
    public var level = 1
    public var experience = 0.0
    public var skillCooldown = 0

    public var stats: HeroKind.Stats { kind.stats(level: level) }

    /// Fração do caminho até o próximo nível.
    public var progress: Double {
        guard level < HeroKind.topLevel else { return 1 }
        let (low, high) = (HeroKind.experience(level: level), HeroKind.experience(level: level + 1))
        return min(1, max(0, (experience - low) / (high - low)))
    }
}
