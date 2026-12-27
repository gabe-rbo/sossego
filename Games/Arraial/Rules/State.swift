import DefenseKit
import SuiteCore

/// O desenho de um tiro.
public enum ShotLook: String, Codable, Sendable { case arrow, heavyArrow, dart, spark, prayer, bomb, rocket }

/// Algo que só aparece na tela por um instante.
public struct Effect: Codable, Equatable, Sendable {
    public enum Look: String, Codable, Sendable {
        case coins, blast, zap, quake, heal, bolt, whistle, levelUp, fall, poof, glare, spin, critical, leak
    }

    public var look: Look
    public var position: Place
    /// Outra ponta, para raios; senão igual a `position`.
    public var end: Place
    /// Raio, quantidade de moedas ou outro número que o desenho usa.
    public var size: Double
    public var age = 0
    public var life: Int
}

/// Um raio do temporal que ainda vai cair.
public struct Bolt: Codable, Equatable, Sendable {
    public var position: Place
    public var delay: Int
}

public struct ArraialState: Codable, Equatable, Sendable {
    public static let width = 20.0
    public static let height = 12.0
    public static let startingLives = 20

    public let options: ArraialOptions
    var random: SeededGenerator

    public internal(set) var tick = 0
    public internal(set) var gold: Int
    public internal(set) var lives = Self.startingLives
    /// Ondas já chamadas.
    public internal(set) var wave = 0
    /// Passos até a próxima onda entrar sozinha, ou -1 se a contagem não está correndo.
    public internal(set) var countdown = -1
    var spawner = Spawner<EnemyKind>()

    /// Um lugar por ponto de construção da fase.
    public internal(set) var towers: [Tower?]
    public internal(set) var enemies: [Enemy] = []
    public internal(set) var fighters: [Fighter] = []
    public internal(set) var hero: Hero
    public internal(set) var shots: [Shot<ShotLook>] = []
    public internal(set) var bolts: [Bolt] = []
    public internal(set) var effects: [Effect] = []
    public internal(set) var stormCooldown = 0
    public internal(set) var militiaCooldown = 0
    public internal(set) var kills = 0
    var nextID = 0
    /// Ajustes da fase, copiados para os testes de equilíbrio poderem variar.
    var healthScale: Double
    var income: Int

    public var stage: Stage { Stage.all[options.stage] }
    public var totalWaves: Int { stage.waves.count }
    public var hasStarted: Bool { wave > 0 }
    /// Dá para chamar a próxima onda agora.
    public var canCallWave: Bool { wave < totalWaves && (wave == 0 || countdown >= 0) }
    /// Moedas ganhas por chamar a próxima onda já.
    public var earlyBonus: Int { countdown > 0 ? (countdown + 59) / 60 : 0 }
    public var heroFighter: Fighter { fighters[0] }
    /// Inimigos que ainda vão entrar nas ondas já chamadas.
    public var incoming: Int { spawner.remaining }

    /// Estrelas que esta partida vale se terminar agora com vitória.
    public var stars: Int { Self.stars(lives: lives) }

    public static func stars(lives: Int) -> Int {
        lives >= 18 ? 3 : lives >= 10 ? 2 : lives > 0 ? 1 : 0
    }

    public func upgradePrice(at spot: Int) -> Int? { towers[spot]?.upgradePrice }

    /// Antes da primeira onda dá para mudar de ideia sem perder nada.
    public func refund(at spot: Int) -> Int {
        guard let tower = towers[spot] else { return 0 }
        return hasStarted ? tower.spent * 3 / 4 : tower.spent
    }

    public static let stormSeconds = 55
    public static let stormRadius = 1.7
    public static let militiaSeconds = 16
    public static let boltRadius = 0.95

    public var boltDamage: Double {
        (40 + 5 * Double(wave)) * (1 + 0.2 * Double(options.talents[.storm]))
    }

    mutating func newID() -> Int {
        nextID += 1
        return nextID
    }

    mutating func show(_ look: Effect.Look, at position: Place, to end: Place? = nil, size: Double = 1, life: Int = 24) {
        // Um limite para uma horda não encher a tela nem o arquivo salvo.
        guard effects.count < 90 else { return }
        effects.append(Effect(look: look, position: position, end: end ?? position, size: size, life: life))
    }
}

public enum ArraialInput: Codable, Equatable, Sendable {
    case build(spot: Int, TowerKind)
    case upgrade(spot: Int)
    case choosePath(spot: Int, TowerPath)
    case sell(spot: Int)
    case setRally(spot: Int, Place)
    case setTargeting(spot: Int, Targeting)
    case callWave
    case storm(Place)
    case militia(Place)
    case moveHero(Place)
    case heroSkill
}
