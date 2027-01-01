import DominosaRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Ponteiro, teclado e VoiceOver.
struct DominosaBoardView: View {
    let state: DominosaState
    let analysis: DominosaAnalysis
    let hint: DominosaHint?
    let session: GameSession<DominosaRules>
    let requestHint: () -> Void

    @State private var stroke: Stroke?
    /// Os números realçados, do mais antigo ao mais novo. Só ajudam a olhar: não fazem parte da partida.
    @State private var marked: [Int] = []
    /// O espaço do `GridBoard`, para saber o lado da casa ao interpretar o ponteiro.
    @State private var boardSpace = CGSize.zero

    /// O mesmo limite do `GridBoard`, para as contas baterem.
    private static let maximumCell = GridMetrics.largestCell

    private struct Stroke {
        let start: CGPoint
        let isSecondary: Bool
        let cell: GridPoint
        /// O lugar entre a primeira casa e a vizinha sob o ponteiro.
        var place: Int?
        /// Depois de sair da primeira casa, o gesto não é mais um clique.
        var isDrag = false
    }

    var body: some View {
        var painter = DominosaPainter(state: state, analysis: analysis, hint: hint, marked: Set(marked))
        if let stroke, let place = stroke.place { painter.preview = changes(at: place, isBlock: stroke.isSecondary) }

        return GridBoard(
            size: state.board.size, maximumCell: Self.maximumCell, label: label, onPointer: point, onKey: key, draw: painter.draw)
            .onGeometryChange(for: CGSize.self, of: \.size) { boardSpace = $0 }
            .onChange(of: state) { stroke = nil }
            .onChange(of: state.board) { marked = [] }
    }

    // MARK: Marcas

    /// Põe ou tira. Um dominó novo toma o lugar dos que ele cobre.
    private func changes(at place: Int, isBlock: Bool) -> [DominosaMove.Change] {
        let wanted: DominosaMark = isBlock ? .blocked : .domino
        if state.marks[place] == wanted { return [.init(place: place, mark: .empty)] }
        let covering = Set(state.board.cells(of: place).compactMap(state.domino(at:)))
        // Ao lado de um dominó, a anotação não diria nada.
        if isBlock { return covering.isEmpty ? [.init(place: place, mark: .blocked)] : [] }
        return covering.sorted().map { .init(place: $0, mark: .empty) } + [.init(place: place, mark: .domino)]
    }

    private func toggle(_ place: Int?, isBlock: Bool) {
        guard let place else { return }
        let changes = changes(at: place, isBlock: isBlock)
        if !changes.isEmpty { session.play(DominosaMove(changes: changes)) }
    }

    private func highlight(_ number: Int) {
        if let index = marked.firstIndex(of: number) { marked.remove(at: index) } else { marked = marked.suffix(1) + [number] }
    }

    // MARK: Ponteiro

    private func point(_ event: GridPointerEvent) {
        let side = GridMetrics(size: state.board.size, fitting: boardSpace, maximumCell: Self.maximumCell).cell
        guard side > 0 else { return }
        switch event.phase {
        case .began:
            stroke = session.acceptsInput
                ? event.cell.map { Stroke(start: event.location, isSecondary: event.button == .secondary, cell: $0) } : nil
        case .moved:
            follow(event)
        case .ended:
            follow(event)
            guard let finished = stroke else { return }
            stroke = nil
            if finished.isDrag {
                toggle(finished.place, isBlock: finished.isSecondary)
            } else if event.cell == finished.cell {
                click(finished, side)
            }
        }
    }

    /// O arrasto junta a primeira casa à vizinha em que o ponteiro está. Voltar ou ir longe desiste.
    private func follow(_ event: GridPointerEvent) {
        guard var next = stroke else { return }
        next.place = GridDirection.allCases.first { next.cell.moved($0) == event.cell }.flatMap { state.board.place(from: next.cell, $0) }
        if event.cell != next.cell { next.isDrag = true }
        stroke = next
    }

    private func click(_ stroke: Stroke, _ side: CGFloat) {
        let x = stroke.start.x / side - CGFloat(stroke.cell.column) - 0.5, y = stroke.start.y / side - CGFloat(stroke.cell.row) - 0.5
        if max(abs(x), abs(y)) < 0.25 {
            highlight(state.board.number(at: stroke.cell))
        } else {
            let direction: GridDirection = abs(x) > abs(y) ? (x > 0 ? .right : .left) : (y > 0 ? .down : .up)
            toggle(state.board.place(from: stroke.cell, direction), isBlock: stroke.isSecondary)
        }
    }

    // MARK: Teclado

    private func key(_ cell: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let isBlock = press.modifiers.contains(.shift), text = press.characters.lowercased()
        func pass(_ direction: GridDirection) { toggle(state.board.place(from: cell, direction), isBlock: isBlock) }
        let action: () -> Void
        switch text {
        case "w": action = { pass(.up) }
        case "a": action = { pass(.left) }
        case "s": action = { pass(.down) }
        case "d": action = { pass(.right) }
        case " ": action = { highlight(state.board.number(at: cell)) }
        case "h": action = requestHint
        default:
            guard let number = Int(text), (0...state.board.highest).contains(number) else { return false }
            action = { highlight(number) }
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down { action() }
        return true
    }

    // MARK: VoiceOver

    private func label(_ cell: GridPoint) -> String {
        let board = state.board, number = board.number(at: cell)
        let sides: [(GridDirection, String)] = [(.up, "acima"), (.right, "à direita"), (.down, "abaixo"), (.left, "à esquerda")]
        var parts = ["Linha \(cell.row + 1), coluna \(cell.column + 1)", "número \(number)"]
        if marked.contains(number) { parts.append("realçado") }
        let hinted = Set(hint?.move.changes.map(\.place) ?? [])
        for (direction, name) in sides {
            guard let place = board.place(from: cell, direction) else { continue }
            switch state.marks[place] {
            case .empty: break
            case .domino:
                parts.append("dominó com o \(board.number(at: cell.moved(direction))) \(name)")
                if analysis.repeated.contains(place) { parts.append("repetido") }
            case .blocked: parts.append("sem dominó \(name)")
            }
            if hinted.contains(place) { parts.append("lugar \(name) indicado pela dica") }
        }
        if hint?.cell == cell { parts.append("destacada pela dica") }
        return parts.joined(separator: ", ")
    }
}
