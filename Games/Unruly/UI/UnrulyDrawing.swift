import SuiteCore
import SuiteUI
import SwiftUI
import UnrulyRules

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct UnrulyPainter {
    let state: UnrulyState
    let analysis: UnrulyAnalysis
    var hint: UnrulyHint?

    private static let zero = Color(light: 0x1F7F8C, dark: 0x58C4CF)
    private static let one = Color(light: 0xD9702B, dark: 0xF2A05C)
    private static let zeroGround = Color(light: 0xDCEFF1, dark: 0x25434A)
    private static let oneGround = Color(light: 0xFBE6D6, dark: 0x4D3728)
    private static let given = Color(light: 0xDADDE0, dark: 0x3C4148)

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let board = state.board, side = metrics.cell
        let hinted = Dictionary(uniqueKeysWithValues: (hint?.move.changes ?? []).map { ($0.cell, $0.mark) })
        let thick = max(2, side * 0.05)
        func tile(_ cell: Int) -> Path {
            Path(roundedRect: metrics.rect(board.size.point(cell)).insetBy(dx: side * 0.04, dy: side * 0.04), cornerRadius: side * 0.18)
        }

        if let line = hint?.line {
            // A fileira da dica fica sobre uma faixa.
            let cells = board.cells(ofLine: line).map { metrics.rect(board.size.point($0)) }
            context.fill(
                Path(roundedRect: cells[0].union(cells.last!), cornerRadius: side * 0.2), with: .color(Theme.selection.opacity(0.45)))
        }
        for cell in state.marks.indices {
            let ground = switch state.marks[cell] {
            case .empty: Theme.cell
            case .zero: Self.zeroGround
            case .one: Self.oneGround
            }
            let isWrong = analysis.tripled.contains(cell) || analysis.crowded.contains(cell)
            context.fill(tile(cell), with: .color(state.isGiven(cell) && !analysis.isSolved ? Self.given : ground))
            if isWrong { context.fill(tile(cell), with: .color(Theme.error.opacity(0.2))) }
            context.stroke(tile(cell), with: .color(Theme.line), lineWidth: 1)

            let center = metrics.center(board.size.point(cell))
            if let mark = hinted[cell] {
                context.fill(tile(cell), with: .color((hint?.reason == .mistake ? Theme.error : Theme.selection).opacity(0.22)))
                context.stroke(tile(cell), with: .color(hint?.reason == .mistake ? Theme.error : Theme.selection), lineWidth: thick)
                // O que vai ser apagado continua à vista.
                digit(mark == .empty ? state.marks[cell] : mark, center, side, &context)
            } else {
                digit(state.marks[cell], center, side, &context)
            }
            // O sublinhado avisa do erro sem depender da cor.
            if isWrong {
                var path = Path()
                path.move(to: CGPoint(x: center.x - side * 0.2, y: center.y + side * 0.36))
                path.addLine(to: CGPoint(x: center.x + side * 0.2, y: center.y + side * 0.36))
                context.stroke(path, with: .color(Theme.error), style: StrokeStyle(lineWidth: max(1.5, side * 0.05), lineCap: .round))
            }
        }
        for cell in hint?.evidence ?? [] where hinted[cell] == nil {
            context.stroke(
                tile(cell), with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: thick, lineCap: .round, dash: [side * 0.08, side * 0.12]))
        }
    }

    /// O 0 é um anel e o 1 é uma barra: a forma basta para distinguir.
    private func digit(_ mark: UnrulyMark, _ center: CGPoint, _ side: CGFloat, _ context: inout GraphicsContext) {
        let style = StrokeStyle(lineWidth: side * 0.12, lineCap: .round)
        switch mark {
        case .empty: break
        case .zero:
            let ring = CGRect(x: center.x - side * 0.16, y: center.y - side * 0.2, width: side * 0.32, height: side * 0.4)
            context.stroke(Path(roundedRect: ring, cornerRadius: side * 0.16), with: .color(Self.zero), style: style)
        case .one:
            var bar = Path()
            bar.move(to: CGPoint(x: center.x, y: center.y - side * 0.2))
            bar.addLine(to: CGPoint(x: center.x, y: center.y + side * 0.2))
            context.stroke(bar, with: .color(Self.one), style: style)
        }
    }
}

/// Um tabuleiro pequeno, quase completo.
struct UnrulyArtwork: View {
    private static let state = UnrulyState(
        board: UnrulyBoard(rows: ["0..1", "....", ".0..", "1..."])!, marks: Array("0011.1.0001.1100").compactMap(UnrulyMark.init))!
    private static let analysis = UnrulyAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.board.size,
                fitting: CGSize(width: proxy.size.width * 0.84, height: proxy.size.height * 0.84),
                maximumCell: 72)
            let painter = UnrulyPainter(state: Self.state, analysis: Self.analysis)
            Canvas { context, _ in painter.draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
