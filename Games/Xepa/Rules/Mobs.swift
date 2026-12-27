import DefenseKit
import SuiteCore

/// Os bichados: o que sobrou da feira e resolveu andar.
public enum MobKind: String, CaseIterable, Codable, Sendable {
    case onion, potato, pepper, banana, cabbage, eggplant, corn, pumpkin, jackfruit

    public struct Stats: Sendable {
        public var name: String
        public var health: Double
        /// Casas por segundo.
        public var speed: Double
        public var damage: Double
        public var radius: Double
        /// Experiência que deixa.
        public var seeds: Int
        /// Quanto um empurrão o move. Zero não sai do lugar.
        public var lightness = 1.0
    }

    public var stats: Stats { Self.table[index] }
    var index: Int { Self.positions[self]! }

    private static let positions = Dictionary(uniqueKeysWithValues: allCases.enumerated().map { ($1, $0) })
    private static let table: [Stats] = [
        Stats(name: "Cebola", health: 11, speed: 1.6, damage: 5, radius: 0.42, seeds: 1),
        Stats(name: "Batata", health: 24, speed: 1.45, damage: 8, radius: 0.48, seeds: 2, lightness: 0.8),
        Stats(name: "Pimenta", health: 7, speed: 2.7, damage: 4, radius: 0.3, seeds: 1, lightness: 1.3),
        Stats(name: "Banana", health: 17, speed: 2.35, damage: 7, radius: 0.42, seeds: 2),
        Stats(name: "Repolho", health: 62, speed: 1.15, damage: 12, radius: 0.62, seeds: 4, lightness: 0.4),
        Stats(name: "Berinjela", health: 34, speed: 1.5, damage: 10, radius: 0.48, seeds: 3, lightness: 0.7),
        Stats(name: "Milho", health: 26, speed: 1.6, damage: 7, radius: 0.45, seeds: 3),
        Stats(name: "Abóbora", health: 1300, speed: 1.6, damage: 18, radius: 1.2, seeds: 40, lightness: 0),
        Stats(name: "Jacona", health: 7000, speed: 1.75, damage: 24, radius: 1.6, seeds: 80, lightness: 0),
    ]

    public var isBoss: Bool { self == .pumpkin || self == .jackfruit }
}

public struct Mob: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var kind: MobKind
    /// Maior, mais forte e com um caixote.
    public var isGiant = false
    public var position: Place
    public var heading = Place(0, 1)
    public var health: Double
    public var maxHealth: Double
    /// Velocidade de um empurrão, que passa logo.
    var push = Place.zero
    /// Passos que ainda pisca por ter apanhado.
    public var flash = 0
    /// Passos até poder bater, atirar ou investir de novo.
    var rest = 0
    /// Passos que uma investida ainda dura; negativo é a preparação.
    public var dash = 0
    public var slowTicks = 0
    /// Passos em que cocos e sardinhas não voltam a acertar.
    var coconutRest = 0
    var fishRest = 0
    /// Passo da partida em que pode voltar a morder.
    var nextBite = 0

    public var radius: Double { kind.stats.radius * (isGiant ? 1.7 : 1) }
    public var isPreparing: Bool { dash < 0 }
}

/// Quem vem, quanto e quando.
enum Timeline {
    struct Phase {
        /// Tipos e pesos do sorteio.
        var mix: [(MobKind, Int)]
        /// Quantos cabem na tela ao mesmo tempo.
        var crowd: Double
        /// Passos entre uma leva e a seguinte.
        var interval: Int
        var batch: Int
    }

    static func phase(_ minute: Int) -> Phase {
        switch minute {
        case 0: Phase(mix: [(.onion, 1)], crowd: 10, interval: 60, batch: 1)
        case 1: Phase(mix: [(.onion, 3), (.potato, 1)], crowd: 22, interval: 48, batch: 2)
        case 2: Phase(mix: [(.pepper, 3), (.onion, 2)], crowd: 38, interval: 42, batch: 3)
        case 3: Phase(mix: [(.potato, 3), (.banana, 2)], crowd: 52, interval: 36, batch: 3)
        case 4: Phase(mix: [(.onion, 3), (.banana, 2), (.eggplant, 1)], crowd: 70, interval: 32, batch: 4)
        case 5: Phase(mix: [(.cabbage, 1), (.pepper, 3), (.potato, 2)], crowd: 80, interval: 32, batch: 4)
        case 6: Phase(mix: [(.banana, 3), (.eggplant, 2), (.corn, 1)], crowd: 95, interval: 30, batch: 5)
        case 7: Phase(mix: [(.cabbage, 2), (.potato, 3), (.corn, 1)], crowd: 110, interval: 28, batch: 5)
        case 8: Phase(mix: [(.pepper, 4), (.banana, 3), (.eggplant, 2)], crowd: 140, interval: 24, batch: 6)
        case 9: Phase(mix: [(.cabbage, 2), (.banana, 3), (.eggplant, 2), (.corn, 1), (.potato, 2)], crowd: 160, interval: 24, batch: 6)
        default: Phase(mix: [(.cabbage, 2), (.pepper, 3), (.banana, 3), (.eggplant, 2), (.corn, 1)], crowd: 170, interval: 22, batch: 7)
        }
    }

    /// Multiplica a vida de quem entra no segundo dado.
    static func health(second: Int) -> Double {
        let m = Double(second) / 60
        let late = max(0, m - 10)
        return (1 + 0.3 * m + 0.045 * m * m) * (1 + 0.25 * late)
    }

    /// Multiplica o dano de quem entra no segundo dado.
    static func damage(second: Int) -> Double {
        let m = Double(second) / 60
        return 1 + 0.05 * m + 0.1 * max(0, m - 10)
    }

    enum Event { case giant(MobKind), ring(MobKind, Int), boss(MobKind) }

    static let bossSecond = 600

    static func event(second: Int, mode: Mode) -> Event? {
        switch second {
        case 90: return .giant(.onion)
        case 150: return .ring(.pepper, 22)
        case 180: return .giant(.potato)
        case 250: return .giant(.banana)
        case 300: return .boss(.pumpkin)
        case 345: return .ring(.onion, 30)
        case 390: return .giant(.eggplant)
        case 450: return .giant(.cabbage)
        case 495: return .ring(.banana, 30)
        case 510: return .giant(.corn)
        case 560: return .giant(.cabbage)
        case bossSecond: return .boss(.jackfruit)
        default:
            guard mode == .endless, second > bossSecond else { return nil }
            // Depois do chefe, um gigante por minuto e um chefe a cada três.
            if (second - bossSecond) % 180 == 0 { return .boss((second - bossSecond) % 360 == 0 ? .jackfruit : .pumpkin) }
            return second % 60 == 30 ? .giant(.cabbage) : second % 60 == 15 ? .ring(.eggplant, 24) : nil
        }
    }
}

/// Direções exatas, por contas que dão o mesmo valor em qualquer máquina. 1024 por volta.
enum Turn {
    static let full = 1024
    private static let table: [Place] = {
        let (c, s) = (0.99998117528260111, 0.00613588464915448)
        var result = [Place(1, 0)]
        for _ in 1..<full {
            let last = result[result.count - 1]
            result.append(Place(last.x * c - last.y * s, last.x * s + last.y * c))
        }
        return result
    }()

    static func direction(_ step: Int) -> Place { table[((step % full) + full) % full] }

    static func rotated(_ place: Place, by step: Int) -> Place {
        let turn = direction(step)
        return Place(place.x * turn.x - place.y * turn.y, place.x * turn.y + place.y * turn.x)
    }
}
