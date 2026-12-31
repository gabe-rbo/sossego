import SuiteCore
import VeredasRules

/// A jogada que se está montando: a peça já encaixada, mas ainda sem confirmar.
struct VeredasDraft: Equatable {
    var point: GridPoint
    var rotation: Int
    private(set) var claim: Int?
    private(set) var flight: VeredasMove.Flight?
    /// Trechos em que cabe uma bandeirinha com a peça assim.
    private(set) var claims: [Int] = []
    /// O mirante ou jardim desta peça, se o beija-flor está na mão e pode pousar ali.
    private(set) var landing: Int?
    /// Quantos pontos dá chamar de volta o beija-flor que está pousado.
    private(set) var returning: Int?

    /// Encaixa na casa, com o giro pedido ou o próximo que couber. `nil` se a peça não cabe ali.
    init?(at point: GridPoint, near rotation: Int, in state: VeredasRules.State) {
        guard let kind = state.current,
              let fitting = Self.closest(to: rotation, in: state.land.rotations(of: kind, at: point)) else { return nil }
        self.point = point
        self.rotation = fitting
        refresh(state)
    }

    private static func closest(to rotation: Int, in choices: [Int]) -> Int? {
        choices.min { ($0 - rotation + 4) % 4 < ($1 - rotation + 4) % 4 }
    }

    /// Passa ao próximo giro que cabe.
    mutating func turn(in state: VeredasRules.State) {
        guard let kind = state.current,
              let next = Self.closest(to: rotation + 1, in: state.land.rotations(of: kind, at: point)),
              next != rotation else { return }
        rotation = next
        refresh(state)
    }

    mutating func toggle(_ segment: Int) {
        if segment == landing, !claims.contains(segment) { return toggleBird() }
        guard claims.contains(segment) else { return }
        claim = claim == segment && flight == nil ? nil : segment
        flight = nil
    }

    /// Pousa o beija-flor nesta peça, chama de volta o que está em outra ou desiste.
    mutating func toggleBird() {
        guard flight == nil else {
            (claim, flight) = (nil, nil)
            return
        }
        if let landing { (claim, flight) = (landing, .lands) } else if returning != nil { (claim, flight) = (nil, .returns) }
    }

    private mutating func refresh(_ state: VeredasRules.State) {
        claims = VeredasRules.claims(for: VeredasMove(point, rotation: rotation), in: state)
        landing = state.table.hasBirdInHand(state.turn) ? state.current.flatMap { Tile.all[$0].nook } : nil
        returning = state.table.birdPoints(of: state.turn, placingAt: point)
        if flight != nil { return }
        // O mesmo trecho pode continuar livre depois do giro.
        if let claim, !claims.contains(claim) { self.claim = nil }
    }

    var move: VeredasMove { VeredasMove(point, rotation: rotation, claim: claim, flight: flight) }
}
