import SinglesRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct SinglesPainter {
    let state: SinglesState
    let analysis: SinglesAnalysis
    var hint: SinglesHint?
    /// O que o arrasto em andamento vai mudar.
    var preview: [SinglesMove.Change] = []

    private static let ground = Color(light: 0xFBFAF6, dark: 0x33373D)
    private static let shade = Color(light: 0x46505A, dark: 0x14171A)
    private static let shadedNumber = Color(light: 0x8E99A3, dark: 0x626B74)
    private static let ring = Color(light: 0x4F9A8E, dark: 0x6FC4B5)

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let size = state.board.size, side = metrics.cell, thick = max(1.5, side * 0.05)
        let hinted = Dictionary(uniqueKeysWithValues: (hint?.move.changes ?? []).map { ($0.cell, $0.mark) })
        let previewed = Dictionary(uniqueKeysWithValues: preview.map { ($0.cell, $0.mark) })
        let tint = hint?.reason == .mistake ? Theme.error : Theme.selection
        func tile(_ cell: Int, _ inset: CGFloat = 0.03) -> Path {
            Path(roundedRect: metrics.rect(size.point(cell)).insetBy(dx: side * inset, dy: side * inset), cornerRadius: side * 0.16)
        }

        for cell in state.marks.indices {
            let center = metrics.center(size.point(cell))
            // A dica mostra a casa como vai ficar; o que ela manda apagar continua à vista.
            let mark = hinted[cell].flatMap { $0 == .empty ? nil : $0 } ?? previewed[cell] ?? state.marks[cell]
            let isWrong = analysis.touching.contains(cell) || analysis.clashing.contains(cell)
            context.fill(tile(cell), with: .color(mark == .shaded ? Self.shade : Self.ground))
            if mark != .shaded {
                if analysis.enclosed.contains(cell) { context.fill(tile(cell), with: .color(Theme.error.opacity(0.2))) }
                context.stroke(tile(cell), with: .color(Theme.line), lineWidth: 1)
            }
            if hinted[cell] != nil {
                if mark != .shaded { context.fill(tile(cell), with: .color(tint.opacity(0.22))) }
                context.stroke(tile(cell, 0.05), with: .color(tint), lineWidth: thick * 1.2)
            }
            if mark == .kept, !analysis.isSolved {
                let radius = side * 0.34
                context.stroke(
                    Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                    with: .color(analysis.clashing.contains(cell) ? Theme.error : Self.ring), lineWidth: max(1.2, side * 0.035))
            }
            let color = mark == .shaded ? Self.shadedNumber : isWrong ? Theme.error : Theme.ink
            context.draw(
                Text(verbatim: "\(state.board.numbers[cell])")
                    .font(.system(size: side * (mark == .shaded ? 0.36 : 0.44), weight: mark == .shaded ? .regular : .semibold, design: .rounded))
                    .foregroundStyle(color),
                at: center)
            // O contorno avisa do erro sem depender da cor: cheio em casas que se contrariam, tracejado em casas isoladas.
            if analysis.enclosed.contains(cell) {
                context.stroke(
                    tile(cell, 0.06), with: .color(Theme.error),
                    style: StrokeStyle(lineWidth: thick * 1.2, lineCap: .round, dash: [side * 0.1, side * 0.14]))
            }
            if isWrong { context.stroke(tile(cell, 0.06), with: .color(Theme.error), lineWidth: thick * 1.2) }
        }
        for cell in hint?.evidence ?? [] where hinted[cell] == nil {
            context.stroke(
                tile(cell, 0.06), with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: thick * 1.2, lineCap: .round, dash: [side * 0.1, side * 0.14]))
        }
    }
}

/// Um tabuleiro pequeno, quase completo.
struct SinglesArtwork: View {
    private static let state = SinglesState(
        board: SinglesBoard(rows: [[4, 3, 1, 3, 2], [5, 1, 5, 2, 3], [3, 5, 3, 3, 1], [3, 4, 5, 1, 2], [3, 3, 2, 3, 4]])!,
        marks: Array("o#oo#oo#oo#oo#...........").compactMap(SinglesMark.init))!
    private static let analysis = SinglesAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.board.size,
                fitting: CGSize(width: proxy.size.width * 0.86, height: proxy.size.height * 0.86),
                maximumCell: 64)
            let painter = SinglesPainter(state: Self.state, analysis: Self.analysis)
            Canvas { context, _ in painter.draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
