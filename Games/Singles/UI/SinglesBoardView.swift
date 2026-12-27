import SinglesRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Ponteiro, teclado e VoiceOver.
struct SinglesBoardView: View {
    let state: SinglesState
    let analysis: SinglesAnalysis
    let hint: SinglesHint?
    let session: GameSession<SinglesRules>
    let requestHint: () -> Void

    @State private var stroke: Stroke?

    private struct Stroke {
        let start: Int
        let isSecondary: Bool
        /// O que o arrasto deixa nas casas: o círculo ou nada.
        let mark: SinglesMark
        var cells: [Int]
        /// `nil` enquanto o ponteiro está fora do tabuleiro.
        var last: Int?
        var isDrag = false
    }

    var body: some View {
        var painter = SinglesPainter(state: state, analysis: analysis, hint: hint)
        if let stroke, stroke.isDrag { painter.preview = changes(of: stroke) }

        return GridBoard(
            size: state.board.size, label: label, onPointer: point, onKey: key, draw: painter.draw)
            .onChange(of: state) { stroke = nil }
    }

    // MARK: Marcas

    private func cycle(_ cell: Int) {
        let next: SinglesMark = switch state.marks[cell] {
        case .empty: .shaded
        case .shaded: .kept
        case .kept: .empty
        }
        session.play(SinglesMove(next, at: cell))
    }

    private func toggleKept(_ cell: Int) {
        session.play(SinglesMove(state.marks[cell] == .kept ? .empty : .kept, at: cell))
    }

    private func act(_ cell: Int, isSecondary: Bool) {
        if isSecondary { toggleKept(cell) } else { cycle(cell) }
    }

    /// O arrasto não mexe em riscadas.
    private func changes(of stroke: Stroke) -> [SinglesMove.Change] {
        stroke.cells.filter { state.marks[$0] != .shaded && state.marks[$0] != stroke.mark }
            .map { .init(cell: $0, mark: stroke.mark) }
    }

    // MARK: Ponteiro

    private func point(_ event: GridPointerEvent) {
        let cell = event.cell.map(state.board.size.index)
        switch event.phase {
        case .began:
            stroke = nil
            guard session.acceptsInput, let cell else { return }
            stroke = Stroke(
                start: cell, isSecondary: event.button == .secondary, mark: state.marks[cell] == .kept ? .empty : .kept, cells: [cell], last: cell)
        case .moved:
            extend(to: cell)
        case .ended:
            extend(to: cell)
            guard let finished = stroke else { return }
            stroke = nil
            if finished.isDrag {
                let changes = changes(of: finished)
                if !changes.isEmpty { session.play(SinglesMove(changes: changes)) }
            } else if cell == finished.start {
                act(finished.start, isSecondary: finished.isSecondary)
            }
        }
    }

    private func extend(to cell: Int?) {
        guard var next = stroke, cell != next.last else { return }
        if let cell {
            let size = state.board.size
            let steps = next.last.map { size.point($0).path(to: size.point(cell)).map(size.index) } ?? [cell]
            next.cells += steps.filter { !next.cells.contains($0) }
            next.isDrag = true
        }
        next.last = cell
        stroke = next
    }

    // MARK: Teclado

    private func key(_ point: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let cell = state.board.size.index(point)
        let action: () -> Void
        switch press.characters.lowercased() {
        case " ": action = { act(cell, isSecondary: false) }
        case "x": action = { act(cell, isSecondary: true) }
        case "h": action = requestHint
        default: return false
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down { action() }
        return true
    }

    // MARK: VoiceOver

    private func label(_ point: GridPoint) -> String {
        let cell = state.board.size.index(point)
        var parts = ["Linha \(point.row + 1), coluna \(point.column + 1)", "\(state.board.numbers[cell])"]
        switch state.marks[cell] {
        case .empty: break
        case .shaded: parts.append("riscada")
        case .kept: parts.append("marcada para ficar")
        }
        if analysis.touching.contains(cell) { parts.append("encosta em outra riscada") }
        if analysis.clashing.contains(cell) { parts.append("repetida na fileira") }
        if analysis.enclosed.contains(cell) { parts.append("isolada das outras") }
        if hint?.move.changes.contains(where: { $0.cell == cell }) == true { parts.append("indicada pela dica") }
        if hint?.evidence.contains(cell) == true { parts.append("destacada pela dica") }
        return parts.joined(separator: ", ")
    }
}
