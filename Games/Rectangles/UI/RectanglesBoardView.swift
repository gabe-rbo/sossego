import RectanglesRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Ponteiro, teclado e VoiceOver.
struct RectanglesBoardView: View {
    let state: RectanglesState
    let analysis: RectanglesAnalysis
    let hint: RectanglesHint?
    let session: GameSession<RectanglesRules>
    let requestHint: () -> Void

    /// O primeiro canto, à espera do segundo.
    @State private var anchor: GridPoint?
    @State private var drag: Drag?

    private struct Drag: Equatable {
        let start: GridPoint
        let isSecondary: Bool
        /// Fora do tabuleiro, fica na última casa por onde passou.
        var end: GridPoint
    }

    var body: some View {
        var painter = RectanglesPainter(state: state, analysis: analysis, hint: hint)
        if let drag, !drag.isSecondary, drag.start != drag.end {
            painter.preview = RectanglesPiece(from: drag.start, to: drag.end)
        } else {
            painter.anchor = anchor
        }

        return GridBoard(size: state.board.size, label: label, onPointer: point, onKey: key, draw: painter.draw)
            .onChange(of: state) { (anchor, drag) = (nil, nil) }
    }

    // MARK: Retângulos

    private func act(_ cell: GridPoint) {
        if let start = anchor {
            anchor = nil
            // Clicar de novo no mesmo canto desiste.
            if start != cell { session.play(.place(RectanglesPiece(from: start, to: cell))) }
        } else if let piece = state.piece(at: cell) {
            session.play(.remove(piece))
        } else {
            anchor = cell
        }
    }

    private func remove(_ cell: GridPoint) {
        anchor = nil
        if let piece = state.piece(at: cell) { session.play(.remove(piece)) }
    }

    // MARK: Ponteiro

    private func point(_ event: GridPointerEvent) {
        switch event.phase {
        case .began:
            drag = nil
            guard session.acceptsInput, let cell = event.cell else { return }
            drag = Drag(start: cell, isSecondary: event.button == .secondary, end: cell)
        case .moved:
            // Só redesenha ao mudar de casa.
            if let cell = event.cell, drag != nil, drag?.end != cell { drag?.end = cell }
        case .ended:
            guard var finished = drag else { return }
            drag = nil
            if let cell = event.cell { finished.end = cell }
            if finished.isSecondary {
                if finished.start == finished.end { remove(finished.start) }
            } else if finished.start == finished.end {
                act(finished.start)
            } else {
                anchor = nil
                session.play(.place(RectanglesPiece(from: finished.start, to: finished.end)))
            }
        }
    }

    // MARK: Teclado

    private func key(_ cell: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let action: () -> Void
        switch press.key {
        case .escape:
            // Sem canto escolhido, a tecla segue para a janela.
            guard anchor != nil else { return false }
            action = { anchor = nil }
        case .delete, .deleteForward: action = { remove(cell) }
        default:
            switch press.characters.lowercased() {
            case " ": action = { act(cell) }
            case "x", "\u{7F}", "\u{8}": action = { remove(cell) }
            case "h": action = requestHint
            default: return false
            }
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down, session.acceptsInput { action() }
        return true
    }

    // MARK: VoiceOver

    private func label(_ cell: GridPoint) -> String {
        var parts = ["Linha \(cell.row + 1), coluna \(cell.column + 1)"]
        if let number = state.board.number(at: cell) { parts.append("número \(number)") }
        if let index = state.pieces.firstIndex(where: { $0.contains(cell) }) {
            let piece = state.pieces[index]
            parts.append("em um retângulo de \(piece.rows) por \(piece.columns), \(piece.area) casas")
            switch analysis.pieces[index] {
            case .right: break
            case .noNumber: parts.append("sem número")
            case .manyNumbers: parts.append("com números demais")
            case .wrongArea: parts.append("com a área errada")
            }
        } else {
            parts.append("livre")
        }
        if anchor == cell { parts.append("primeiro canto") }
        if let hint {
            if hint.piece.contains(cell) { parts.append("no retângulo da dica") }
            if hint.cell == cell { parts.append("destacada pela dica") }
        }
        return parts.joined(separator: ", ")
    }
}
