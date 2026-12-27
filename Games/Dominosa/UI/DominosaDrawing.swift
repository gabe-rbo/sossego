import DominosaRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct DominosaPainter {
    let state: DominosaState
    let analysis: DominosaAnalysis
    var hint: DominosaHint?
    /// Os números realçados pelo jogador.
    var marked: Set<Int> = []
    /// O que o arrasto em andamento vai mudar.
    var preview: [DominosaMove.Change] = []

    private static let felt = Color(light: 0xDCE8E0, dark: 0x26332C)
    private static let tile = Color(light: 0xFFFDF6, dark: 0x4A4E54)
    private static let tileEdge = Color(light: 0x8D8778, dark: 0x868C95)
    private static let marker = Color(light: 0xFFD66B, dark: 0x8A6A14)

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let board = state.board, side = metrics.cell
        var marks = state.marks
        for change in preview { marks[change.place] = change.mark }
        func shape(_ place: Int, _ inset: CGFloat) -> CGRect {
            let cells = board.cells(of: place)
            return metrics.rect(cells[0]).union(metrics.rect(cells[1])).insetBy(dx: side * inset, dy: side * inset)
        }
        func middle(_ place: Int) -> CGPoint { CGPoint(x: shape(place, 0).midX, y: shape(place, 0).midY) }

        context.fill(Path(roundedRect: CGRect(origin: .zero, size: metrics.boardSize), cornerRadius: side * 0.2), with: .color(Self.felt))

        // Os dominós.
        for place in marks.indices where marks[place] == .domino {
            let rect = shape(place, 0.05), path = Path(roundedRect: rect, cornerRadius: side * 0.17)
            let isWrong = analysis.repeated.contains(place)
            context.fill(path, with: .color(Self.tile))
            if isWrong { context.fill(path, with: .color(Theme.error.opacity(0.18))) }
            context.stroke(path, with: .color(isWrong ? Theme.error : Self.tileEdge), lineWidth: max(1.2, side * (isWrong ? 0.05 : 0.03)))
            var divider = Path()
            if rect.width > rect.height {
                divider.move(to: CGPoint(x: rect.midX, y: rect.minY + side * 0.14))
                divider.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - side * 0.14))
            } else {
                divider.move(to: CGPoint(x: rect.minX + side * 0.14, y: rect.midY))
                divider.addLine(to: CGPoint(x: rect.maxX - side * 0.14, y: rect.midY))
            }
            context.stroke(divider, with: .color(Self.tileEdge.opacity(0.7)), lineWidth: 1)
        }

        // A dica mostra o lugar como vai ficar.
        let tint = hint?.reason == .mistake ? Theme.error : Theme.selection
        for change in hint?.move.changes ?? [] {
            let path = Path(roundedRect: shape(change.place, 0.05), cornerRadius: side * 0.17)
            context.fill(path, with: .color(tint.opacity(change.mark == .blocked ? 0.14 : 0.28)))
            if change.mark != .blocked { context.stroke(path, with: .color(tint), lineWidth: max(2, side * 0.06)) }
        }

        for cell in board.size.points {
            let number = board.number(at: cell), center = metrics.center(cell)
            if marked.contains(number) { context.fill(circle(center, side * 0.33), with: .color(Self.marker)) }
            let isWrong = state.domino(at: cell).map(analysis.repeated.contains) == true
            // O sublinhado avisa do erro sem depender da cor.
            context.draw(
                Text(verbatim: "\(number)").font(.system(size: side * 0.46, weight: .semibold, design: .rounded))
                    .underline(isWrong).foregroundStyle(isWrong ? Theme.error : Theme.ink),
                at: center)
        }

        for place in marks.indices where marks[place] == .blocked && !analysis.isSolved {
            let cells = board.cells(of: place)
            if cells.allSatisfy({ state.domino(at: $0) == nil }) { cross(middle(place), side * 0.07, Theme.faintInk, &context) }
        }
        for change in hint?.move.changes ?? [] where change.mark == .blocked {
            cross(middle(change.place), side * 0.11, Theme.selection, &context)
        }
        if let cell = hint?.cell {
            context.stroke(
                circle(metrics.center(cell), side * 0.37), with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: max(2, side * 0.06), lineCap: .round, dash: [side * 0.09, side * 0.13]))
        }
    }

    // MARK: Partes

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private func cross(_ center: CGPoint, _ arm: CGFloat, _ color: Color, _ context: inout GraphicsContext) {
        var path = Path()
        for slope in [-1.0, 1.0] {
            path.move(to: CGPoint(x: center.x - arm, y: center.y - arm * slope))
            path.addLine(to: CGPoint(x: center.x + arm, y: center.y + arm * slope))
        }
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: max(1.5, arm * 0.4), lineCap: .round))
    }
}

/// Um jogo de 0 a 3, com algumas peças já achadas.
struct DominosaArtwork: View {
    private static let state: DominosaState = {
        let board = DominosaBoard(rows: ["31211", "02102", "03332", "30012"])!
        let found = [board.place(from: GridPoint(0, 0), .right)!, board.place(from: GridPoint(0, 2), .down)!,
                     board.place(from: GridPoint(1, 0), .down)!, board.place(from: GridPoint(1, 1), .down)!,
                     board.place(from: GridPoint(2, 2), .right)!, board.place(from: GridPoint(2, 4), .down)!]
        return DominosaState(board: board, marks: (0..<board.placeCount).map { found.contains($0) ? .domino : .empty })!
    }()
    private static let analysis = DominosaAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.board.size,
                fitting: CGSize(width: proxy.size.width * 0.86, height: proxy.size.height * 0.86),
                maximumCell: 72)
            let painter = DominosaPainter(state: Self.state, analysis: Self.analysis)
            Canvas { context, _ in painter.draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
