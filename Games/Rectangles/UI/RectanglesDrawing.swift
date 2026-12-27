import RectanglesRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct RectanglesPainter {
    let state: RectanglesState
    let analysis: RectanglesAnalysis
    var hint: RectanglesHint?
    /// O retângulo que o arrasto vai pôr.
    var preview: RectanglesPiece?
    /// O primeiro canto escolhido.
    var anchor: GridPoint?

    /// Vizinhos podem repetir a cor: quem os separa é o contorno.
    private static let papers = [
        Color(light: 0xD5E7CB, dark: 0x3B4D38), Color(light: 0xF1E3BF, dark: 0x514629), Color(light: 0xCFE2EC, dark: 0x30465A),
        Color(light: 0xEED6CC, dark: 0x54403A), Color(light: 0xDDD6EC, dark: 0x433D58), Color(light: 0xCDE6E0, dark: 0x2E4C49),
    ]
    private static let cut = Color(light: 0x55606B, dark: 0xA9B3BD)

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let board = state.board, size = board.size
        let side = metrics.cell
        func rect(_ piece: RectanglesPiece, inset: CGFloat) -> CGRect {
            CGRect(
                x: CGFloat(piece.column) * side, y: CGFloat(piece.row) * side,
                width: CGFloat(piece.columns) * side, height: CGFloat(piece.rows) * side).insetBy(dx: inset, dy: inset)
        }
        let bounds = CGRect(origin: .zero, size: metrics.boardSize)
        let outline = Path(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerRadius: side * 0.16)
        context.fill(outline, with: .color(Theme.cell))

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
        context.stroke(outline, with: .color(Theme.line), lineWidth: 1)

        let corner = side * 0.14, thick = max(1.5, side * 0.05)
        for (piece, status) in zip(state.pieces, analysis.pieces) {
            // Some quem vai sair do caminho do arrasto.
            var layer = context
            if let preview, preview.overlaps(piece) { layer.opacity = 0.35 }
            let shape = Path(roundedRect: rect(piece, inset: side * 0.05), cornerRadius: corner)
            layer.fill(shape, with: .color(Theme.cell))
            if status == .right {
                layer.fill(shape, with: .color(Self.papers[(piece.row * 3 + piece.column * 5 + piece.rows) % Self.papers.count]))
                layer.stroke(shape, with: .color(Self.cut), lineWidth: thick)
            } else {
                // As listras avisam do erro sem depender da cor.
                layer.fill(shape, with: .color(Theme.error.opacity(0.12)))
                var inner = layer
                inner.clip(to: shape)
                inner.stroke(stripes(rect(piece, inset: 0), side * 0.4), with: .color(Theme.error.opacity(0.3)), lineWidth: 1)
                layer.stroke(shape, with: .color(Theme.error), lineWidth: thick)
            }
        }

        if let hint {
            for piece in hint.rejected {
                context.stroke(
                    Path(roundedRect: rect(piece, inset: side * 0.1), cornerRadius: corner), with: .color(Theme.faintInk.opacity(0.7)),
                    style: StrokeStyle(lineWidth: thick, lineCap: .round, dash: [side * 0.12, side * 0.16]))
            }
            let color = hint.reason == .mistake ? Theme.error : Theme.selection
            let shape = Path(roundedRect: rect(hint.piece, inset: side * 0.05), cornerRadius: corner)
            context.fill(shape, with: .color(color.opacity(0.25)))
            context.stroke(shape, with: .color(color), lineWidth: thick * 1.5)
            if let cell = hint.cell {
                context.stroke(
                    Path(ellipseIn: metrics.rect(cell).insetBy(dx: side * 0.12, dy: side * 0.12)), with: .color(color),
                    style: StrokeStyle(lineWidth: thick * 1.2, lineCap: .round, dash: [side * 0.09, side * 0.13]))
            }
        }
        if let anchor {
            let shape = Path(roundedRect: metrics.rect(anchor).insetBy(dx: side * 0.1, dy: side * 0.1), cornerRadius: corner)
            context.fill(shape, with: .color(Theme.selection.opacity(0.35)))
        }
        if let preview {
            let shape = Path(roundedRect: rect(preview, inset: side * 0.05), cornerRadius: corner)
            context.fill(shape, with: .color(Theme.selection.opacity(0.25)))
            context.stroke(shape, with: .color(Theme.selection), lineWidth: thick * 1.5)
        }

        for cell in size.points {
            guard let number = board.number(at: cell) else { continue }
            let status = state.pieces.firstIndex { $0.contains(cell) }.map { analysis.pieces[$0] }
            let isWrong = status == .wrongArea || status == .manyNumbers
            context.draw(
                Text(verbatim: "\(number)")
                    .font(.system(size: side * 0.46, weight: .semibold, design: .rounded))
                    .underline(isWrong).foregroundStyle(isWrong ? Theme.error : status == .right ? Theme.ink.opacity(0.6) : Theme.ink),
                at: metrics.center(cell))
        }
        if let preview { tag(preview.area, above: rect(preview, inset: 0), side, &context) }
    }

    // MARK: Partes

    private func stripes(_ rect: CGRect, _ gap: CGFloat) -> Path {
        var path = Path()
        for offset in stride(from: gap, to: rect.width + rect.height, by: gap) {
            path.move(to: CGPoint(x: rect.minX + offset, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + offset - rect.height, y: rect.maxY))
        }
        return path
    }

    /// Quantas casas o arrasto cobre, em uma etiqueta na borda de cima.
    private func tag(_ area: Int, above rect: CGRect, _ side: CGFloat, _ context: inout GraphicsContext) {
        let text = context.resolve(
            Text(verbatim: "\(area)").font(.system(size: max(12, side * 0.34), weight: .bold, design: .rounded)).foregroundStyle(Theme.cell))
        let measured = text.measure(in: CGSize(width: 200, height: 200))
        let height = measured.height + 2, width = max(height, measured.width + height * 0.6)
        // Não passa do alto do tabuleiro, para não ser cortada.
        let center = CGPoint(x: rect.midX, y: max(height / 2, rect.minY))
        let box = CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
        context.fill(Path(roundedRect: box, cornerRadius: height / 2), with: .color(Theme.selection))
        context.draw(text, at: center)
    }
}

/// Um papel pequeno, quase todo cortado.
struct RectanglesArtwork: View {
    private static let state = RectanglesState(
        board: RectanglesBoard(columns: 5, numbers: [
            0, 6, 0, 0, 4,
            0, 0, 0, 0, 0,
            4, 0, 2, 0, 0,
            0, 0, 0, 6, 0,
            0, 0, 3, 0, 0,
        ])!,
        pieces: [
            RectanglesPiece(row: 0, column: 0, rows: 2, columns: 3), RectanglesPiece(row: 2, column: 0, rows: 2, columns: 2),
            RectanglesPiece(row: 0, column: 3, rows: 2, columns: 2), RectanglesPiece(row: 4, column: 0, rows: 1, columns: 3),
        ])!
    private static let analysis = RectanglesAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.board.size,
                fitting: CGSize(width: proxy.size.width * 0.86, height: proxy.size.height * 0.86),
                maximumCell: 64)
            let painter = RectanglesPainter(state: Self.state, analysis: Self.analysis)
            Canvas { context, _ in painter.draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
