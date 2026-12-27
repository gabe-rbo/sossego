import SuiteCore
import SuiteUI
import SwiftUI
import TracksRules

/// Ponteiro, teclado e VoiceOver. O tabuleiro tem uma margem em volta: a entrada à esquerda, a saída em cima, os números à
/// direita e embaixo. Só os números fazem parte da grade, para que o cursor comece na primeira casa e não saia por cima nem
/// pela esquerda.
struct TracksBoardView: View {
    let state: TracksState
    let analysis: TracksAnalysis
    let hint: TracksHint?
    let session: GameSession<TracksRules>
    let requestHint: () -> Void

    @State private var stroke: Stroke?

    private struct Stroke {
        let start: CGPoint
        let isSecondary: Bool
        /// As casas por onde o arrasto passou, na ordem. Vazia se começou na margem.
        var cells: [GridPoint]
        var isDrag = false
    }

    var body: some View {
        var painter = TracksPainter(state: state, analysis: analysis, hint: hint)
        if let stroke, stroke.isDrag { painter.preview = changes(of: stroke) }

        return GeometryReader { proxy in
            let metrics = GridMetrics(size: TracksPainter.grid(of: state.board), fitting: proxy.size, maximumCell: 64)
            let side = metrics.cell
            GridBoard(
                size: GridSize(rows: state.board.size.rows + 1, columns: state.board.size.columns + 1), maximumCell: side,
                label: label, onPointer: { point($0, side) }, onKey: key, draw: { _, _ in },
                overlay: { inner in
                    // O desenho inclui a margem de cima e a da esquerda, que ficam fora da grade.
                    Canvas { context, _ in painter.draw(&context, metrics) }
                        .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                        .frame(width: inner.boardSize.width, height: inner.boardSize.height, alignment: .bottomTrailing)
                        .accessibilityHidden(true)
                })
                .frame(width: side * CGFloat(state.board.size.columns + 1), height: side * CGFloat(state.board.size.rows + 1))
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height, alignment: .bottomTrailing)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: state) { stroke = nil }
    }

    // MARK: Marcas

    private func play(_ changes: [TracksMove.Change]) {
        if !changes.isEmpty { session.play(TracksMove(changes: changes)) }
    }

    /// Põe trilhos e limpa as anotações de casa vazia que eles contrariam.
    private func lay(_ edges: [Int]) -> [TracksMove.Change] {
        let cells = Set(edges.flatMap { [state.board.ends(of: $0).0, state.board.ends(of: $0).1] })
        return edges.map { .init(place: $0, mark: .track) }
            + cells.sorted().map(state.place(ofCell:)).filter { state.marks[$0] == .blocked }.map { .init(place: $0, mark: .empty) }
    }

    private func toggle(_ edge: Int?, isBlock: Bool) {
        guard let edge, !state.isGiven(edge) else { return }
        let wanted: TracksMark = isBlock ? .blocked : .track
        if state.marks[edge] == wanted {
            play([.init(place: edge, mark: .empty)])
        } else if !isBlock {
            play(lay([edge]))
        } else {
            // Em volta de uma casa vazia ou completa, a anotação não diria nada, e o desenho não a mostra.
            let (a, b) = state.board.ends(of: edge)
            if [a, b].allSatisfy({ state.marks[state.place(ofCell: $0)] != .blocked && state.directions(at: $0).count < 2 }) {
                play([.init(place: edge, mark: .blocked)])
            }
        }
    }

    /// A anotação da casa. Onde já há trilho, não há o que anotar.
    private func toggleNote(_ mark: TracksMark, at cell: GridPoint) {
        guard state.directions(at: cell).isEmpty else { return }
        let place = state.place(ofCell: cell)
        play([.init(place: place, mark: state.marks[place] == mark ? .empty : mark)])
    }

    /// Põe × no resto de uma fileira completa.
    private func finish(_ point: GridPoint) {
        guard let line = TracksPainter.line(at: point, on: state.board), analysis.lines[line] == .satisfied else { return }
        let cells = state.board.cells(ofLine: line).map(state.board.size.point)
        play(cells.filter { state.directions(at: $0).isEmpty && state.marks[state.place(ofCell: $0)] == .empty }
            .map { .init(place: state.place(ofCell: $0), mark: .blocked) })
    }

    private func changes(of stroke: Stroke) -> [TracksMove.Change] {
        guard let first = stroke.cells.first else { return [] }
        if stroke.isSecondary {
            let isErasing = state.marks[state.place(ofCell: first)] == .blocked
            return Set(stroke.cells).sorted().filter { state.directions(at: $0).isEmpty }.map(state.place(ofCell:))
                .filter { isErasing ? state.marks[$0] == .blocked : state.marks[$0] != .blocked }
                .map { .init(place: $0, mark: isErasing ? .empty : .blocked) }
        }
        var edges: [Int] = []
        for (a, b) in zip(stroke.cells, stroke.cells.dropFirst()) {
            let edge = GridDirection.allCases.first { a.moved($0) == b }.flatMap { state.board.edge(from: a, $0) }
            if let edge, !edges.contains(edge) { edges.append(edge) }
        }
        // O primeiro trecho decide se o arrasto constrói ou apaga.
        guard let start = edges.first else { return [] }
        if state.marks[start] == .track, !state.isGiven(start) || edges.allSatisfy({ state.marks[$0] == .track }) {
            return edges.filter { state.marks[$0] == .track && !state.isGiven($0) }.map { .init(place: $0, mark: .empty) }
        }
        return lay(edges.filter { state.marks[$0] != .track && !state.isGiven($0) })
    }

    // MARK: Ponteiro

    private func point(_ event: GridPointerEvent, _ side: CGFloat) {
        switch event.phase {
        case .began:
            stroke = nil
            guard session.acceptsInput, let cell = event.cell else { return }
            stroke = Stroke(
                start: event.location, isSecondary: event.button == .secondary, cells: state.board.size.contains(cell) ? [cell] : [])
        case .moved:
            extend(to: event.location, side)
        case .ended:
            extend(to: event.location, side)
            guard let finished = stroke else { return }
            stroke = nil
            if finished.isDrag {
                play(changes(of: finished))
            } else if hypot(event.location.x - finished.start.x, event.location.y - finished.start.y) <= side * 0.5 {
                // Soltar longe sem ter desenhado desiste do clique.
                click(finished, side)
            }
        }
    }

    private func click(_ stroke: Stroke, _ side: CGFloat) {
        guard let cell = stroke.cells.first else {
            return finish(GridPoint(Int(stroke.start.y / side), Int(stroke.start.x / side)))
        }
        let x = stroke.start.x / side - CGFloat(cell.column) - 0.5, y = stroke.start.y / side - CGFloat(cell.row) - 0.5
        if max(abs(x), abs(y)) < 0.25 {
            toggleNote(stroke.isSecondary ? .blocked : .track, at: cell)
        } else {
            let direction: GridDirection = abs(x) > abs(y) ? (x > 0 ? .right : .left) : (y > 0 ? .down : .up)
            toggle(state.board.edge(from: cell, direction), isBlock: stroke.isSecondary)
        }
    }

    private func extend(to location: CGPoint, _ side: CGFloat) {
        guard var next = stroke, let last = next.cells.last else { return }
        let x = location.x / side, y = location.y / side
        let cell = GridPoint(Int(y.rounded(.down)), Int(x.rounded(.down)))
        // A folga nas beiras evita que o arrasto oscile entre duas casas.
        guard state.board.size.contains(cell), cell != last,
              abs(x - CGFloat(cell.column) - 0.5) < 0.4, abs(y - CGFloat(cell.row) - 0.5) < 0.4
        else { return }
        // Se o ponteiro pulou casas, anda pela linha e depois pela coluna.
        for step in last.path(to: GridPoint(last.row, cell.column)) + GridPoint(last.row, cell.column).path(to: cell) {
            // Voltar pelo mesmo caminho desfaz o passo.
            if next.cells.count > 1, next.cells[next.cells.count - 2] == step { next.cells.removeLast() } else { next.cells.append(step) }
        }
        next.isDrag = true
        stroke = next
    }

    // MARK: Teclado

    private func key(_ cell: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let isBlock = press.modifiers.contains(.shift)
        let isInside = state.board.size.contains(cell)
        func pass(_ direction: GridDirection) { toggle(state.board.edge(from: cell, direction), isBlock: isBlock) }
        let action: () -> Void
        switch press.characters.lowercased() {
        case "w": action = { pass(.up) }
        case "a": action = { pass(.left) }
        case "s": action = { pass(.down) }
        case "d": action = { pass(.right) }
        case " ": action = { isInside ? toggleNote(.track, at: cell) : finish(cell) }
        case "x": action = { if isInside { toggleNote(.blocked, at: cell) } }
        case "h": action = requestHint
        default: return false
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down { action() }
        return true
    }

    // MARK: VoiceOver

    private func label(_ cell: GridPoint) -> String {
        let board = state.board
        if let line = TracksPainter.line(at: cell, on: board) {
            var parts = ["\(line < board.size.rows ? "Linha \(line + 1)" : "Coluna \(line - board.size.rows + 1)"): "
                + "\(quantity(board.clue(ofLine: line), "casa com trilho", "casas com trilho"))"]
            switch analysis.lines[line] {
            case .pending: break
            case .satisfied: parts.append("completa")
            case .tooMany: parts.append("com trilhos demais")
            case .notEnoughRoom: parts.append("sem espaço para os que faltam")
            }
            if hint?.line == line { parts.append("destacada pela dica") }
            return parts.joined(separator: ", ")
        }
        guard board.size.contains(cell) else { return "Canto vazio" }

        let sides: [(GridDirection, String)] = [(.up, "acima"), (.right, "à direita"), (.down, "abaixo"), (.left, "à esquerda")]
        let ways = state.directions(at: cell), note = state.marks[state.place(ofCell: cell)]
        var parts = ["Linha \(cell.row + 1), coluna \(cell.column + 1)"]
        if ways.isEmpty {
            parts.append(note == .blocked ? "anotada como vazia" : note == .track ? "anotada com trilho" : "sem trilho")
        } else {
            parts.append("trilho " + sides.filter { ways.contains($0.0) }.map(\.1).joined(separator: " e "))
        }
        if board.givens[board.size.index(cell)] != nil { parts.append("impresso") }
        if cell == board.entry { parts.append("entrada da linha pela esquerda") }
        if cell == board.exit { parts.append("saída da linha por cima") }
        let changes = Dictionary(uniqueKeysWithValues: (hint?.move.changes ?? []).map { ($0.place, $0.mark) })
        for (direction, name) in sides {
            guard let edge = board.edge(from: cell, direction) else { continue }
            if state.marks[edge] == .blocked, !state.isGiven(edge) { parts.append("passagem fechada \(name)") }
            if changes[edge] != nil { parts.append("passagem \(name) indicada pela dica") }
        }
        if analysis.knots.contains(cell) { parts.append("trilhos que não combinam") }
        if analysis.loops.contains(cell) { parts.append("em um círculo fechado") }
        if changes[state.place(ofCell: cell)] != nil { parts.append("indicada pela dica") }
        if hint?.evidence.contains(cell) == true { parts.append("destacada pela dica") }
        return parts.joined(separator: ", ")
    }
}
