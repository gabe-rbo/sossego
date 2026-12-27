import CampoMinadoRules
import SuiteCore
import SuiteUI
import SwiftUI

struct MineBoardView: View {
    let state: MineState
    let hint: MineHint?
    let session: GameSession<CampoMinadoRules>
    let requestHint: () -> Void

    /// A casa apertada, até o botão soltar.
    @State private var pressed: GridPoint?

    var body: some View {
        let painter = MinePainter(state: state, hint: hint, pressed: pressed)
        GridBoard(
            size: GridSize(rows: state.field.rows, columns: state.field.columns),
            maximumCell: 40,
            label: label,
            onPointer: point,
            onKey: key,
            draw: painter.draw)
            .onChange(of: state) { pressed = nil }
    }

    private func index(_ cell: GridPoint) -> Int { cell.row * state.field.columns + cell.column }

    /// Só o soltar age, para dar para desistir arrastando para fora.
    private func point(_ event: GridPointerEvent) {
        guard session.acceptsInput else { return pressed = nil }
        switch event.phase {
        case .began:
            pressed = event.cell
        case .moved:
            if event.cell != pressed { pressed = nil }
        case .ended:
            defer { pressed = nil }
            guard let cell = event.cell, cell == pressed else { return }
            if event.button == .secondary {
                session.play(.flag(index(cell)))
            } else {
                act(index(cell))
            }
        }
    }

    /// Casa fechada abre; número aberto abre as vizinhas, se as bandeiras fecharem a conta.
    private func act(_ i: Int) {
        session.play(state.opened[i] ? .chord(i) : .open(i))
    }

    private func key(_ cell: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let action: () -> Void
        switch press.characters.lowercased() {
        case " ", "\r": action = { act(index(cell)) }
        case "f": action = { session.play(.flag(index(cell))) }
        case "h": action = requestHint
        default: return false
        }
        if press.phase == .down, session.acceptsInput { action() }
        return true
    }

    /// Só o que o jogador vê: nada de minas escondidas.
    private func label(_ cell: GridPoint) -> String {
        let i = index(cell)
        var parts = ["Linha \(cell.row + 1), coluna \(cell.column + 1)"]
        if state.opened[i] {
            parts.append(state.mines[i] ? "mina" : state.number(i) == 0 ? "vazia" : "\(state.number(i))")
        } else {
            parts.append(state.flags[i] ? "com bandeira" : "fechada")
        }
        if hint?.target == i { parts.append("indicada pela dica") }
        return parts.joined(separator: ", ")
    }
}
