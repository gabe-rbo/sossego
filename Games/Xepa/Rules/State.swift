import DefenseKit
import SuiteCore

/// Uma semente no chão: experiência.
public struct Seed: Codable, Equatable, Sendable {
    public var position: Place
    public var value: Int
    /// Já vem voando até o herói.
    public var isPulled = false
}

public struct Pickup: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// Recupera vida.
        case pastel
        /// Puxa todas as sementes.
        case whistle
        /// Derruba todos os pequenos da tela.
        case firecracker
        case coin
        /// De um gigante: melhora uma arma, ou a torna especial.
        case crate
    }

    public var kind: Kind
    public var position: Place
}

public struct Missile: Codable, Equatable, Sendable {
    public enum Look: String, Codable, Sendable {
        case tomato, pineapple, thorn, fish
        /// Dos bichados.
        case kernel, chunk
    }

    public var look: Look
    public var position: Place
    /// Casas por passo.
    public var velocity: Place
    public var damage: Double
    public var age = 0
    public var life: Int
    /// Raio do toque, ou da explosão no abacaxi.
    public var size: Double
    var pierce = 0
    var splash = 0.0
    /// Último atingido, para não bater duas vezes seguidas no mesmo.
    var last = -1

    public var isHostile: Bool { look == .kernel || look == .chunk }
}

public struct Puddle: Codable, Equatable, Sendable {
    public var position: Place
    public var radius: Double
    public var damage: Double
    public var age = 0
    public var life: Int
    public var isSpecial: Bool
}

public struct Effect: Codable, Equatable, Sendable {
    public enum Look: Codable, Equatable, Sendable {
        case juice(MobKind), sweep, spin, burst, peck, ring, heal, flash
    }

    public var look: Look
    public var position: Place
    /// Rumo, na varrida.
    public var heading = Place(1, 0)
    public var size: Double
    public var age = 0
    public var life: Int
}

public struct Hero: Codable, Equatable, Sendable {
    public var position = Place(0, 0)
    /// Para onde olha. Nunca é zero.
    public var heading = Place(1, 0)
    public var isWalking = false
    public var health: Double
    public var flash = 0
    /// Passos sem apanhar depois de se levantar.
    public var grace = 0
}

public struct XepaState: Codable, Equatable, Sendable {
    /// O que a tela mostra, em casas. A simulação usa para decidir de onde eles entram.
    public static let view = Place(30, 19)
    public static let slots = 4

    public let options: XepaOptions
    var random: SeededGenerator

    public internal(set) var tick = 0
    public internal(set) var hero: Hero
    /// Direção pedida, com comprimento 0 ou 1.
    var steering = Place.zero
    public internal(set) var power: Power
    public internal(set) var arms: [Owned<Arm>]
    public internal(set) var gear: [Owned<Gear>] = []
    public internal(set) var level = 1
    public internal(set) var seedsHeld = 0
    /// Ofertas à espera de uma escolha. Enquanto há, o tempo não passa.
    public internal(set) var offers: [Offer] = []
    public internal(set) var pendingLevels = 0
    var nextHurt = 0
    public internal(set) var swaps: Int
    public internal(set) var revivals: Int

    public internal(set) var mobs: [Mob] = []
    public internal(set) var missiles: [Missile] = []
    public internal(set) var puddles: [Puddle] = []
    public internal(set) var seeds: [Seed] = []
    public internal(set) var pickups: [Pickup] = []
    public internal(set) var effects: [Effect] = []
    /// Giro dos cocos, em 1024 avos de volta.
    public internal(set) var spin = 0

    public internal(set) var kills = 0
    public internal(set) var score = 0
    var coinCents = 0
    /// Fração de semente que sobrou do bônus de experiência.
    var growCents = 0.0
    public internal(set) var hasBeatenBoss = false
    /// O que veio no último caixote, e por quantos passos ainda aparece.
    public internal(set) var found: Offer?
    public internal(set) var foundTicks = 0
    var nextID = 0
    /// Dano por arma, para o resumo do fim.
    public internal(set) var tally: [Double] = Array(repeating: 0, count: Arm.allCases.count)

    public var seconds: Int { tick / 60 }
    public var minute: Int { seconds / 60 }
    public var isChoosing: Bool { !offers.isEmpty }
    /// Sementes para o próximo nível.
    public var seedsNeeded: Int { Self.need(level) }
    public var boss: Mob? { mobs.last { $0.kind.isBoss } }
    public var coins: Int { coinCents / 100 }
    /// Trocados que a partida rende ao acabar.
    public var payout: Int {
        let base = Double(coins) + Double(seconds) / 8 + (hasBeatenBoss ? 60 : 0)
        return Int((base * options.difficulty.pay * options.venue.pay).rounded())
    }

    static func need(_ level: Int) -> Int { 5 + (level - 1) * 5 + max(0, level - 12) * 6 + max(0, level - 24) * 10 }

    /// Onde estão os cocos agora, para o desenho e para bater.
    public func coconuts(ahead: Double = 0) -> [Place] {
        guard let own = arms.first(where: { $0.kind == .coconut }), own.active > 0 || own.level == Arm.special else { return [] }
        let stats = own.kind.stats(level: own.level)
        let angle = spin + Int(ahead * Double(Self.spinStep))
        return (0..<stats.count).map { hero.position + Turn.direction(angle + $0 * Turn.full / stats.count) * (stats.size * power.area) }
    }

    static let spinStep = 11

    /// Raio do pregão, se ele está na mão.
    public var shoutRadius: Double? {
        arms.first { $0.kind == .shout }.map { $0.kind.stats(level: $0.level).size * power.area }
    }

    mutating func newID() -> Int {
        nextID += 1
        return nextID
    }

    mutating func show(_ look: Effect.Look, at position: Place, size: Double = 1, life: Int = 16, heading: Place = Place(1, 0)) {
        guard effects.count < 70 else { return }
        effects.append(Effect(look: look, position: position, heading: heading, size: size, life: life))
    }

    /// Número de 0 a 1.
    mutating func fraction() -> Double { Double(random.int(below: 1 << 20)) / Double(1 << 20) }
}

/// Os bichados separados por região, refeito a cada passo. Assim cada golpe só olha quem está perto.
struct Crowd {
    private static let side = 34
    private static let cell = 1.6
    private static let reach = 0.85

    private let origin: Place
    private var heads = [Int32](repeating: -1, count: side * side)
    private var nexts: [Int32]
    /// Grandes demais para a grade.
    private var large: [Int] = []

    init(_ mobs: [Mob], around center: Place) {
        origin = center - Place(1, 1) * (Double(Self.side) * Self.cell / 2)
        nexts = [Int32](repeating: -1, count: mobs.count)
        for index in mobs.indices {
            if mobs[index].radius > Self.reach { large.append(index); continue }
            let slot = Self.slot(mobs[index].position - origin)
            nexts[index] = heads[slot]
            heads[slot] = Int32(index)
        }
    }

    private static func clamp(_ value: Double) -> Int { min(max(Int(value / cell), 0), side - 1) }
    private static func slot(_ place: Place) -> Int { clamp(place.y) * side + clamp(place.x) }

    /// Chama `body` com cada um que toca o círculo.
    func visit(_ mobs: [Mob], near place: Place, radius: Double, _ body: (Int) -> Void) {
        let (low, high) = (place - origin - Place(1, 1) * (radius + Self.reach), place - origin + Place(1, 1) * (radius + Self.reach))
        for row in Self.clamp(low.y)...Self.clamp(high.y) {
            for column in Self.clamp(low.x)...Self.clamp(high.x) {
                var index = Int(heads[row * Self.side + column])
                while index >= 0 {
                    if touches(mobs[index], place, radius) { body(index) }
                    index = Int(nexts[index])
                }
            }
        }
        for index in large where touches(mobs[index], place, radius) { body(index) }
    }

    @inline(__always) private func touches(_ mob: Mob, _ place: Place, _ radius: Double) -> Bool {
        let gap = mob.position - place, limit = radius + mob.radius
        return gap.x * gap.x + gap.y * gap.y <= limit * limit
    }

    func near(_ mobs: [Mob], _ place: Place, _ radius: Double) -> [Int] {
        var found: [Int] = []
        visit(mobs, near: place, radius: radius) { if mobs[$0].health > 0 { found.append($0) } }
        return found
    }
}
