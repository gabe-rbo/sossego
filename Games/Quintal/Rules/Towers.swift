import DefenseKit
import SuiteCore

public enum TowerKind: String, CaseIterable, Codable, Sendable {
    case slingshot, sprinkler, slipper, jackfruit, popsicle, racket, herb

    public var name: String {
        switch self {
        case .slingshot: "Estilingue"
        case .sprinkler: "Esguicho"
        case .slipper: "Chinelo"
        case .jackfruit: "Jaqueira"
        case .popsicle: "Geladinho"
        case .racket: "Raquete"
        case .herb: "Arruda"
        }
    }

    public var note: String {
        switch self {
        case .slingshot: "Barato. Bom para erguer o labirinto."
        case .sprinkler: "Jato rápido, que também acerta quem voa."
        case .slipper: "Bate em todos em volta, e às vezes atordoa."
        case .jackfruit: "Joga jacas longe. Atinge vários no chão."
        case .popsicle: "Gela quem está perto do alvo e o deixa lento."
        case .racket: "Choque em até quatro voadores de uma vez."
        case .herb: "Não ataca. Fortalece as torres encostadas nela."
        }
    }

    public var price: Int {
        switch self {
        case .slingshot: 5
        case .sprinkler: 20
        case .slipper: 30
        case .jackfruit: 40
        case .popsicle: 40
        case .racket: 45
        case .herb: 60
        }
    }

    public static let topLevel = 5

    /// Quanto custa chegar ao nível dado.
    public func price(level: Int) -> Int {
        // O estilingue é barato para erguer e caro para melhorar: não pode resolver o jogo sozinho.
        let factor = self == .slingshot ? [1, 3.6, 10, 26, 66][level - 1] : [1, 1.6, 3.4, 7.5, 18][level - 1]
        return Int((Double(price) * factor / 5).rounded()) * 5
    }

    public func stats(level: Int) -> TowerStats {
        let power = [1, 2.3, 5.2, 12, 30][level - 1]
        let reach = [0, 0.15, 0.3, 0.45, 0.8][level - 1]
        return switch self {
        case .slingshot:
            TowerStats(damage: 8 * power, interval: 0.75, range: 3.3 + reach, kind: .physical)
        case .sprinkler:
            TowerStats(damage: 4.8 * power, interval: 0.25, range: 3.6 + reach, kind: .magic)
        case .slipper:
            TowerStats(damage: 38 * power, interval: 1, range: 2.3 + reach / 2, kind: .physical, hitsAir: false)
        case .jackfruit:
            TowerStats(damage: 48 * power, interval: 2.2, range: 6 + reach, kind: .blast, splash: 1.3, hitsAir: false)
        case .popsicle:
            TowerStats(
                damage: 20 * power, interval: 1.3, range: 3.4 + reach, kind: .magic, splash: 1.2,
                affliction: .slowing([0.35, 0.4, 0.45, 0.5, 0.6][level - 1], ticks: 110))
        case .racket:
            TowerStats(damage: 42 * power, interval: 1, range: 4.5 + reach, kind: .magic, hitsGround: false, volley: 4)
        case .herb:
            TowerStats(damage: 0, interval: 1, range: 0, kind: .pure, boost: [0.3, 0.45, 0.65, 0.9, 1.3][level - 1])
        }
    }
}

public struct TowerStats: Equatable, Sendable {
    public var damage: Double
    public var interval: Double
    public var range: Double
    public var kind: DamageKind
    public var splash = 0.0
    public var hitsAir = true
    public var hitsGround = true
    public var volley = 1
    public var affliction = Affliction()
    /// Quanto fortalece cada vizinha.
    public var boost = 0.0

    public var damagePerSecond: Double { damage * Double(volley) / interval }
}

public struct Tower: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var kind: TowerKind
    /// Casa de cima à esquerda.
    public var corner: GridPoint
    public var level = 1
    public var targeting = Targeting.first
    public var cooldown = 0
    public var spent: Int
    /// Reforço que recebe das arrudas encostadas.
    public var boost = 0.0
    /// Rumo do último tiro, em radianos, para o desenho.
    public var angle = -Double.pi / 2

    public var center: Place { Place(Double(corner.column) + 1, Double(corner.row) + 1) }
    public var upgradePrice: Int? { level < TowerKind.topLevel ? kind.price(level: level + 1) : nil }

    public var stats: TowerStats {
        var stats = kind.stats(level: level)
        stats.damage *= 1 + boost
        return stats
    }

    /// Encosta por um lado inteiro ou por meio lado.
    func touches(_ other: Tower) -> Bool {
        let (rows, columns) = (abs(corner.row - other.corner.row), abs(corner.column - other.corner.column))
        return rows == 2 && columns < 2 || columns == 2 && rows < 2
    }
}
