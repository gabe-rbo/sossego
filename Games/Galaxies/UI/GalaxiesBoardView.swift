import GalaxiesRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Ponteiro, teclado e VoiceOver. O arrasto em andamento vive aqui e vira uma única jogada.
struct GalaxiesBoardView: View {
    let state: GalaxiesState
    let analysis: GalaxiesAnalysis
    let hint: GalaxiesHint?
    let session: GameSession<GalaxiesRules>
    let requestHint: () -> Void

    @State private var gesture: Gesture?
    /// A última galáxia usada, que recebe os próximos cliques em casas vazias.
    @State private var held: Int?

    private struct Gesture {
        /// `nil` para soltar casas.
        let galaxy: Int?
        let start: GridPoint
        var last: GridPoint
        /// Só as casas que mudam, na ordem em que o ponteiro passou.
        var cells: [GridPoint] = []
        var isDragging = false
    }

    var body: some View {
        var painter = GalaxiesPainter(state: state, analysis: analysis, hint: hint, held: held)
        if let gesture, !gesture.cells.isEmpty {
            painter.preview = (gesture.galaxy, Set(gesture.cells.flatMap { pair($0, in: gesture.galaxy ?? state[$0]) }))
        }
        return GridBoard(size: state.board.size, label: label, onPointer: point, onKey: key, draw: painter.draw)
            .onChange(of: state) { gesture = nil }
            .onChange(of: state.board) { held = nil }
    }

    // MARK: Jogadas

    private func pair(_ cell: GridPoint, in galaxy: Int?) -> [GridPoint] {
        galaxy.map { [cell, state.board.mirror(cell, in: $0)] } ?? [cell]
    }

    private func canRelease(_ cell: GridPoint) -> Bool { state[cell] != nil && !state.isCore(cell) }

    private func release(_ cell: GridPoint) {
        if canRelease(cell) { session.play(GalaxiesMove(nil, cells: [cell])) }
    }

    /// Quem recebe uma casa vazia: a última galáxia usada, se couber, ou a de ponto mais próximo que caiba.
    /// Quem tomaria de outra a casa do lado oposto fica para o fim.
    private func receiver(of cell: GridPoint) -> Int? {
        func rank(_ galaxy: Int) -> (Int, Int, Int) {
            let dot = state.board.dots[galaxy]
            let opposite = state[state.board.mirror(cell, in: galaxy)]
            return (opposite == nil || opposite == galaxy ? 0 : 1, galaxy == held ? 0 : 1,
                    abs(dot.row - 2 * cell.row) + abs(dot.column - 2 * cell.column))
        }
        return state.board.dots.indices.filter { state.canClaim(cell, for: $0) }.min { rank($0) < rank($1) }
    }

    private func claim(_ cell: GridPoint) {
        guard let galaxy = receiver(of: cell) else { return }
        held = galaxy
        session.play(GalaxiesMove(galaxy, cells: [cell]))
    }

    // MARK: Ponteiro

    private func point(_ event: GridPointerEvent) {
        switch event.phase {
        case .began:
            gesture = nil
            guard session.acceptsInput, let cell = event.cell else { return }
            if event.button == .secondary {
                gesture = Gesture(galaxy: nil, start: cell, last: cell)
                add(cell)
            } else if let galaxy = state[cell] ?? receiver(of: cell) {
                held = galaxy
                gesture = Gesture(galaxy: galaxy, start: cell, last: cell)
                add(cell)
            }
        case .moved:
            extend(to: event.cell)
        case .ended:
            extend(to: event.cell)
            guard let finished = gesture else { return }
            gesture = nil
            if !finished.cells.isEmpty {
                // Soltar fora da casa onde começou, sem ter passado por outra, desiste do clique.
                guard finished.isDragging || event.cell == finished.start else { return }
                session.play(GalaxiesMove(finished.galaxy, cells: finished.cells))
            } else if !finished.isDragging, event.cell == finished.start, finished.galaxy != nil {
                release(finished.start)
            }
        }
    }

    private func extend(to cell: GridPoint?) {
        guard let cell, let last = gesture?.last, cell != last else { return }
        gesture?.isDragging = true
        gesture?.last = cell
        for next in last.path(to: cell) { add(next) }
    }

    /// Junta a casa ao gesto se ele muda alguma coisa nela. Casas que a galáxia não pode ter ficam de fora.
    private func add(_ cell: GridPoint) {
        guard let gesture, !gesture.cells.contains(cell) else { return }
        let changes = gesture.galaxy.map { state[cell] != $0 && state.canClaim(cell, for: $0) } ?? canRelease(cell)
        if changes { self.gesture?.cells.append(cell) }
    }

    // MARK: Teclado

    private func key(_ cell: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let action: () -> Void
        if press.key == .delete || press.key == .deleteForward
            || press.characters == "\u{7F}" || press.characters == "\u{8}" {
            action = { release(cell) }
        } else {
            switch press.characters.lowercased() {
            case " ": action = { toggle(cell) }
            case "h": action = requestHint
            default: return false
            }
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down { action() }
        return true
    }

    /// Escolhe a galáxia da casa; se já é a escolhida, solta a casa; se a casa está vazia, dá a ela.
    private func toggle(_ cell: GridPoint) {
        guard session.acceptsInput else { return }
        guard let galaxy = state[cell] else { return claim(cell) }
        if galaxy == held { release(cell) } else { held = galaxy }
    }

    // MARK: VoiceOver

    private func label(_ cell: GridPoint) -> String {
        var parts = ["Linha \(cell.row + 1), coluna \(cell.column + 1)"]
        if let galaxy = state[cell] {
            parts.append("galáxia \(galaxy + 1)")
            if state.isCore(cell) { parts.append("toca o ponto") }
            if galaxy == held { parts.append("escolhida") }
            if analysis.closedGalaxies.contains(galaxy) { parts.append("fechada") }
            if analysis.strandedCells.contains(cell) { parts.append("separada do ponto") }
        } else {
            parts.append("sem galáxia")
        }
        if let hint {
            if hint.move.cells.contains(cell) {
                parts.append(hint.galaxy.map { "a dica dá à galáxia \($0 + 1)" } ?? "a dica solta")
            }
            if hint.absurdity == .orphan(cell) { parts.append("ficaria sem galáxia") }
        }
        return parts.joined(separator: ", ")
    }
}
