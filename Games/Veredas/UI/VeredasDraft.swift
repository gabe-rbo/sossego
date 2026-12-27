import SuiteCore
import VeredasRules

/// A jogada que se está montando: a peça já encaixada, mas ainda sem confirmar.
struct VeredasDraft: Equatable {
    var point: GridPoint
    var rotation: Int
    var claim: Int?
    /// Trechos em que cabe uma bandeirinha com a peça assim.
    private(set) var claims: [Int] = []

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
        guard claims.contains(segment) else { return }
        claim = claim == segment ? nil : segment
    }

    private mutating func refresh(_ state: VeredasRules.State) {
        claims = VeredasRules.claims(for: VeredasMove(point, rotation: rotation), in: state)
        // O mesmo trecho pode continuar livre depois do giro.
        if let claim, !claims.contains(claim) { self.claim = nil }
    }

    var move: VeredasMove { VeredasMove(point, rotation: rotation, claim: claim) }
}
