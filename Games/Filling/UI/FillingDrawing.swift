import FillingRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct FillingPainter {
    let state: FillingState
    let analysis: FillingAnalysis
    var hint: FillingHint?
    var selected: Set<Int> = []
    /// O que o arrasto em andamento vai mudar.
    var preview: [FillingMove.Change] = []

    /// O fundo das regiões completas, um por número. A cor só enfeita: o número e o contorno já dizem tudo.
    private static let tints = [
        Color(light: 0xE9E4DA, dark: 0x45423C), Color(light: 0xD3E6F2, dark: 0x2A4354), Color(light: 0xF8E3C4, dark: 0x54432A),
        Color(light: 0xD5EBD3, dark: 0x2F4A30), Color(light: 0xEBDBF0, dark: 0x463552), Color(light: 0xF7D9D3, dark: 0x54362F),
        Color(light: 0xCDEAE4, dark: 0x26493F), Color(light: 0xF3EBB9, dark: 0x4C4724), Color(light: 0xDCDFF3, dark: 0x373C58),
    ]
    private static let wall = Color(light: 0x5A636B, dark: 0xB4BCC4)

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let size = state.board.size, side = metrics.cell
        func rect(_ cell: Int) -> CGRect { metrics.rect(size.point(cell)) }
        let bounds = CGRect(origin: .zero, size: metrics.boardSize)
        let outline = Path(roundedRect: bounds.insetBy(dx: 1, dy: 1), cornerRadius: side * 0.16)
        let previewed = Dictionary(uniqueKeysWithValues: preview.map { ($0.cell, $0.number) })
        let hinted = Dictionary(uniqueKeysWithValues: (hint?.move.changes ?? []).map { ($0.cell, $0.number) })
        let values = state.values.indices.map { previewed[$0] ?? state.values[$0] }
        let tint = hint?.reason == .mistake ? Theme.error : Theme.selection

        var inner = context
        inner.clip(to: outline)
        inner.fill(Path(bounds), with: .color(Theme.cell))
        for cell in values.indices {
            let path = Path(rect(cell))
            switch analysis.status[cell] {
            case .complete: inner.fill(path, with: .color(Self.tints[state.values[cell] - 1]))
            case .tooBig, .closed: inner.fill(path, with: .color(Theme.error.opacity(0.2)))
            case .growing, nil: break
            }
            if selected.contains(cell) || previewed[cell] != nil { inner.fill(path, with: .color(Theme.selection.opacity(0.28))) }
            if hinted[cell] != nil { inner.fill(path, with: .color(tint.opacity(0.32))) }
        }

        // Linhas finas entre as casas e grossas entre números diferentes.
        var thin = Path(), walls = Path()
        for cell in values.indices {
            let point = size.point(cell), frame = rect(cell)
            func edge(_ next: GridPoint, _ from: CGPoint, _ to: CGPoint) {
                guard size.contains(next) else { return }
                let (a, b) = (values[cell], values[size.index(next)])
                if a != 0, b != 0, a != b {
                    walls.move(to: from)
                    walls.addLine(to: to)
                } else if a == 0 || a != b {
                    thin.move(to: from)
                    thin.addLine(to: to)
                }
            }
            edge(point.moved(.right), CGPoint(x: frame.maxX, y: frame.minY), CGPoint(x: frame.maxX, y: frame.maxY))
            edge(point.moved(.down), CGPoint(x: frame.minX, y: frame.maxY), CGPoint(x: frame.maxX, y: frame.maxY))
        }
        inner.stroke(thin, with: .color(Theme.line), lineWidth: 1)
        inner.stroke(walls, with: .color(Self.wall), style: StrokeStyle(lineWidth: max(1.5, side * 0.045), lineCap: .round))
        context.stroke(outline, with: .color(Self.wall), lineWidth: max(1.5, side * 0.045))

        for cell in values.indices {
            // A dica mostra a casa como vai ficar; o que ela manda apagar continua à vista.
            let number = hinted[cell].flatMap { $0 == 0 ? nil : $0 } ?? values[cell]
            guard number != 0 else { continue }
            let isPrinted = state.board.givens[cell] != 0, isWrong = analysis.status[cell]?.isWrong == true
            let isNew = hinted[cell] != nil || previewed[cell] != nil
            let color = isWrong ? Theme.error : isPrinted || (analysis.isSolved && !isNew) ? Theme.ink : Theme.selection
            // O sublinhado avisa do erro sem depender da cor.
            context.draw(
                Text(verbatim: "\(number)")
                    .font(.system(size: side * 0.5, weight: isPrinted ? .bold : .medium, design: .rounded))
                    .underline(isWrong).foregroundStyle(color),
                at: metrics.center(size.point(cell)))
        }

        let thick = max(2, side * 0.06)
        for cell in hint?.evidence ?? [] {
            context.stroke(
                Path(roundedRect: rect(cell).insetBy(dx: thick, dy: thick), cornerRadius: side * 0.18),
                with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: thick, lineCap: .round, dash: [side * 0.1, side * 0.14]))
        }
        for cell in hint?.closedExits ?? [] {
            let center = metrics.center(size.point(cell)), arm = side * 0.14
            var path = Path()
            for slope in [-1.0, 1.0] {
                path.move(to: CGPoint(x: center.x - arm, y: center.y - arm * slope))
                path.addLine(to: CGPoint(x: center.x + arm, y: center.y + arm * slope))
            }
            context.stroke(path, with: .color(Theme.selection), style: StrokeStyle(lineWidth: thick, lineCap: .round))
        }
    }
}

/// Um tabuleiro pequeno, quase completo.
struct FillingArtwork: View {
    private static let state = FillingState(
        board: FillingBoard(rows: [".35..", ".1..2", "..31.", ".....", "22.2."])!, values: [
            3, 3, 5, 5, 5,
            3, 1, 5, 5, 2,
            4, 0, 3, 1, 2,
            4, 0, 0, 0, 0,
            2, 2, 0, 2, 0,
        ])!
    private static let analysis = FillingAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.board.size,
                fitting: CGSize(width: proxy.size.width * 0.86, height: proxy.size.height * 0.86),
                maximumCell: 64)
            let painter = FillingPainter(state: Self.state, analysis: Self.analysis)
            Canvas { context, _ in painter.draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
