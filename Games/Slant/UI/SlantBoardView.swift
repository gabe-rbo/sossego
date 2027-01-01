import SlantRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Ponteiro, teclado e VoiceOver.
struct SlantBoardView: View {
    let state: SlantState
    let analysis: SlantAnalysis
    let hint: SlantHint?
    let session: GameSession<SlantRules>
    let requestHint: () -> Void

    /// O botão apertado e a casa onde o clique começou.
    @State private var pressed: (button: GridPointerEvent.Button, cell: GridPoint)?

    var body: some View {
        let painter = SlantPainter(state: state, analysis: analysis, hint: hint)

        GeometryReader { proxy in
            let inset = Self.inset(size: state.board.size, in: proxy.size)
            GridBoard(
                size: state.board.size,
                label: label,
                onPointer: point,
                onKey: key,
                draw: painter.drawGround,
                overlay: { metrics in
                    // O Canvas passa das bordas para os círculos de fora aparecerem inteiros. O preenchimento
                    // negativo aumenta o desenho sem mudar o espaço que ele ocupa no `GridBoard`.
                    let margin = SlantPainter.margin(cell: metrics.cell)
                    Canvas { context, _ in
                        context.translateBy(x: margin, y: margin)
                        painter.drawMarks(&context, metrics)
                    }
                    .padding(-margin)
                    .accessibilityHidden(true)
                })
                .padding(inset)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .onChange(of: state) { pressed = nil }
    }

    /// Folga para os círculos das bordas, que crescem com a casa.
    private static func inset(size: GridSize, in available: CGSize) -> CGFloat {
        let overhang: CGFloat = 0.4
        let side = min(
            available.width / (CGFloat(size.columns) + 2 * overhang), available.height / (CGFloat(size.rows) + 2 * overhang))
        return max(18, (min(side, GridMetrics.largestCell) * overhang).rounded(.up))
    }

    // MARK: Ponteiro

    private func point(_ event: GridPointerEvent) {
        switch event.phase {
        case .began:
            pressed = session.acceptsInput ? event.cell.map { (event.button, $0) } : nil
        case .moved:
            break
        case .ended:
            guard let start = pressed else { return }
            pressed = nil
            // Soltar fora da casa onde começou desiste do clique.
            if event.cell == start.cell { cycle(start.cell, backward: start.button == .secondary) }
        }
    }

    /// Vazia, `\`, `/` e vazia de novo; ou o contrário.
    private func cycle(_ cell: GridPoint, backward: Bool = false) {
        let next: SlantSlope? = switch state[cell] {
        case nil: backward ? .rising : .falling
        case .falling: backward ? nil : .rising
        case .rising: backward ? .falling : nil
        }
        session.play(SlantMove(next, at: cell))
    }

    /// Traça a diagonal pedida; se ela já está lá, apaga.
    private func toggle(_ slope: SlantSlope, at cell: GridPoint) {
        session.play(SlantMove(state[cell] == slope ? nil : slope, at: cell))
    }

    // MARK: Teclado

    private func key(_ cell: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control]) else { return false }
        let action: () -> Void
        // Em muitos teclados, `\` e `/` pedem Shift ou Option, por isso vêm antes de recusar o Option.
        switch press.characters {
        case "\\": action = { toggle(.falling, at: cell) }
        case "/": action = { toggle(.rising, at: cell) }
        default:
            guard !press.modifiers.contains(.option) else { return false }
            if press.key == .delete || press.key == .deleteForward
                || press.characters == "\u{7F}" || press.characters == "\u{8}" {
                // Apagar uma casa vazia não é jogada: as regras recusam.
                action = { session.play(SlantMove(nil, at: cell)) }
                break
            }
            switch press.characters.lowercased() {
            case " ": action = { cycle(cell) }
            case "z": action = { toggle(.falling, at: cell) }
            case "x": action = { toggle(.rising, at: cell) }
            case "h": action = requestHint
            default: return false
            }
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down { action() }
        return true
    }

    // MARK: VoiceOver

    private func label(_ cell: GridPoint) -> String {
        var parts = ["Linha \(cell.row + 1), coluna \(cell.column + 1)"]
        switch state[cell] {
        case nil: parts.append("vazia")
        case .falling: parts.append("diagonal descendente")
        case .rising: parts.append("diagonal ascendente")
        }
        if analysis.loopCells.contains(cell) { parts.append("em um laço fechado") }

        let corners = [
            (GridPoint(cell.row, cell.column), "de cima à esquerda"),
            (GridPoint(cell.row, cell.column + 1), "de cima à direita"),
            (GridPoint(cell.row + 1, cell.column), "de baixo à esquerda"),
            (GridPoint(cell.row + 1, cell.column + 1), "de baixo à direita"),
        ]
        for (corner, position) in corners {
            guard let clue = state.board.clue(at: corner) else { continue }
            let status = switch analysis.clues[corner] {
            case .satisfied: "completo"
            case .tooMany: "com diagonais demais"
            case .notEnoughRoom: "sem casas suficientes"
            case .pending, nil: "incompleto"
            }
            var part = "número \(clue) no canto \(position), \(status)"
            if hint?.corners.contains(corner) == true { part += ", destacado pela dica" }
            parts.append(part)
        }

        if hint?.move.changes.contains(where: { $0.cell == cell }) == true { parts.append("indicada pela dica") }
        if hint?.loop.contains(cell) == true { parts.append("no laço destacado pela dica") }
        return parts.joined(separator: ", ")
    }
}
