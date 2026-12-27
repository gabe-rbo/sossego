import NetRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Ponteiro, teclado, VoiceOver e o giro animado das peças.
struct NetBoardView: View {
    let state: NetState
    let analysis: NetAnalysis
    let hint: NetHint?
    let session: GameSession<NetRules>
    let requestHint: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var gesture: Gesture?
    /// A última volta pedida aqui, para uma reta girar no sentido pedido e não só pelo mais curto.
    @State private var played: (cell: GridPoint, quarters: Int)?
    /// Avança um a cada mudança de posição; o valor animado persegue este.
    @State private var clock = 0.0
    @State private var turns: [NetTurn] = []

    private enum Gesture {
        case turn(GridPoint, quarters: Int)
        /// Um traço com Shift. `last` é `nil` enquanto o ponteiro está fora do tabuleiro.
        case lock([GridPoint], last: GridPoint?, isLocked: Bool)
    }

    var body: some View {
        var painter = NetPainter(state: state, analysis: analysis, hint: hint)
        if case .lock(let cells, _, let isLocked) = gesture { painter.preview = (Set(cells), isLocked) }

        return GridBoard(
            size: state.board.size,
            label: label,
            onPointer: point,
            onKey: key,
            draw: painter.drawGround,
            overlay: { metrics in
                NetPieces(painter: painter, metrics: metrics, turns: turns, clock: clock)
                    .accessibilityHidden(true)
            })
            .onChange(of: state) { old, new in
                gesture = nil
                animate(from: old, to: new)
            }
    }

    // MARK: Animação

    private func animate(from old: NetState, to new: NetState) {
        let intent = played
        played = nil
        guard old.board == new.board else {
            turns = []
            return
        }
        guard !reduceMotion else {
            turns = []
            return
        }
        let end = clock + 1
        let changed: [NetTurn] = new.board.size.points.compactMap { cell in
            let (before, after) = (old[cell], new[cell])
            guard before != after else { return nil }
            var quarters = [1, -1, 2].first { before.turned($0) == after } ?? 0
            if let intent, intent.cell == cell, before.turned(intent.quarters) == after { quarters = intent.quarters }
            return NetTurn(cell: cell, degrees: Double(quarters) * -90, end: end)
        }
        guard !changed.isEmpty else { return }
        // Voltas antigas já chegaram a zero e saem da lista.
        turns.removeAll { $0.end <= end - 8 }
        turns += changed
        withAnimation(.easeOut(duration: 0.2)) { clock = end }
    }

    // MARK: Ponteiro

    private func point(_ event: GridPointerEvent) {
        switch event.phase {
        case .began:
            gesture = nil
            guard session.acceptsInput, let cell = event.cell else { return }
            gesture = event.isShiftDown
                ? .lock([cell], last: cell, isLocked: !state.isLocked(cell))
                : .turn(cell, quarters: event.button == .primary ? 1 : -1)
        case .moved:
            extend(to: event.cell)
        case .ended:
            extend(to: event.cell)
            let finished = gesture
            gesture = nil
            switch finished {
            case .turn(let cell, let quarters):
                // Soltar fora da casa onde começou desiste do clique.
                if event.cell == cell { turn(cell, quarters) }
            case .lock(let cells, _, let isLocked):
                session.play(.lock(cells, isLocked))
            case nil:
                break
            }
        }
    }

    private func extend(to cell: GridPoint?) {
        guard case .lock(var cells, let last, let isLocked) = gesture, cell != last else { return }
        if let cell {
            for step in last?.path(to: cell) ?? [cell] where !cells.contains(step) { cells.append(step) }
        }
        gesture = .lock(cells, last: cell, isLocked: isLocked)
    }

    /// Peças travadas e a cruz não mudam: as regras recusam a jogada.
    private func turn(_ cell: GridPoint, _ quarters: Int) {
        if session.play(.turn(cell, quarters: quarters)) { played = (cell, quarters) }
    }

    // MARK: Teclado

    private func key(_ cell: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let action: () -> Void
        switch press.characters.lowercased() {
        case " ", "d": action = { turn(cell, 1) }
        case "a": action = { turn(cell, -1) }
        case "w": action = { turn(cell, 2) }
        case "l": action = { session.play(.lock([cell], !state.isLocked(cell))) }
        case "h": action = requestHint
        default: return false
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down { action() }
        return true
    }

    // MARK: VoiceOver

    private func label(_ cell: GridPoint) -> String {
        let piece = state[cell]
        let kind = switch piece.armCount {
        case 1: "ponta"
        case 2: piece.reaches(.up) == piece.reaches(.down) ? "reta" : "curva"
        case 3: "tê"
        default: "cruz"
        }
        let directions = piece.arms.map { direction in
            switch direction {
            case .up: "cima"
            case .right: "direita"
            case .down: "baixo"
            case .left: "esquerda"
            }
        }
        var parts = [
            "Linha \(cell.row + 1), coluna \(cell.column + 1)",
            "\(kind) para \(directions.formatted(.list(type: .and).locale(Locale(identifier: "pt_BR"))))",
            analysis.powered.contains(cell) ? "ligada" : "desligada",
        ]
        if state.isLocked(cell) { parts.append("travada") }
        if cell == state.board.source { parts.append("fonte") }
        if analysis.loopArms[cell] != nil { parts.append("em um circuito fechado") }
        if hint?.cell == cell { parts.append("indicada pela dica") }
        if hint?.evidence.contains(cell) == true { parts.append("destacada pela dica") }
        return parts.joined(separator: ", ")
    }
}

/// Uma volta em andamento: a peça já está na posição final e é desenhada `degrees` atrás,
/// até o relógio animado chegar em `end`.
struct NetTurn {
    let cell: GridPoint
    let degrees: Double
    let end: Double
}

/// As peças em um `Canvas` só. A animação interpola `clock`; parado, nada é redesenhado.
private struct NetPieces: View, Animatable {
    let painter: NetPainter
    let metrics: GridMetrics
    let turns: [NetTurn]
    var clock: Double

    nonisolated var animatableData: Double {
        get { clock }
        set { clock = newValue }
    }

    var body: some View {
        // Voltas seguidas na mesma casa se somam, então um clique no meio de outro não dá salto.
        var angles: [GridPoint: Double] = [:]
        for turn in turns {
            let remaining = min(1, max(0, turn.end - clock))
            if remaining > 0 { angles[turn.cell, default: 0] += turn.degrees * remaining }
        }
        return Canvas { context, _ in painter.drawPieces(&context, metrics, angles: angles) }
    }
}
