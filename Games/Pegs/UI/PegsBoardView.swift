import PegsRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Ponteiro, teclado e VoiceOver. Dá para arrastar um pino ou escolhê-lo e depois escolher o furo.
struct PegsBoardView: View {
    let state: PegsState
    let hint: PegsHint?
    let session: GameSession<PegsRules>
    let requestHint: () -> Void

    @State private var selected: Int?
    @State private var drag: Drag?

    private struct Drag {
        let hole: Int
        /// Já estava escolhido antes de apertar: soltar no mesmo lugar o larga.
        let wasSelected: Bool
        /// `nil` até o ponteiro sair da casa.
        var location: CGPoint?
    }

    private var board: PegsBoard { state.board }

    var body: some View {
        let painter = PegsPainter(state: state, hint: hint, selected: selected, carried: drag?.location)
        GridBoard(size: board.size, maximumCell: 72, cursorStart: middle, label: label, onPointer: point, onKey: key, draw: painter.draw)
            // Dois tabuleiros sorteados podem ter o mesmo tamanho e formas diferentes: o cursor recomeça em um furo.
            .id(board.holes)
            .onChange(of: state) {
                drag = nil
                if let selected, !state.hasPeg(selected) { self.selected = nil }
            }
            .onChange(of: board) { selected = nil }
    }

    /// O furo mais perto do centro.
    private var middle: GridPoint {
        func distance(_ point: GridPoint) -> Int {
            let (down, right) = (2 * point.row + 1 - board.size.rows, 2 * point.column + 1 - board.size.columns)
            return down * down + right * right
        }
        return board.holes.indices.map(board.point).min { distance($0) < distance($1) }!
    }

    // MARK: Jogadas

    private func canJump(from: Int, to: Int) -> Bool { board.jump(from: from, to: to)?.isLegal(state.pegs) == true }

    /// O pino continua escolhido se ainda puder saltar, para emendar vários saltos.
    private func jump(from: Int, to: Int) {
        guard let next = PegsRules.applying(.jump(from: from, to: to), to: state), session.acceptsInput else { return }
        selected = next.legalJumps.contains { $0.from == to } ? to : nil
        session.play(.jump(from: from, to: to))
    }

    private func choose(_ hole: Int) {
        guard session.acceptsInput else { return }
        if let selected, canJump(from: selected, to: hole) { return jump(from: selected, to: hole) }
        selected = state.hasPeg(hole) && selected != hole ? hole : nil
    }

    private func point(_ event: GridPointerEvent) {
        let hole = event.cell.flatMap(board.hole)
        switch event.phase {
        case .began:
            drag = nil
            guard session.acceptsInput, let hole else { return selected = nil }
            if state.hasPeg(hole) {
                drag = Drag(hole: hole, wasSelected: selected == hole)
                selected = hole
            } else {
                choose(hole)
            }
        case .moved:
            guard let current = drag, current.location != nil || hole != current.hole else { return }
            drag?.location = event.location
        case .ended:
            guard let current = drag else { return }
            drag = nil
            if let hole, canJump(from: current.hole, to: hole) {
                jump(from: current.hole, to: hole)
            } else if current.location != nil || current.wasSelected {
                selected = nil
            }
        }
    }

    // MARK: Teclado

    private func key(_ point: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let action: () -> Void
        switch press.characters.lowercased() {
        case " ": action = { if let hole = board.hole(at: point) { choose(hole) } else { selected = nil } }
        case "\u{1B}": action = {
            selected = nil
            drag = nil
        }
        case "h": action = requestHint
        default: return false
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down { action() }
        return true
    }

    // MARK: VoiceOver

    private func label(_ point: GridPoint) -> String {
        let place = "Linha \(point.row + 1), coluna \(point.column + 1)"
        guard let hole = board.hole(at: point) else { return "\(place), sem furo" }
        var parts = [place, state.hasPeg(hole) ? "pino" : "furo vazio"]
        if let selected {
            if selected == hole { parts.append("escolhido") } else if canJump(from: selected, to: hole) { parts.append("o pino escolhido pode saltar para cá") }
        } else if state.legalJumps.contains(where: { $0.from == hole }) {
            parts.append("pode saltar")
        }
        if case .jump(let from, let to) = hint?.move {
            if from == hole { parts.append("a dica é saltar com este") } else if to == hole { parts.append("a dica é saltar para cá") }
        }
        return parts.joined(separator: ", ")
    }
}
