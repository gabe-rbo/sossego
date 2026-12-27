import AkariRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Ponteiro, teclado e VoiceOver. O arrasto em andamento vive aqui e vira uma única jogada.
struct AkariBoardView: View {
    let state: AkariState
    let analysis: AkariAnalysis
    let hint: AkariHint?
    let session: GameSession<AkariRules>
    let requestHint: () -> Void

    @State private var stroke: Stroke?

    private struct Stroke {
        let button: GridPointerEvent.Button
        let origin: GridPoint
        /// `nil` enquanto o ponteiro está fora do tabuleiro.
        var last: GridPoint?
        /// Depois de sair da primeira casa, o gesto não é mais um clique.
        var hasLeft = false
        var cells: [GridPoint] = []
    }

    var body: some View {
        let painter = AkariPainter(state: state, analysis: analysis, preview: stroke?.cells ?? [], hint: hint)

        GridBoard(
            size: state.board.size,
            label: label,
            onPointer: point,
            onKey: key,
            draw: painter.draw)
            .onChange(of: state) { stroke = nil }
    }

    // MARK: Ponteiro

    private func point(_ event: GridPointerEvent) {
        if event.phase == .began {
            stroke = session.acceptsInput
                ? event.cell.map { Stroke(button: event.button, origin: $0, last: $0) }
                : nil
            return
        }
        guard var current = stroke, event.phase == .ended || event.cell != current.last else { return }
        extend(&current, to: event.cell)
        guard event.phase == .ended else {
            stroke = current
            return
        }
        stroke = nil
        if !current.hasLeft {
            tap(current.origin, current.button)
        } else if !current.cells.isEmpty {
            session.play(AkariMove(.cross, at: current.cells))
        }
    }

    private func extend(_ stroke: inout Stroke, to cell: GridPoint?) {
        if cell != stroke.origin { stroke.hasLeft = true }
        let previous = stroke.last
        stroke.last = cell
        // Com o botão principal, só pinta o arrasto que começa em uma casa vazia.
        guard stroke.hasLeft, stroke.button == .secondary || isFree(stroke.origin) else { return }
        if stroke.cells.isEmpty { add(stroke.origin, to: &stroke) }
        guard let cell else { return }
        for step in previous?.path(to: cell) ?? [cell] { add(step, to: &stroke) }
    }

    private func add(_ cell: GridPoint, to stroke: inout Stroke) {
        if isFree(cell), !stroke.cells.contains(cell) { stroke.cells.append(cell) }
    }

    private func isFree(_ cell: GridPoint) -> Bool { state.board.isWhite(cell) && state[cell] == .empty }

    private func tap(_ cell: GridPoint, _ button: GridPointerEvent.Button) {
        button == .primary ? cycle(cell) : toggleCross(cell)
    }

    private func cycle(_ cell: GridPoint) {
        guard state.board.isWhite(cell) else { return }
        let next: AkariMark = switch state[cell] {
        case .empty: .lamp
        case .lamp: .cross
        case .cross: .empty
        }
        session.play(AkariMove(next, at: [cell]))
    }

    /// Não apaga lâmpadas: o × é só anotação.
    private func toggleCross(_ cell: GridPoint) {
        guard state.board.isWhite(cell), state[cell] != .lamp else { return }
        session.play(AkariMove(state[cell] == .cross ? .empty : .cross, at: [cell]))
    }

    // MARK: Teclado

    private func key(_ cell: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let action: () -> Void
        switch press.characters.lowercased() {
        case " ": action = { cycle(cell) }
        case "x": action = { toggleCross(cell) }
        case "h": action = requestHint
        default: return false
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down { action() }
        return true
    }

    // MARK: VoiceOver

    private func label(_ cell: GridPoint) -> String {
        var parts = ["Linha \(cell.row + 1), coluna \(cell.column + 1)"]
        switch state.board[cell] {
        case .black(let clue):
            parts.append(clue.map { "casa preta com o número \($0)" } ?? "casa preta")
            if let status = analysis.clues[cell] {
                parts.append(status == .satisfied ? "completa" : status.isViolated ? "com erro" : "incompleta")
            }
        case .white:
            switch state[cell] {
            case .empty: parts.append("vazia")
            case .lamp: parts.append("lâmpada")
            case .cross: parts.append("marcada com ×")
            }
            parts.append(analysis.lit.contains(cell) ? "iluminada" : "escura")
            if analysis.conflictingLamps.contains(cell) { parts.append("em conflito com outra lâmpada") }
        }
        if hint?.move.changes.contains(where: { $0.cell == cell }) == true {
            parts.append("indicada pela dica")
        } else if hint?.evidence == cell {
            parts.append("destacada pela dica")
        }
        return parts.joined(separator: ", ")
    }
}
