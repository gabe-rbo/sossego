import DefenseKit
import SuiteCore

public enum CritterKind: String, CaseIterable, Codable, Sendable {
    case ant, termite, roach, pillbug, mosquito, slug, spider, spiderling, beetle

    public struct Stats: Sendable {
        public var name: String
        public var note: String
        /// Multiplica a vida da onda.
        public var health: Double
        /// Casas por segundo.
        public var speed: Double
        public var defenses = Defenses()
        /// Multiplica as moedas da onda.
        public var bounty = 1.0
        public var lives = 1
        public var radius = 0.36
        public var isFlying = false
        public var resistsCold = false
    }

    public var stats: Stats { Self.table[self]! }

    private static let table: [CritterKind: Stats] = [
        .ant: Stats(name: "Formiga", note: "Sem segredo.", health: 1, speed: 1.9),
        .termite: Stats(name: "Cupim", note: "Vem em bando apertado.", health: 0.5, speed: 1.9, bounty: 0.5, radius: 0.28),
        .roach: Stats(name: "Barata", note: "Corre muito, e a água escorre da casca.", health: 0.75, speed: 3.4, defenses: Defenses(ward: 0.5)),
        .pillbug: Stats(name: "Tatuzinho", note: "A casca segura pedras. Água e gelo passam.", health: 1.15, speed: 1.5,
                        defenses: Defenses(armor: 0.7)),
        .mosquito: Stats(name: "Mosquito", note: "Voa reto, por cima do labirinto.", health: 0.46, speed: 1.9, isFlying: true),
        .slug: Stats(name: "Lesma", note: "Aguenta muito, gosta de água e não sente o gelo.", health: 2, speed: 1.05,
                     defenses: Defenses(ward: 0.6), radius: 0.42,
                     resistsCold: true),
        .spider: Stats(name: "Aranha", note: "Ao cair, solta três filhotes.", health: 1.1, speed: 1.7, radius: 0.42),
        .spiderling: Stats(name: "Filhote", note: "Pequeno e apressado.", health: 0.22, speed: 2.4, bounty: 0.2, radius: 0.22),
        .beetle: Stats(name: "Besourão", note: "O chefe. Leva cinco vidas se passar. Jacas racham a couraça.", health: 13, speed: 1.2,
                       defenses: Defenses(armor: 0.55, ward: 0.5), bounty: 10, lives: 5, radius: 0.75),
    ]
}

public struct Critter: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var kind: CritterKind
    public var crossing: Field.Crossing
    public var wave: Int
    /// Casa de onde vem e casa para onde vai. Iguais enquanto entra no campo.
    public var cell: Int
    public var next: Int
    public var position: Place
    public var heading: Place
    public var health: Double
    public var maxHealth: Double
    public var bounty: Int
    public var affliction = Affliction()
    /// Quanto falta andar, em casas.
    public var remaining = 0.0
    public var hasLeaked = false

    public var stats: CritterKind.Stats { kind.stats }
}

/// O que vem em cada onda.
public enum Waves {
    public typealias Group = SpawnGroup<CritterKind>

    /// Vida de um bicho comum na onda `wave`, contada a partir de 1.
    public static func health(_ wave: Int) -> Double {
        let n = Double(wave - 1)
        return (16 * (1 + 0.24 * n + 0.05 * n * n) * growth(n)).rounded()
    }

    /// Depois da vigésima, a conta deixa de ser só quadrática: o jogo sem fim precisa acabar.
    private static func growth(_ n: Double) -> Double {
        var result = 1.0
        for _ in 0..<Int(n) { result *= 1.03 }
        return result
    }

    /// Moedas de um bicho comum na onda.
    public static func bounty(_ wave: Int) -> Double { 2 + Double(wave) * 0.35 }

    public static func groups(_ wave: Int, crossings: Int) -> [Group] {
        let extra = wave / 12
        func half(_ kind: CritterKind, _ count: Int, _ seconds: Double, after: Double = 0) -> [Group] {
            // O mesmo total, dividido entre as entradas.
            (0..<crossings).map { route in
                Group(kind, (count + route) / crossings, spacing: Int(seconds * Double(crossings) * 60),
                      delay: Int(after * 60) + route * 20, route: route)
            }
        }
        switch wave % 10 {
        case 1: return half(.ant, 10 + extra, 0.8)
        case 2: return half(.termite, (wave < 10 ? 12 : 20) + extra * 2, 0.25)
        case 3: return half(.roach, 10 + extra, 0.7)
        case 4: return half(.pillbug, 10 + extra, 0.8)
        case 5: return half(.mosquito, 10 + extra, 0.8)
        case 6: return half(.slug, 8 + extra, 1)
        case 7: return half(.spider, 8 + extra, 1)
        case 8: return half(.termite, 14 + extra, 0.3) + half(.roach, 6 + extra, 0.8, after: 4)
        case 9: return half(.mosquito, 7 + extra, 0.8) + half(.pillbug, 6 + extra, 0.8, after: 3)
        default: return [Group(.beetle, 1, spacing: 1, route: (wave / 10 - 1) % crossings)] + half(.ant, 8 + extra, 0.8, after: 3)
        }
    }
}
