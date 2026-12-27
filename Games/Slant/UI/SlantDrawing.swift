import SlantRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca.
///
/// São duas camadas: o fundo cabe no tabuleiro; as diagonais e os números passam um pouco das bordas
/// e pedem um `Canvas` maior, com `margin` de folga de cada lado.
struct SlantPainter {
    let state: SlantState
    let analysis: SlantAnalysis
    var hint: SlantHint?

    /// Cobre o maior desenho fora do tabuleiro, o anel da dica em um canto da borda.
    static func margin(cell: CGFloat) -> CGFloat { (cell * 0.42).rounded(.up) }

    /// Fundo, grade e destaque das casas da dica.
    func drawGround(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let size = state.board.size
        let side = metrics.cell
        let bounds = CGRect(origin: .zero, size: metrics.boardSize)
        context.fill(Path(bounds), with: .color(Theme.cell))

        var lines = Path()
        for column in 1..<size.columns {
            lines.move(to: CGPoint(x: CGFloat(column) * side, y: 0))
            lines.addLine(to: CGPoint(x: CGFloat(column) * side, y: bounds.maxY))
        }
        for row in 1..<size.rows {
            lines.move(to: CGPoint(x: 0, y: CGFloat(row) * side))
            lines.addLine(to: CGPoint(x: bounds.maxX, y: CGFloat(row) * side))
        }
        context.stroke(lines, with: .color(Theme.line), lineWidth: 1)
        context.stroke(Path(bounds.insetBy(dx: 0.5, dy: 0.5)), with: .color(Theme.line), lineWidth: 1)

        if let hint { highlightCells(&context, hint, metrics) }
    }

    /// Diagonais, números e anéis da dica, nesta ordem.
    func drawMarks(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let side = metrics.cell
        for cell in state.board.size.points {
            guard let slope = state[cell] else { continue }
            diagonal(&context, slope, metrics.rect(cell), isInLoop: analysis.loopCells.contains(cell))
        }

        let corners = state.board.corners
        for corner in corners.points {
            guard let clue = state.board.clue(at: corner) else { continue }
            number(&context, clue, analysis.clues[corner], position(of: corner, side), side)
        }

        for corner in hint?.corners ?? [] {
            context.stroke(
                circle(position(of: corner, side), side * 0.35), with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: max(2, side * 0.06), lineCap: .round, dash: [side * 0.12, side * 0.1]))
        }
    }

    /// Onde um canto fica na tela.
    private func position(of corner: GridPoint, _ side: CGFloat) -> CGPoint {
        CGPoint(x: CGFloat(corner.column) * side, y: CGFloat(corner.row) * side)
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private func diagonal(_ context: inout GraphicsContext, _ slope: SlantSlope, _ rect: CGRect, isInLoop: Bool) {
        let side = rect.width
        var path = Path()
        switch slope {
        case .falling:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        case .rising:
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
        context.stroke(
            path, with: .color(isInLoop ? Theme.error : Theme.ink),
            style: StrokeStyle(lineWidth: max(2, side * (isInLoop ? 0.17 : 0.11)), lineCap: .round))
        if isInLoop {
            // O miolo tracejado marca o laço sem depender da cor.
            context.stroke(
                path, with: .color(Theme.cell),
                style: StrokeStyle(lineWidth: max(1, side * 0.05), dash: [side * 0.13, side * 0.11]))
        }
    }

    private func number(
        _ context: inout GraphicsContext, _ clue: Int, _ status: SlantAnalysis.ClueStatus?,
        _ center: CGPoint, _ side: CGFloat
    ) {
        let isViolated = status?.isViolated == true
        let isSatisfied = status == .satisfied
        let fill = isViolated ? Theme.error : Theme.cell
        let rim = isViolated ? Theme.error : isSatisfied ? Theme.line : Theme.ink
        let color = isViolated ? Theme.cell : isSatisfied ? Theme.faintInk : Theme.ink

        let disc = circle(center, side * 0.28)
        context.fill(disc, with: .color(fill))
        context.stroke(disc, with: .color(rim), lineWidth: max(1, side * 0.03))
        context.draw(
            Text(verbatim: "\(clue)").font(.system(size: side * 0.42, weight: .semibold, design: .rounded))
                .foregroundStyle(color),
            at: CGPoint(x: center.x, y: center.y - (isViolated ? side * 0.025 : 0)))
        if isViolated {
            // O sublinhado avisa sem depender da cor.
            let line = CGRect(x: center.x - side * 0.1, y: center.y + side * 0.17,
                              width: side * 0.2, height: max(1.5, side * 0.04))
            context.fill(Path(roundedRect: line, cornerRadius: line.height / 2), with: .color(color))
        }
    }

    /// Borda cheia nas casas da jogada; tracejada nas casas do laço que a justifica.
    private func highlightCells(_ context: inout GraphicsContext, _ hint: SlantHint, _ metrics: GridMetrics) {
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
        for cell in hint.loop {
            context.stroke(
                outline(cell, inset: targets.contains(cell) ? side * 0.14 : 2.5),
                with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: max(2, side * 0.05), lineCap: .round, dash: [side * 0.14, side * 0.12]))
        }
    }
}

/// Um canto de tabuleiro já resolvido.
struct SlantArtwork: View {
    private static let state: SlantState = {
        let board = SlantBoard(rows: ["1.2..", ".2.4.", "0.3.1", ".2.2.", "1...0"])!
        let slopes: [SlantSlope] = [
            .falling, .rising, .falling, .rising,
            .falling, .rising, .rising, .falling,
            .rising, .rising, .falling, .falling,
            .rising, .rising, .rising, .rising,
        ]
        return SlantState(board: board, slopes: slopes)!
    }()
    private static let analysis = SlantAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.board.size,
                fitting: CGSize(width: proxy.size.width * 0.78, height: proxy.size.height * 0.78),
                maximumCell: 64)
            let margin = SlantPainter.margin(cell: metrics.cell)
            let painter = SlantPainter(state: Self.state, analysis: Self.analysis)
            Canvas { context, _ in
                context.translateBy(x: margin, y: margin)
                painter.drawGround(&context, metrics)
                painter.drawMarks(&context, metrics)
            }
            .frame(width: metrics.boardSize.width + margin * 2, height: metrics.boardSize.height + margin * 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
