import DefenseKit

public enum EnemyKind: String, CaseIterable, Codable, Sendable {
    case visagem, saci, corpoSeco, morcego, lobisomem, feiticeira, mula, maeDoOuro, mapinguari
    case cuca, boitata

    /// Números de um inimigo na dificuldade normal. Velocidade em casas por segundo.
    public struct Stats: Sendable {
        public var name: String
        public var note: String
        public var health: Double
        public var speed: Double
        public var defenses: Defenses
        /// Dano de cada golpe em quem o segura.
        public var damage: Double
        public var bounty: Int
        public var lives: Int
        public var radius: Double
        public var isFlying = false
        public var isBoss = false
    }

    public var stats: Stats { Self.table[self]! }

    private static let table: [EnemyKind: Stats] = [
        .visagem: Stats(
            name: "Visagem", note: "Vem em bando e cai fácil.",
            health: 34, speed: 0.95, defenses: Defenses(), damage: 4, bounty: 5, lives: 1, radius: 0.3),
        .saci: Stats(
            name: "Saci", note: "Pula depressa e escapa de quem demora a mirar.",
            health: 30, speed: 1.75, defenses: Defenses(), damage: 4, bounty: 5, lives: 1, radius: 0.28),
        .corpoSeco: Stats(
            name: "Corpo-seco", note: "Casca dura contra flechas. Magia resolve.",
            health: 115, speed: 0.7, defenses: Defenses(armor: 0.6), damage: 9, bounty: 10, lives: 1, radius: 0.34),
        .morcego: Stats(
            name: "Morcego", note: "Voa por cima da guarda e das bombas.",
            health: 58, speed: 1.2, defenses: Defenses(), damage: 0, bounty: 8, lives: 1, radius: 0.28, isFlying: true),
        .lobisomem: Stats(
            name: "Lobisomem", note: "Bate forte e se cura quando ninguém o fere.",
            health: 210, speed: 1.15, defenses: Defenses(ward: 0.15), damage: 20, bounty: 16, lives: 1, radius: 0.38),
        .feiticeira: Stats(
            name: "Feiticeira", note: "Cura quem anda por perto e resiste à magia.",
            health: 190, speed: 0.8, defenses: Defenses(ward: 0.75), damage: 10, bounty: 20, lives: 1, radius: 0.33),
        .mula: Stats(
            name: "Mula sem cabeça", note: "Galopa por cima da guarda até perder metade da vida.",
            health: 330, speed: 1.7, defenses: Defenses(armor: 0.15), damage: 26, bounty: 26, lives: 2, radius: 0.45),
        .maeDoOuro: Stats(
            name: "Mãe-do-ouro", note: "Bola de fogo voadora, quase imune à magia.",
            health: 230, speed: 0.9, defenses: Defenses(ward: 0.75), damage: 0, bounty: 24, lives: 2, radius: 0.34,
            isFlying: true),
        .mapinguari: Stats(
            name: "Mapinguari", note: "Gigante de couro grosso. Cada golpe atinge todos em volta.",
            health: 1000, speed: 0.55, defenses: Defenses(armor: 0.6), damage: 48, bounty: 60, lives: 3, radius: 0.6),
        .cuca: Stats(
            name: "Cuca", note: "Chama visagens enquanto anda.",
            health: 5500, speed: 0.42, defenses: Defenses(armor: 0.1, ward: 0.4), damage: 70, bounty: 250, lives: 20,
            radius: 0.7, isBoss: true),
        .boitata: Stats(
            name: "Boitatá", note: "O clarão dos olhos cega a torre mais próxima.",
            health: 15000, speed: 0.4, defenses: Defenses(armor: 0.5, ward: 0.2), damage: 95, bounty: 500, lives: 20,
            radius: 0.8, isBoss: true),
    ]
}

public struct Enemy: Codable, Equatable, Sendable, Identifiable {
    public var id: Int
    public var kind: EnemyKind
    public var route: Int
    /// Quanto já andou na rota, em casas.
    public var distance: Double
    /// Desvio para o lado, para o bando não andar em fila perfeita.
    public var offset: Double
    public var position: Place
    public var health: Double
    public var maxHealth: Double
    public var affliction = Affliction()
    /// Quem o segura, ou -1.
    public var holder = -1
    public var cooldown = 0
    /// Contagem do poder próprio: cura, chamado ou clarão.
    public var power = 0
    /// Passos desde o último ferimento.
    public var sinceHurt = 0
    /// Moedas que vale; zero para quem foi chamado pela Cuca.
    public var bounty = 0
    /// Chegou ao arraial.
    public var hasLeaked = false

    public var stats: EnemyKind.Stats { kind.stats }
    /// A mula não para para ninguém enquanto está inteira.
    public var isCharging: Bool { kind == .mula && health > maxHealth / 2 }
    public var isHeld: Bool { holder >= 0 }
}
