/// Um grupo de inimigos iguais que entram em fila.
public struct SpawnGroup<Kind: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    public var kind: Kind
    public var count: Int
    /// Passos entre um e o seguinte.
    public var spacing: Int
    /// Passos desde o começo da onda até o primeiro.
    public var delay: Int
    /// Por qual entrada vêm.
    public var route: Int

    public init(_ kind: Kind, _ count: Int, spacing: Int, delay: Int = 0, route: Int = 0) {
        self.kind = kind
        self.count = count
        self.spacing = max(1, spacing)
        self.delay = delay
        self.route = route
    }
}

/// Solta no campo os inimigos das ondas chamadas. Ondas podem se sobrepor.
public struct Spawner<Kind: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    public struct Pending: Codable, Equatable, Sendable {
        public var group: SpawnGroup<Kind>
        public var wave: Int
    }

    public private(set) var pending: [Pending] = []

    public init() {}

    public var isEmpty: Bool { pending.isEmpty }
    public var remaining: Int { pending.reduce(0) { $0 + $1.group.count } }

    public mutating func start(_ groups: [SpawnGroup<Kind>], wave: Int) {
        pending += groups.filter { $0.count > 0 }.map { Pending(group: $0, wave: wave) }
    }

    /// Passa um passo e entrega a `body` quem entra agora, com a entrada e a onda.
    public mutating func tick(_ body: (Kind, _ route: Int, _ wave: Int) -> Void) {
        guard !pending.isEmpty else { return }
        for index in pending.indices {
            if pending[index].group.delay > 0 {
                pending[index].group.delay -= 1
            } else {
                body(pending[index].group.kind, pending[index].group.route, pending[index].wave)
                pending[index].group.count -= 1
                pending[index].group.delay = pending[index].group.spacing - 1
            }
        }
        pending.removeAll { $0.group.count <= 0 }
    }
}
