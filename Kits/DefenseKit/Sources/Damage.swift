/// O tipo do golpe decide qual defesa o reduz.
public enum DamageKind: String, Codable, Sendable {
    /// Reduzido pela couraça.
    case physical
    /// Reduzido pela proteção contra magia.
    case magic
    /// Explosão: a couraça só conta pela metade.
    case blast
    /// Veneno e afins: nada reduz.
    case pure
}

/// Defesas de um inimigo, de 0 (nenhuma) a 1 (imune).
public struct Defenses: Equatable, Sendable {
    public var armor: Double
    public var ward: Double

    public init(armor: Double = 0, ward: Double = 0) {
        self.armor = armor
        self.ward = ward
    }

    /// Quanto do golpe passa. `weakening` é a fração das defesas que uma maldição tirou.
    public func passing(_ kind: DamageKind, weakening: Double = 0) -> Double {
        let blocked = switch kind {
        case .physical: armor
        case .magic: ward
        case .blast: armor / 2
        case .pure: 0.0
        }
        return 1 - blocked * (1 - weakening)
    }
}

/// O que um golpe deixa no alvo além do dano. Durações em passos.
public struct Affliction: Codable, Equatable, Sendable {
    /// Fração da velocidade perdida.
    public var slow = 0.0
    public var slowTicks = 0
    public var stunTicks = 0
    /// Dano por passo, que nenhuma defesa reduz.
    public var poison = 0.0
    public var poisonTicks = 0
    /// Fração das defesas perdida.
    public var weakening = 0.0
    public var weakeningTicks = 0

    public init() {}

    public static func slowing(_ fraction: Double, ticks: Int) -> Self {
        var result = Self()
        (result.slow, result.slowTicks) = (fraction, ticks)
        return result
    }

    public static func poisoning(perTick: Double, ticks: Int) -> Self {
        var result = Self()
        (result.poison, result.poisonTicks) = (perTick, ticks)
        return result
    }

    public static func stunning(ticks: Int) -> Self {
        var result = Self()
        result.stunTicks = ticks
        return result
    }

    public static func weakening(_ fraction: Double, ticks: Int) -> Self {
        var result = Self()
        (result.weakening, result.weakeningTicks) = (fraction, ticks)
        return result
    }

    public var isSlowed: Bool { slowTicks > 0 }
    public var isStunned: Bool { stunTicks > 0 }
    public var isPoisoned: Bool { poisonTicks > 0 }
    public var isWeakened: Bool { weakeningTicks > 0 }
    /// Multiplicador da velocidade agora.
    public var speedFactor: Double { isStunned ? 0 : isSlowed ? 1 - slow : 1 }
    public var currentWeakening: Double { isWeakened ? weakening : 0 }

    /// Efeitos iguais não se somam: vale o mais forte, e o tempo recomeça.
    public mutating func add(_ other: Affliction) {
        func merge(_ strength: inout Double, _ ticks: inout Int, _ newStrength: Double, _ newTicks: Int) {
            guard newTicks > 0 else { return }
            if ticks <= 0 || newStrength > strength {
                (strength, ticks) = (newStrength, newTicks)
            } else if newStrength == strength {
                ticks = max(ticks, newTicks)
            }
        }
        merge(&slow, &slowTicks, other.slow, other.slowTicks)
        merge(&poison, &poisonTicks, other.poison, other.poisonTicks)
        merge(&weakening, &weakeningTicks, other.weakening, other.weakeningTicks)
        stunTicks = max(stunTicks, other.stunTicks)
    }

    /// Passa um passo e devolve o dano do veneno.
    public mutating func tick() -> Double {
        let damage = isPoisoned ? poison : 0
        slowTicks = max(0, slowTicks - 1)
        stunTicks = max(0, stunTicks - 1)
        poisonTicks = max(0, poisonTicks - 1)
        weakeningTicks = max(0, weakeningTicks - 1)
        return damage
    }
}
