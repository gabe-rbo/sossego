/// Um tiro no ar. Persegue o alvo pelo `id`; se ele some, cai onde ele estava.
///
/// A posição é uma mistura entre a origem e o alvo, então o tiro sempre chega no passo marcado.
public struct Shot<Look: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    public var look: Look
    public var origin: Place
    public var aim: Place
    /// Alvo perseguido, ou -1 se o tiro vai a um lugar fixo.
    public var target: Int
    public var age = 0
    public var flight: Int
    public var damage: Double
    public var kind: DamageKind
    /// Raio da explosão; zero acerta só o alvo.
    public var splash: Double
    public var affliction: Affliction
    public var hitsAir: Bool

    public init(
        _ look: Look, from origin: Place, to aim: Place, target: Int = -1, speed: Double, damage: Double,
        kind: DamageKind, splash: Double = 0, affliction: Affliction = Affliction(), hitsAir: Bool = true
    ) {
        self.look = look
        self.origin = origin
        self.aim = aim
        self.target = target
        flight = max(1, Int((origin.distance(to: aim) / speed * 60).rounded()))
        self.damage = damage
        self.kind = kind
        self.splash = splash
        self.affliction = affliction
        self.hitsAir = hitsAir
    }

    public var hasLanded: Bool { age >= flight }

    /// Onde o tiro está, adiantado de `ahead` passos para o desenho.
    public func position(ahead: Double = 0) -> Place { origin.mixed(with: aim, fraction(ahead: ahead)) }

    public func fraction(ahead: Double = 0) -> Double { min(1, (Double(age) + ahead) / Double(flight)) }
}
