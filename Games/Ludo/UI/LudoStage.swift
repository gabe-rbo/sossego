import LudoRules
import Observation
import SwiftUI

/// Onde cada peça aparece agora: igual às regras, menos enquanto uma anda casa por casa.
@MainActor @Observable final class LudoStage {
    /// Passo de cada peça de cada lugar.
    private(set) var steps: [[Int]]
    @ObservationIgnored private var cursor: Int
    @ObservationIgnored private var walk: Task<Void, Never>?

    static let pace = 0.075

    init(_ state: LudoState, cursor: Int) {
        steps = state.board.list
        self.cursor = cursor
    }

    /// Leva as peças à posição de agora; se foi só uma jogada adiante, andando.
    func follow(_ state: LudoState, cursor: Int, animates: Bool) {
        let isNext = cursor == self.cursor + 1
        self.cursor = cursor
        walk?.cancel()
        walk = nil
        guard isNext, animates, let trace = state.trace, state.die == nil else {
            // Um lançamento não muda nada, então não refaz a tela.
            if steps != state.board.list { steps = state.board.list }
            return
        }
        // Se a anterior não terminou de andar, ela chega de uma vez.
        var before = state.board.list
        before[trace.seat][trace.piece] = trace.from
        for capture in trace.captures { before[capture.seat][capture.piece] = steps[capture.seat][capture.piece] }
        if steps != before { steps = before }
        walk = Task { [weak self] in
            for step in trace.path.dropFirst() {
                withAnimation(.easeInOut(duration: Self.pace)) { self?.steps[trace.seat][trace.piece] = step }
                try? await Task.sleep(for: .seconds(Self.pace))
                if Task.isCancelled { return }
            }
            withAnimation(.snappy(duration: 0.3)) { self?.steps = state.board.list }
        }
    }
}
