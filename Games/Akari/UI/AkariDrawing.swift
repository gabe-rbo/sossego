import AkariRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct AkariPainter {
    let state: AkariState
    let analysis: AkariAnalysis
    /// Casas que o arrasto em andamento vai marcar com ×.
    var preview: [GridPoint] = []
    var hint: AkariHint?

    private static let lampFill = Color(light: 0xFFFDF5, dark: 0xFFF3C9)
    private static let lampRim = Color(light: 0xD99A1E, dark: 0xF2C45A)

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let board = state.board
        let side = metrics.cell
        let bounds = CGRect(origin: .zero, size: metrics.boardSize)
        let corner = side * 0.22
        var inner = context
        inner.clip(to: Path(roundedRect: bounds, cornerRadius: corner))

        inner.fill(Path(bounds), with: .color(Theme.cell))
        for cell in analysis.lit {
            inner.fill(Path(metrics.rect(cell)), with: .color(Theme.glow))
        }
        for cell in state.lamps { halo(&inner, metrics.center(cell), side) }

        var lines = Path()
        for column in 1..<board.size.columns {
            lines.move(to: CGPoint(x: CGFloat(column) * side, y: 0))
            lines.addLine(to: CGPoint(x: CGFloat(column) * side, y: bounds.maxY))
        }
        for row in 1..<board.size.rows {
            lines.move(to: CGPoint(x: 0, y: CGFloat(row) * side))
            lines.addLine(to: CGPoint(x: bounds.maxX, y: CGFloat(row) * side))
        }
        inner.stroke(lines, with: .color(Theme.line), lineWidth: 1)

        for cell in board.size.points {
            let center = metrics.center(cell)
            if case .black(let clue) = board[cell] {
                inner.fill(Path(metrics.rect(cell)), with: .color(Theme.block))
                if let clue { number(&inner, clue, analysis.clues[cell], center, side) }
            } else if state[cell] == .lamp {
                lamp(&inner, center, side, isConflicting: analysis.conflictingLamps.contains(cell))
            } else if state[cell] == .cross || preview.contains(cell) {
                cross(&inner, center, side)
            }
        }

        if let hint { highlight(&inner, hint, metrics) }
        context.stroke(
            Path(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerRadius: corner),
            with: .color(Theme.line), lineWidth: 1)
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private func halo(_ context: inout GraphicsContext, _ center: CGPoint, _ side: CGFloat) {
        let radius = side * 0.5
        context.fill(circle(center, radius), with: .radialGradient(
            Gradient(colors: [Self.lampRim.opacity(0.55), Self.lampRim.opacity(0)]),
            center: center, startRadius: side * 0.2, endRadius: radius))
    }

    private func lamp(_ context: inout GraphicsContext, _ center: CGPoint, _ side: CGFloat, isConflicting: Bool) {
        let disc = circle(center, side * 0.27)
        context.fill(disc, with: .color(isConflicting ? Theme.error : Self.lampFill))
        context.stroke(disc, with: .color(isConflicting ? Theme.error : Self.lampRim), lineWidth: max(1, side * 0.045))
        if isConflicting {
            // O ponto de exclamação avisa sem depender da cor.
            context.draw(
                Text(verbatim: "!").font(.system(size: side * 0.36, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.cell),
                at: center)
        }
    }

    private func cross(_ context: inout GraphicsContext, _ center: CGPoint, _ side: CGFloat) {
        let arm = side * 0.1
        var path = Path()
        for direction in [-1.0, 1.0] {
            path.move(to: CGPoint(x: center.x - arm, y: center.y - arm * direction))
            path.addLine(to: CGPoint(x: center.x + arm, y: center.y + arm * direction))
        }
        context.stroke(
            path, with: .color(Theme.ink.opacity(0.4)),
            style: StrokeStyle(lineWidth: max(1, side * 0.035), lineCap: .round))
    }

    private func number(
        _ context: inout GraphicsContext, _ clue: Int, _ status: AkariAnalysis.ClueStatus?,
        _ center: CGPoint, _ side: CGFloat
    ) {
        let isViolated = status?.isViolated == true
        let color = isViolated ? Theme.cell : Theme.onBlock.opacity(status == .satisfied ? 0.42 : 1)
        if isViolated {
            context.fill(circle(center, side * 0.38), with: .color(Theme.error))
        }
        context.draw(
            Text(verbatim: "\(clue)").font(.system(size: side * 0.48, weight: .semibold, design: .rounded))
                .foregroundStyle(color),
            at: center)
        if isViolated {
            let line = CGRect(x: center.x - side * 0.13, y: center.y + side * 0.23,
                              width: side * 0.26, height: max(1.5, side * 0.045))
            context.fill(Path(roundedRect: line, cornerRadius: line.height / 2), with: .color(color))
        }
    }

    /// Borda cheia nas casas da jogada; tracejada na casa que a justifica.
    private func highlight(_ context: inout GraphicsContext, _ hint: AkariHint, _ metrics: GridMetrics) {
        let side = metrics.cell
        func outline(_ cell: GridPoint, inset: CGFloat) -> Path {
            Path(roundedRect: metrics.rect(cell).insetBy(dx: inset, dy: inset), cornerRadius: side * 0.16)
        }
        let targets = hint.move.changes.map(\.cell)
        for cell in targets {
            let path = outline(cell, inset: 2.5)
            context.fill(path, with: .color(Theme.selection.opacity(0.22)))
            context.stroke(path, with: .color(Theme.selection), lineWidth: 2)
        }
        if let evidence = hint.evidence {
            context.stroke(
                outline(evidence, inset: targets.contains(evidence) ? side * 0.14 : 2.5),
                with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: max(2, side * 0.06), lineCap: .round, dash: [side * 0.14, side * 0.12]))
        }
    }
}

/// Um canto de tabuleiro já resolvido.
struct AkariArtwork: View {
    private static let state = AkariState(
        board: AkariBoard(rows: ["...1", ".2..", "....", "...0"])!,
        lamps: [GridPoint(0, 1), GridPoint(1, 0), GridPoint(1, 3), GridPoint(2, 2), GridPoint(3, 1)])

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.board.size,
                fitting: CGSize(width: proxy.size.width * 0.82, height: proxy.size.height * 0.82),
                maximumCell: 64)
            let painter = AkariPainter(state: Self.state, analysis: AkariAnalysis(of: Self.state))
            Canvas { context, _ in painter.draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
