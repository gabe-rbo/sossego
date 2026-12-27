/// Em quem uma torre atira quando há mais de um inimigo ao alcance.
public enum Targeting: String, CaseIterable, Codable, Sendable {
    case first, last, strongest, weakest, nearest

    public var name: String {
        switch self {
        case .first: "Primeiro"
        case .last: "Último"
        case .strongest: "Mais forte"
        case .weakest: "Mais fraco"
        case .nearest: "Mais perto"
        }
    }

    /// Um inimigo ao alcance. `remaining` é o que falta andar até a saída.
    public struct Candidate {
        public var index: Int
        public var remaining: Double
        public var health: Double
        public var distance: Double

        public init(index: Int, remaining: Double, health: Double, distance: Double) {
            self.index = index
            self.remaining = remaining
            self.health = health
            self.distance = distance
        }
    }

    /// Se `a` deve ser alvo antes de `b`. Em empate vence quem está mais perto da saída.
    public func prefers(_ a: Candidate, over b: Candidate) -> Bool {
        let (x, y) = switch self {
        case .first: (a.remaining, b.remaining)
        case .last: (-a.remaining, -b.remaining)
        case .strongest: (-a.health, -b.health)
        case .weakest: (a.health, b.health)
        case .nearest: (a.distance, b.distance)
        }
        return x != y ? x < y : a.remaining < b.remaining
    }
}
