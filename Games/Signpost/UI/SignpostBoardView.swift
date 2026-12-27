import SignpostRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Ponteiro, teclado e VoiceOver.
struct SignpostBoardView: View {
    let state: SignpostState
    let analysis: SignpostAnalysis
    let hint: SignpostHint?
    let session: GameSession<SignpostRules>
    let requestHint: () -> Void

    /// A casa escolhida, à espera da seguinte.
    @State private var selected: Int?
    @State private var drag: Drag?

    private struct Drag {
        let start: Int
        let isSecondary: Bool
        /// `nil` enquanto o ponteiro está fora do tabuleiro.
        var current: Int?
    }

    var body: some View {
        var painter = SignpostPainter(state: state, analysis: analysis, hint: hint)
        if !analysis.isSolved {
            painter.source = drag.flatMap { $0.isSecondary ? nil : $0.start } ?? selected
            if let drag, !drag.isSecondary, let current = drag.current { painter.preview = link(drag.start, current) }
        }

        return GridBoard(
            size: state.board.size, maximumCell: 80,
            label: label, onPointer: point, onKey: key, draw: painter.draw)
            .onChange(of: state.board) { (selected, drag) = (nil, nil) }
            // A dica usa as mesmas marcas da escolha.
            .onChange(of: hint) { if hint != nil { selected = nil } }
    }

    // MARK: Ligações

    /// Arrastar vale nos dois sentidos: se a seta da primeira casa não chega à segunda, tenta o contrário.
    private func link(_ start: Int, _ end: Int) -> (from: Int, to: Int)? {
        if state.canLink(start, end) { return (start, end) }
        return state.canLink(end, start) ? (end, start) : nil
    }

    private func choose(_ cell: Int) {
        if let source = selected, source != cell, state.canLink(source, cell) {
            session.play(.link(from: source, to: cell))
            // Segue a fila: a casa ligada já espera a próxima.
            selected = state.next[cell] == nil && state.board.arrows[cell] != nil ? cell : nil
        } else {
            // A última casa não leva a lugar nenhum.
            selected = selected == cell || state.board.arrows[cell] == nil ? nil : cell
        }
    }

    private func isolate(_ cell: Int) {
        session.play(.isolate(cell: cell))
        selected = nil
    }

    // MARK: Ponteiro

    private func point(_ event: GridPointerEvent) {
        let cell = event.cell.map(state.board.size.index)
        switch event.phase {
        case .began:
            drag = nil
            guard session.acceptsInput, let cell else { return }
            drag = Drag(start: cell, isSecondary: event.button == .secondary, current: cell)
        case .moved:
            // Só redesenha ao mudar de casa.
            if drag != nil, drag?.current != cell { drag?.current = cell }
        case .ended:
            guard let finished = drag else { return }
            drag = nil
            guard let cell else { return }
            if finished.isSecondary {
                if cell == finished.start { isolate(cell) }
            } else if cell == finished.start {
                choose(cell)
            } else {
                selected = nil
                if let (from, to) = link(finished.start, cell) { session.play(.link(from: from, to: to)) }
            }
        }
    }

    // MARK: Teclado

    private func key(_ point: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let cell = state.board.size.index(point)
        let action: () -> Void
        switch press.key {
        case .escape:
            // Sem casa escolhida, a tecla segue para a janela.
            guard selected != nil else { return false }
            action = { selected = nil }
        case .delete, .deleteForward: action = { isolate(cell) }
        default:
            switch press.characters.lowercased() {
            case " ": action = { choose(cell) }
            case "x", "\u{7F}", "\u{8}": action = { isolate(cell) }
            case "h": action = requestHint
            default: return false
            }
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down, session.acceptsInput { action() }
        return true
    }

    // MARK: VoiceOver

    private func name(_ cell: Int) -> String {
        let point = state.board.size.point(cell)
        return "linha \(point.row + 1), coluna \(point.column + 1)"
    }

    private func label(_ point: GridPoint) -> String {
        let cell = state.board.size.index(point)
        var parts = ["Linha \(point.row + 1), coluna \(point.column + 1)"]
        switch analysis.labels[cell] {
        case .number(let number): parts.append(state.board.numbers[cell] == nil ? "\(number), pela ligação" : "\(number), impresso")
        case .step(let chain, let place): parts.append("trecho \(SignpostPainter.letter(chain)), casa \(place)")
        case .blank: parts.append("sem número")
        }
        if let arrow = state.board.arrows[cell] {
            let directions = [
                "cima", "cima e direita", "direita", "baixo e direita", "baixo", "baixo e esquerda", "esquerda", "cima e esquerda",
            ]
            parts.append("seta para \(directions[arrow.rawValue])")
            parts.append(state.next[cell].map { "ligada a \(name($0))" } ?? "sem destino")
        } else {
            parts.append("última casa")
        }
        if state.previous(of: cell) == nil, state.board.numbers[cell] != 1 { parts.append("falta a anterior") }
        if analysis.conflicts.contains(cell) { parts.append("número em conflito") }
        if selected == cell { parts.append("escolhida") }
        if let selected, state.canLink(selected, cell) { parts.append("pode vir depois da escolhida") }
        if let hint {
            if hint.from == cell { parts.append("a dica sai daqui") }
            if hint.to == cell { parts.append("a dica chega aqui") }
            if hint.rejected.contains(cell) { parts.append("descartada pela dica") }
        }
        return parts.joined(separator: ", ")
    }
}
