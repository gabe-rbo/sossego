import SuiteCore
import SuiteUI
import SwiftUI
import UnrulyRules

/// Ponteiro, teclado e VoiceOver.
struct UnrulyBoardView: View {
    let state: UnrulyState
    let analysis: UnrulyAnalysis
    let hint: UnrulyHint?
    let session: GameSession<UnrulyRules>
    let requestHint: () -> Void

    /// A casa onde o clique começou.
    @State private var pressed: (cell: GridPoint, isSecondary: Bool)?

    var body: some View {
        let painter = UnrulyPainter(state: state, analysis: analysis, hint: hint)
        GridBoard(size: state.board.size, label: label, onPointer: point, onKey: key, draw: painter.draw)
    }

    // MARK: Marcas

    /// Casas impressas não mudam: as regras recusam a jogada.
    private func put(_ mark: UnrulyMark, at cell: GridPoint) {
        session.play(UnrulyMove(mark, at: state.board.size.index(cell)))
    }

    private func cycle(_ cell: GridPoint, isBackward: Bool) {
        let next: UnrulyMark = switch state.marks[state.board.size.index(cell)] {
        case .empty: isBackward ? .one : .zero
        case .zero: isBackward ? .empty : .one
        case .one: isBackward ? .zero : .empty
        }
        put(next, at: cell)
    }

    private func point(_ event: GridPointerEvent) {
        switch event.phase {
        case .began:
            pressed = session.acceptsInput ? event.cell.map { ($0, event.button == .secondary) } : nil
        case .moved:
            break
        case .ended:
            // Soltar fora da casa onde começou desiste do clique.
            if let pressed, pressed.cell == event.cell { cycle(pressed.cell, isBackward: pressed.isSecondary) }
            pressed = nil
        }
    }

    private func key(_ cell: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let action: () -> Void
        switch press.key {
        case .delete, .deleteForward: action = { put(.empty, at: cell) }
        default:
            switch press.characters.lowercased() {
            case "0": action = { put(.zero, at: cell) }
            case "1": action = { put(.one, at: cell) }
            case " ": action = { cycle(cell, isBackward: false) }
            case "x", "\u{7F}", "\u{8}": action = { put(.empty, at: cell) }
            case "h": action = requestHint
            default: return false
            }
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down { action() }
        return true
    }

    // MARK: VoiceOver

    private func label(_ point: GridPoint) -> String {
        let side = state.board.side, cell = state.board.size.index(point), mark = state.marks[cell]
        var parts = ["Linha \(point.row + 1), coluna \(point.column + 1)", mark == .empty ? "vazia" : String(mark.rawValue)]
        if state.isGiven(cell) { parts.append("impressa") }
        if analysis.tripled.contains(cell) { parts.append("em três iguais seguidos") }
        if analysis.crowded.contains(cell) { parts.append("algarismo demais na fileira") }
        if hint?.move.changes.contains(where: { $0.cell == cell }) == true { parts.append("indicada pela dica") }
        if hint?.evidence.contains(cell) == true || hint?.line == point.row || hint?.line == side + point.column {
            parts.append("destacada pela dica")
        }
        return parts.joined(separator: ", ")
    }
}
