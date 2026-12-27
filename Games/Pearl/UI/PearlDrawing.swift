import PearlRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca.
struct PearlPainter {
    let state: PearlState
    let analysis: PearlAnalysis
    var hint: PearlHint?
    /// Como os traços do desenho em andamento vão ficar.
    var preview: [PearlMove.Change] = []

    /// O fio dourado se distingue das pérolas pretas e do azul da dica.
    private static let thread = Color(light: 0xB07D2B, dark: 0xE2B765)
    private static let white = Color(light: 0xFFFFFF, dark: 0xF1F2F4)
    private static let black = Color(light: 0x23272D, dark: 0x0C0E11)

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let board = state.board, size = board.size
        let side = metrics.cell
        let bounds = CGRect(origin: .zero, size: metrics.boardSize)
        let frame = Path(roundedRect: bounds.insetBy(dx: 1, dy: 1), cornerRadius: min(10, side * 0.2))
        context.fill(frame, with: .color(Theme.cell))
        if analysis.isSolved { context.fill(loop(metrics), with: .color(Self.thread.opacity(0.18))) }

        var grid = Path()
        for column in 1..<size.columns {
            grid.move(to: CGPoint(x: CGFloat(column) * side, y: 0))
            grid.addLine(to: CGPoint(x: CGFloat(column) * side, y: bounds.height))
        }
        for row in 1..<size.rows {
            grid.move(to: CGPoint(x: 0, y: CGFloat(row) * side))
            grid.addLine(to: CGPoint(x: bounds.width, y: CGFloat(row) * side))
        }
        context.stroke(grid, with: .color(Theme.line), lineWidth: 1)
        context.stroke(frame, with: .color(Theme.ink.opacity(0.55)), lineWidth: 2)

        // Faixas por baixo das marcas: a da dica e a da prévia.
        var bands = Path()
        for change in (hint?.move.changes ?? []) + preview { add(change.edge, to: &bands, metrics) }
        context.stroke(
            bands, with: .color(Theme.selection.opacity(0.25)),
            style: StrokeStyle(lineWidth: side * 0.4, lineCap: .round, lineJoin: .round))

        // A prévia e a dica mostram o traço como vai ficar. Quando o resultado é vazio, o que será tirado
        // continua à vista dentro da faixa.
        let previewed = Set(preview.map(\.edge))
        let replaced = Set(((hint?.move.changes ?? []) + preview).filter { $0.mark != .empty }.map(\.edge))
        let marks = state.marks.indices.filter { !replaced.contains($0) }
        lines(marks.filter { state.marks[$0] == .line && !analysis.closedEdges.contains($0) },
              color: Self.thread, &context, metrics)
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
        for change in preview { draw(change, color: Theme.selection.opacity(0.65), &context, metrics) }
        for change in hint?.move.changes ?? [] where !previewed.contains(change.edge) {
            draw(change, color: Theme.selection, &context, metrics)
        }

        for cell in size.points {
            if let pearl = board.pearl(at: cell) { draw(pearl, analysis.pearls[cell], metrics.center(cell), side, &context) }
        }
        for cell in analysis.crowdedCells {
            context.fill(circle(metrics.center(cell), side * 0.13), with: .color(Theme.error))
        }
        if let hint { highlight(hint, &context, metrics) }
    }

    /// Quando o laço não tem mais como passar por ela, um anel vermelho tracejado avisa.
    private func draw(
        _ pearl: Pearl, _ status: PearlAnalysis.Status?, _ center: CGPoint, _ side: CGFloat,
        _ context: inout GraphicsContext
    ) {
        let radius = side * 0.27
        context.fill(circle(center, radius), with: .color(pearl == .white ? Self.white : Self.black))
        context.stroke(
            circle(center, radius), with: .color(pearl == .white ? Color(light: 0x23272D, dark: 0x8E959E) : Color(light: 0x23272D, dark: 0xAEB4BC)),
            lineWidth: max(1.5, side * 0.05))
        // Um brilho pequeno basta para parecer pérola.
        context.fill(
            circle(CGPoint(x: center.x - radius * 0.35, y: center.y - radius * 0.38), radius * 0.2),
            with: .color(pearl == .white ? Color(light: 0xD5DAE1, dark: 0xCDD2D9) : Color(light: 0x7B838E, dark: 0x5A616B)))
        if status == .violated {
            context.stroke(
                circle(center, side * 0.38), with: .color(Theme.error),
                style: StrokeStyle(lineWidth: max(2, side * 0.06), dash: [side * 0.16, side * 0.1]))
        }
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
        _ change: PearlMove.Change, color: Color, _ context: inout GraphicsContext, _ metrics: GridMetrics
    ) {
        switch change.mark {
        case .empty: break
        case .line: lines([change.edge], color: color, &context, metrics)
        case .blocked: cross(change.edge, color: color, &context, metrics)
        }
    }

    /// Anel na pérola e nas casas que justificam a dica; tracejado sobre o caminho.
    private func highlight(_ hint: PearlHint, _ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let side = metrics.cell
        var path = Path()
        for edge in hint.path { add(edge, to: &path, metrics) }
        context.stroke(
            path, with: .color(Theme.selection),
            style: StrokeStyle(lineWidth: max(1.5, side * 0.07), dash: [side * 0.16, side * 0.12]))
        for cell in hint.cells + [hint.pearl].compactMap(\.self) {
            context.stroke(
                circle(metrics.center(cell), side * 0.38), with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: max(2, side * 0.06), lineCap: .round, dash: [side * 0.09, side * 0.13]))
        }
    }

    /// O contorno fechado do laço resolvido, seguindo de casa em casa.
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

/// Um colar pequeno já pronto.
struct PearlArtwork: View {
    private static let state: PearlState = {
        // O fio é o contorno destes espaços entre as casas, e as pérolas saem dele.
        let inside = ["##..", ".###", ".#.#", "##.."].map { $0.map { $0 == "#" } }
        let size = GridSize(rows: 5, columns: 5)
        let blank = PearlBoard(size: size, pearls: Array(repeating: nil, count: size.count))!
        func isInside(_ row: Int, _ column: Int) -> Bool {
            (0..<4).contains(row) && (0..<4).contains(column) && inside[row][column]
        }
        let marks = (0..<blank.edgeCount).map { edge -> PearlMark in
            let (a, b) = blank.ends(of: edge)
            let other = a.row == b.row ? isInside(a.row - 1, a.column) : isInside(a.row, a.column - 1)
            return isInside(a.row, a.column) != other ? .line : .empty
        }
        func board(_ pearls: [GridPoint: Pearl]) -> PearlState {
            PearlState(board: PearlBoard(size: size, pearls: size.points.map { pearls[$0] })!, marks: marks)!
        }
        var pearls: [GridPoint: Pearl] = [:]
        for cell in size.points {
            pearls[cell] = Pearl.allCases.first { PearlAnalysis(of: board([cell: $0])).pearls[cell] == .satisfied }
        }
        return board(pearls)
    }()
    private static let analysis = PearlAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.board.size,
                fitting: CGSize(width: proxy.size.width * 0.86, height: proxy.size.height * 0.86),
                maximumCell: 64)
            let painter = PearlPainter(state: Self.state, analysis: Self.analysis)
            Canvas { context, _ in painter.draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
