import SuiteCore
import SuiteUI
import SwiftUI
import TentsRules

/// Ponteiro, teclado e VoiceOver. A última linha e a última coluna da grade guardam os números.
struct TentsBoardView: View {
    let state: TentsState
    let analysis: TentsAnalysis
    let hint: TentsHint?
    let session: GameSession<TentsRules>
    let requestHint: () -> Void

    @State private var stroke: Stroke?

    private struct Stroke {
        let start: GridPoint
        let isSecondary: Bool
        /// O que o arrasto deixa nas casas: grama ou nada.
        let mark: TentsMark
        var cells: [Int]
        /// `nil` enquanto o ponteiro está fora do tabuleiro.
        var last: GridPoint?
        var isDrag = false
    }

    var body: some View {
        var painter = TentsPainter(state: state, analysis: analysis, hint: hint)
        if let stroke, stroke.isDrag { painter.preview = changes(of: stroke) }

        return GridBoard(
            size: TentsPainter.grid(of: state.board),
            label: label, onPointer: point, onKey: key, draw: painter.draw)
            .onChange(of: state) { stroke = nil }
    }

    // MARK: Marcas

    private func index(_ point: GridPoint) -> Int? { state.board.size.contains(point) ? state.board.size.index(point) : nil }

    private func cycle(_ cell: Int) {
        let next: TentsMark = switch state.marks[cell] {
        case .empty: .tent
        case .tent: .grass
        case .grass: .empty
        }
        session.play(TentsMove(next, at: cell))
    }

    private func toggleGrass(_ cell: Int) {
        session.play(TentsMove(state.marks[cell] == .grass ? .empty : .grass, at: cell))
    }

    /// Põe grama no resto de uma fileira completa.
    private func finish(_ point: GridPoint) {
        let size = state.board.size
        guard (point.row == size.rows) != (point.column == size.columns) else { return }
        let line = point.column == size.columns ? point.row : size.rows + point.column
        guard analysis.lines[line] == .satisfied else { return }
        let cells = state.board.cells(ofLine: line).filter { state.marks[$0] == .empty && !state.board.trees[$0] }
        if !cells.isEmpty { session.play(TentsMove(changes: cells.map { .init(cell: $0, mark: .grass) })) }
    }

    private func act(_ point: GridPoint, isSecondary: Bool) {
        guard let cell = index(point) else { return finish(point) }
        if isSecondary { toggleGrass(cell) } else { cycle(cell) }
    }

    /// O arrasto não mexe em barracas.
    private func changes(of stroke: Stroke) -> [TentsMove.Change] {
        stroke.cells.filter { !state.board.trees[$0] && state.marks[$0] != .tent && state.marks[$0] != stroke.mark }
            .map { .init(cell: $0, mark: stroke.mark) }
    }

    // MARK: Ponteiro

    private func point(_ event: GridPointerEvent) {
        switch event.phase {
        case .began:
            stroke = nil
            guard session.acceptsInput, let point = event.cell else { return }
            let cell = index(point)
            stroke = Stroke(
                start: point, isSecondary: event.button == .secondary,
                mark: cell.map { state.marks[$0] } == .grass ? .empty : .grass, cells: cell.map { [$0] } ?? [], last: point)
        case .moved:
            extend(to: event.cell)
        case .ended:
            extend(to: event.cell)
            guard let finished = stroke else { return }
            stroke = nil
            if finished.isDrag {
                let changes = changes(of: finished)
                if !changes.isEmpty { session.play(TentsMove(changes: changes)) }
            } else if event.cell == finished.start {
                act(finished.start, isSecondary: finished.isSecondary)
            }
        }
    }

    private func extend(to point: GridPoint?) {
        guard var next = stroke, point != next.last else { return }
        if let point {
            for step in next.last?.path(to: point) ?? [point] {
                if let cell = index(step), !next.cells.contains(cell) { next.cells.append(cell) }
            }
            next.isDrag = true
        }
        next.last = point
        stroke = next
    }

    // MARK: Teclado

    private func key(_ point: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let action: () -> Void
        switch press.characters.lowercased() {
        case " ": action = { act(point, isSecondary: false) }
        case "x": action = { act(point, isSecondary: true) }
        case "h": action = requestHint
        default: return false
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down { action() }
        return true
    }

    // MARK: VoiceOver

    private func label(_ point: GridPoint) -> String {
        let board = state.board
        guard let cell = index(point) else {
            guard (point.row == board.size.rows) != (point.column == board.size.columns) else { return "Canto vazio" }
            let isRow = point.column == board.size.columns
            let line = isRow ? point.row : board.size.rows + point.column
            var parts = ["\(isRow ? "Linha \(point.row + 1)" : "Coluna \(point.column + 1)"): \(quantity(board.clue(ofLine: line), "barraca", "barracas"))"]
            switch analysis.lines[line] {
            case .pending: break
            case .satisfied: parts.append("completa")
            case .tooMany: parts.append("com barracas demais")
            case .notEnoughRoom: parts.append("sem espaço para as que faltam")
            }
            if hint?.line == line { parts.append("destacada pela dica") }
            return parts.joined(separator: ", ")
        }
        var parts = ["Linha \(point.row + 1), coluna \(point.column + 1)"]
        if board.trees[cell] {
            parts.append("árvore")
            if analysis.blocked.contains(cell) { parts.append("sem lugar para a barraca") }
        } else {
            switch state.marks[cell] {
            case .empty: parts.append("vazia")
            case .tent: parts.append("barraca")
            case .grass: parts.append("grama")
            }
            if analysis.touching.contains(cell) { parts.append("encosta em outra barraca") }
            if analysis.lonely.contains(cell) { parts.append("sem árvore própria") }
        }
        if hint?.move.changes.contains(where: { $0.cell == cell }) == true { parts.append("indicada pela dica") }
        if hint?.evidence.contains(cell) == true { parts.append("destacada pela dica") }
        return parts.joined(separator: ", ")
    }
}
