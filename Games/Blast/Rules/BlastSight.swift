import SuiteCore

/// O que um computador enxerga: o mesmo que está na tela. Ficam de fora o sorteio e as teclas das pessoas.
public struct BlastSight: Sendable {
    public let options: BlastOptions
    public let phase: BlastState.Phase
    /// Passos jogados nesta rodada.
    public let clock: Int
    public let tiles: [BlastTile]
    public let items: [BlastItem?]
    public let bombs: [BlastBomb]
    /// Sem `holding` nem `goal`.
    public let tatus: [BlastTatu]
    public let flames: [UInt8]

    public init(_ state: BlastState) {
        options = state.options
        phase = state.phase
        clock = state.clock
        tiles = state.tiles
        items = state.items
        bombs = state.bombs
        tatus = state.tatus.map { tatu in
            var seen = tatu
            seen.holding = nil
            seen.goal = nil
            return seen
        }
        flames = state.flames
    }
}

/// O que um computador quer fazer neste passo: a direção que segura e se solta uma bomba agora, onde está.
public struct BlastOrder: Equatable, Sendable {
    public var direction: GridDirection?
    public var drop: Bool

    public init(_ direction: GridDirection? = nil, drop: Bool = false) {
        self.direction = direction
        self.drop = drop
    }
}
