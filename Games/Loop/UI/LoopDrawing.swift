import LoopRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca.
///
/// `GridMetrics` mede os cantos: o canto (r, c) fica no centro da casa (r, c) da grade de desenho.
struct LoopPainter {
    let state: LoopState
    let analysis: LoopAnalysis
    var hint: LoopHint?
    /// Como os traços do desenho em andamento vão ficar.
    var preview: [LoopMove.Change] = []

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let board = state.board
        let side = metrics.cell
        let bounds = CGRect(origin: .zero, size: metrics.boardSize)
        let corner = side * 0.22
        context.fill(Path(roundedRect: bounds, cornerRadius: corner), with: .color(Theme.cell))
        context.stroke(
            Path(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerRadius: corner),
            with: .color(Theme.line), lineWidth: 1)

        if analysis.isSolved {
            context.fill(loop(metrics), with: .color(Theme.selection.opacity(0.18)))
        }

        // Com o laço pronto, as guias, os pontos e as anotações saem de cena.
        var guides = Path()
        for edge in 0..<board.edgeCount where state.marks[edge] == .empty && !analysis.isSolved {
            add(edge, to: &guides, metrics)
        }
        context.stroke(guides, with: .color(Theme.line.opacity(0.45)), lineWidth: 1)

        // Faixas por baixo das marcas: a da dica e a da prévia.
        var bands = Path()
        for change in (hint?.move.changes ?? []) + preview {
            add(change.edge, to: &bands, metrics)
        }
        context.stroke(
            bands, with: .color(Theme.selection.opacity(0.25)),
            style: StrokeStyle(lineWidth: side * 0.4, lineCap: .round, lineJoin: .round))

        for point in board.corners.points where !analysis.isSolved {
            context.fill(circle(metrics.center(point), max(1.5, side * 0.06)), with: .color(Theme.faintInk))
        }

        // A prévia e a dica mostram o traço como vai ficar. Quando o resultado é vazio, o que será tirado
        // continua à vista dentro da faixa.
        let previewed = Set(preview.map(\.edge))
        let replaced = Set(((hint?.move.changes ?? []) + preview).filter { $0.mark != .empty }.map(\.edge))
        let marks = state.marks.indices.filter { !replaced.contains($0) }
        lines(marks.filter { state.marks[$0] == .line && !analysis.closedEdges.contains($0) },
              color: Theme.ink, &context, metrics)
        let closed = marks.filter { analysis.closedEdges.contains($0) }
        lines(closed, color: Theme.error, &context, metrics)
        // O miolo tracejado marca o laço fechado antes da hora sem depender da cor.
        var core = Path()
        for edge in closed { add(edge, to: &core, metrics) }
        context.stroke(
            core, with: .color(Theme.cell),
            style: StrokeStyle(lineWidth: max(1, side * 0.045), dash: [side * 0.13, side * 0.11]))
        for edge in marks where state.marks[edge] == .blocked && !analysis.isSolved {
            cross(edge, color: Theme.faintInk, &context, metrics)
        }

        for change in preview {
            draw(change, color: Theme.selection.opacity(0.65), &context, metrics)
        }
        for change in hint?.move.changes ?? [] where !previewed.contains(change.edge) {
            draw(change, color: Theme.selection, &context, metrics)
        }

        for point in analysis.crowdedCorners {
            context.fill(circle(metrics.center(point), side * 0.17), with: .color(Theme.error))
        }
        for cell in board.size.points {
            guard let clue = board.clue(at: cell) else { continue }
            number(clue, analysis.clues[cell], center(of: cell, metrics), side, &context)
        }
        if let hint { highlight(hint, &context, metrics) }
    }

    /// O centro de uma casa do quebra-cabeça fica na quina entre quatro casas da grade de desenho.
    private func center(of cell: GridPoint, _ metrics: GridMetrics) -> CGPoint {
        let corner = metrics.center(cell)
        return CGPoint(x: corner.x + metrics.cell / 2, y: corner.y + metrics.cell / 2)
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private func add(_ edge: Int, to path: inout Path, _ metrics: GridMetrics) {
        let (a, b) = state.board.ends(of: edge)
        path.move(to: metrics.center(a))
        path.addLine(to: metrics.center(b))
    }

    private func lines(_ edges: [Int], color: Color, _ context: inout GraphicsContext, _ metrics: GridMetrics) {
        var path = Path()
        for edge in edges { add(edge, to: &path, metrics) }
        context.stroke(
            path, with: .color(color),
            style: StrokeStyle(lineWidth: max(2, metrics.cell * 0.13), lineCap: .round, lineJoin: .round))
    }

    private func cross(_ edge: Int, color: Color, _ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let side = metrics.cell
        let (a, b) = state.board.ends(of: edge)
        let (start, end) = (metrics.center(a), metrics.center(b))
        let middle = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
        let arm = side * 0.09
        var path = Path()
        for direction in [-1.0, 1.0] {
            path.move(to: CGPoint(x: middle.x - arm, y: middle.y - arm * direction))
            path.addLine(to: CGPoint(x: middle.x + arm, y: middle.y + arm * direction))
        }
        context.stroke(
            path, with: .color(color), style: StrokeStyle(lineWidth: max(1, side * 0.04), lineCap: .round))
    }

    private func draw(
        _ change: LoopMove.Change, color: Color, _ context: inout GraphicsContext, _ metrics: GridMetrics
    ) {
        switch change.mark {
        case .empty: break
        case .line: lines([change.edge], color: color, &context, metrics)
        case .blocked: cross(change.edge, color: color, &context, metrics)
        }
    }

    private func number(
        _ clue: Int, _ status: LoopAnalysis.ClueStatus?, _ center: CGPoint, _ side: CGFloat,
        _ context: inout GraphicsContext
    ) {
        let isViolated = status?.isViolated == true
        let color = isViolated ? Theme.error : status == .satisfied ? Theme.faintInk : Theme.ink
        context.draw(
            Text(verbatim: "\(clue)").font(.system(size: side * 0.54, weight: .semibold, design: .rounded))
                .foregroundStyle(color),
            at: CGPoint(x: center.x, y: center.y - (isViolated ? side * 0.04 : 0)))
        if isViolated {
            // O sublinhado avisa sem depender da cor.
            let underline = CGRect(x: center.x - side * 0.14, y: center.y + side * 0.23,
                                   width: side * 0.28, height: max(1.5, side * 0.05))
            context.fill(Path(roundedRect: underline, cornerRadius: underline.height / 2), with: .color(color))
        }
    }

    /// Anéis nos números e cantos que justificam a dica; tracejado sobre o caminho.
    private func highlight(_ hint: LoopHint, _ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let side = metrics.cell
        var path = Path()
        for edge in hint.path { add(edge, to: &path, metrics) }
        context.stroke(
            path, with: .color(Theme.selection),
            style: StrokeStyle(lineWidth: max(1.5, side * 0.07), dash: [side * 0.16, side * 0.12]))

        let rings = hint.cells.map { (center(of: $0, metrics), side * 0.37) }
            + hint.corners.map { (metrics.center($0), side * 0.27) }
        for (center, radius) in rings {
            context.stroke(
                circle(center, radius), with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: max(2, side * 0.06), lineCap: .round, dash: [side * 0.09, side * 0.13]))
        }
    }

    /// O contorno fechado do laço resolvido, seguindo de canto em canto.
    private func loop(_ metrics: GridMetrics) -> Path {
        var neighbors: [GridPoint: [GridPoint]] = [:]
        for (edge, mark) in state.marks.enumerated() where mark == .line {
            let (a, b) = state.board.ends(of: edge)
            neighbors[a, default: []].append(b)
            neighbors[b, default: []].append(a)
        }
        var path = Path()
        guard let start = neighbors.keys.min() else { return path }
        path.move(to: metrics.center(start))
        var (previous, current) = (start, neighbors[start]![0])
        while current != start {
            path.addLine(to: metrics.center(current))
            (previous, current) = (current, neighbors[current]!.first { $0 != previous }!)
        }
        path.closeSubpath()
        return path
    }
}

/// Um laço pequeno já resolvido.
struct LoopArtwork: View {
    private static let state: LoopState = {
        // O laço é o contorno das casas marcadas, e os números saem dele.
        let inside = ["##.##", ".#.#.", ".###.", "##.#.", "#..##"].map { $0.map { $0 == "#" } }
        let shown = ["#.#.#", ".##..", "#.#.#", "..##.", "#.#.#"].map { $0.map { $0 == "#" } }
        let size = GridSize(rows: 5, columns: 5)
        let blank = LoopBoard(size: size, clues: Array(repeating: nil, count: size.count))!
        func isInside(_ cell: GridPoint) -> Bool { size.contains(cell) && inside[cell.row][cell.column] }

        var marks = Array(repeating: LoopMark.empty, count: blank.edgeCount)
        for edge in marks.indices {
            // Um traço é do laço se separa uma casa de dentro de uma de fora.
            let (a, _) = blank.ends(of: edge)
            let other = blank.isHorizontal(edge) ? GridPoint(a.row - 1, a.column) : GridPoint(a.row, a.column - 1)
            if isInside(a) != isInside(other) { marks[edge] = .line }
        }
        let clues = size.points.map { cell in
            shown[cell.row][cell.column] ? blank.edges(around: cell).count { marks[$0] == .line } : nil
        }
        return LoopState(board: LoopBoard(size: size, clues: clues)!, marks: marks)!
    }()
    private static let analysis = LoopAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.board.corners,
                fitting: CGSize(width: proxy.size.width * 0.86, height: proxy.size.height * 0.86),
                maximumCell: 64)
            let painter = LoopPainter(state: Self.state, analysis: Self.analysis)
            Canvas { context, _ in painter.draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
