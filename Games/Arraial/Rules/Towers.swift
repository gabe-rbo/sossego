import DefenseKit

public enum TowerKind: String, CaseIterable, Codable, Sendable {
    case watch, barracks, healer, mortar

    public var name: String {
        switch self {
        case .watch: "Atalaia"
        case .barracks: "Quartel"
        case .healer: "Benzedeira"
        case .mortar: "Bombarda"
        }
    }

    public var note: String {
        switch self {
        case .watch: "Flechas rápidas, que também acertam quem voa."
        case .barracks: "Três guardas que seguram o inimigo no caminho."
        case .healer: "Magia forte e lenta, que atravessa couraça."
        case .mortar: "Bomba que atinge vários no chão."
        }
    }

    public var paths: [TowerPath] {
        switch self {
        case .watch: [.hunters, .blowpipes]
        case .barracks: [.cowhands, .capoeira]
        case .healer: [.prayer, .thunder]
        case .mortar: [.fireworks, .pestle]
        }
    }

    var talent: Talents.Track {
        switch self {
        case .watch: .watch
        case .barracks: .barracks
        case .healer: .healer
        case .mortar: .mortar
        }
    }
}

/// O ofício escolhido depois do nível 3.
public enum TowerPath: String, CaseIterable, Codable, Sendable {
    case hunters, blowpipes, cowhands, capoeira, prayer, thunder, fireworks, pestle

    public var name: String {
        switch self {
        case .hunters: "Caçadores"
        case .blowpipes: "Zarabatanas"
        case .cowhands: "Vaqueiros"
        case .capoeira: "Capoeiristas"
        case .prayer: "Rezadeira"
        case .thunder: "Trovoada"
        case .fireworks: "Fogueteiro"
        case .pestle: "Pilão"
        }
    }

    public var note: String {
        switch self {
        case .hunters: "Tiro longo e pesado. Um em cada quatro vale por dois e meio."
        case .blowpipes: "Dardos seguidos, com veneno que ignora defesas."
        case .cowhands: "Guardas resistentes. O laço atrasa quem passa por eles."
        case .capoeira: "Esquivam de quase metade dos golpes e batem em roda."
        case .prayer: "Tira metade das defesas do alvo e o deixa lento."
        case .thunder: "O raio salta por até quatro inimigos."
        case .fireworks: "Três foguetes por vez, que também acertam quem voa."
        case .pestle: "Treme o chão em volta e atordoa todos."
        }
    }
}

/// Uma torre construída.
public struct Tower: Codable, Equatable, Sendable {
    /// Os dois últimos níveis são os do ofício.
    public static let topLevel = 5

    public var kind: TowerKind
    public var level = 1
    public var path: TowerPath?
    public var targeting = Targeting.first
    public var cooldown = 0
    /// Moedas gastas nela, para a venda.
    public var spent: Int
    /// Ponto de reunião da guarda.
    public var rally: Place
    /// Passos em que ela ainda não enxerga, por causa do clarão do Boitatá.
    public var blindTicks = 0

    public init(kind: TowerKind, spent: Int, rally: Place) {
        self.kind = kind
        self.spent = spent
        self.rally = rally
    }
}

/// O que uma torre faz em um nível.
public struct TowerStats: Equatable, Sendable {
    public var damage: Double
    /// Segundos entre dois tiros.
    public var interval: Double
    public var range: Double
    public var damageKind: DamageKind
    public var splash = 0.0
    public var hitsAir = true
    public var affliction = Affliction()
    /// Tiros por vez, ou saltos do raio.
    public var volley = 1
    /// Só no Quartel.
    public var guardHealth = 0.0
    public var guardArmor = 0.0

    public var damagePerSecond: Double { damage * Double(volley) / interval }
}

extension TowerKind {
    /// Quanto custa chegar ao nível dado.
    public func price(level: Int) -> Int {
        let prices = switch self {
        case .watch: [70, 100, 150, 240, 300]
        case .barracks: [70, 105, 155, 240, 300]
        case .healer: [100, 150, 220, 300, 360]
        case .mortar: [125, 190, 270, 350, 400]
        }
        return prices[level - 1]
    }

    public func stats(level: Int, path: TowerPath?, talent: Int = 0) -> TowerStats {
        var stats = base(level: level, path: path)
        // Cada grau de talento vale 8% de força; o último também aumenta o alcance.
        let boost = 1 + 0.08 * Double(talent)
        stats.damage *= boost
        stats.guardHealth *= boost
        if talent >= 3 { stats.range *= 1.08 }
        return stats
    }

    private func base(level: Int, path: TowerPath?) -> TowerStats {
        // O segundo nível do ofício é 45% mais forte.
        let mastery = level >= 5 ? 1.45 : 1
        switch path {
        case .hunters:
            return TowerStats(damage: 46 * mastery, interval: 1.25, range: 5.2, damageKind: .physical)
        case .blowpipes:
            return TowerStats(
                damage: 9 * mastery, interval: 0.36, range: 3.9, damageKind: .physical,
                affliction: .poisoning(perTick: 10 * mastery / 60, ticks: 180))
        case .cowhands:
            return TowerStats(
                damage: 17 * mastery, interval: 1, range: 3.4, damageKind: .physical,
                guardHealth: 260 * mastery, guardArmor: 0.45)
        case .capoeira:
            return TowerStats(
                damage: 24 * mastery, interval: 0.85, range: 3.4, damageKind: .physical,
                guardHealth: 170 * mastery, guardArmor: 0.15)
        case .prayer:
            var curse = Affliction.weakening(0.5, ticks: 210)
            curse.add(.slowing(0.3, ticks: 120))
            return TowerStats(
                damage: 84 * mastery, interval: 1.5, range: 3.9, damageKind: .magic, affliction: curse)
        case .thunder:
            return TowerStats(
                damage: 58 * mastery, interval: 1.45, range: 3.7, damageKind: .magic, volley: 4)
        case .fireworks:
            return TowerStats(
                damage: 40 * mastery, interval: 2.5, range: 4.6, damageKind: .blast, splash: 0.9, volley: 3)
        case .pestle:
            return TowerStats(
                damage: 62 * mastery, interval: 2.3, range: 2.7, damageKind: .blast, splash: 2.7, hitsAir: false,
                affliction: .stunning(ticks: 26))
        case nil: break
        }
        let row = min(level, 3) - 1
        switch self {
        case .watch:
            return TowerStats(
                damage: [5, 8.5, 13][row], interval: [0.8, 0.72, 0.65][row], range: [3.3, 3.6, 3.9][row],
                damageKind: .physical)
        case .barracks:
            return TowerStats(
                damage: [3, 6, 10][row], interval: 1, range: 3.2, damageKind: .physical,
                guardHealth: [55, 95, 150][row], guardArmor: [0, 0.15, 0.3][row])
        case .healer:
            return TowerStats(
                damage: [14, 28, 48][row], interval: 1.5, range: [3.1, 3.4, 3.7][row], damageKind: .magic)
        case .mortar:
            return TowerStats(
                damage: [13, 27, 48][row], interval: 3, range: [3.3, 3.5, 3.7][row], damageKind: .blast,
                splash: [1, 1.1, 1.25][row], hitsAir: false)
        }
    }
}

extension Tower {
    public func stats(_ talents: Talents) -> TowerStats {
        kind.stats(level: level, path: path, talent: talents[kind.talent])
    }

    /// Preço do próximo nível, ou `nil` no último.
    public var upgradePrice: Int? { level < Self.topLevel ? kind.price(level: level + 1) : nil }
    /// O próximo nível pede a escolha de um ofício.
    public var needsPath: Bool { level == 3 }
}
