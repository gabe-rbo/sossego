import SuiteCore
import SuiteUI
import SwiftUI
import TentsRules

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct TentsPainter {
    let state: TentsState
    let analysis: TentsAnalysis
    var hint: TentsHint?
    /// O que o arrasto em andamento vai mudar.
    var preview: [TentsMove.Change] = []

    private static let meadow = Color(light: 0xD3E6C3, dark: 0x35472F)
    private static let blade = Color(light: 0x9CBF84, dark: 0x567249)
    private static let crown = Color(light: 0x4F8F4A, dark: 0x5FA35A)
    private static let crownShade = Color(light: 0x3D7640, dark: 0x47844A)
    private static let trunk = Color(light: 0x8A5F3C, dark: 0xA97C55)
    private static let canvas = Color(light: 0xE58A3C, dark: 0xF0A057)
    private static let canvasShade = Color(light: 0xC76B22, dark: 0xCF7B34)
    private static let opening = Color(light: 0x6A3710, dark: 0x4A270C)

    /// O tabuleiro e mais uma linha e uma coluna para os números.
    static func grid(of board: TentsBoard) -> GridSize { GridSize(rows: board.size.rows + 1, columns: board.size.columns + 1) }

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let board = state.board, size = board.size
        let side = metrics.cell
        func rect(_ cell: Int) -> CGRect { metrics.rect(size.point(cell)) }
        let bounds = CGRect(x: 0, y: 0, width: side * CGFloat(size.columns), height: side * CGFloat(size.rows))
        let outline = Path(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerRadius: side * 0.2)
        var inner = context
        inner.clip(to: outline)
        inner.fill(Path(bounds), with: .color(Theme.cell))

        var marks = state.marks
        for change in preview { marks[change.cell] = change.mark }
        let hinted = Dictionary(uniqueKeysWithValues: (hint?.move.changes ?? []).map { ($0.cell, $0.mark) })

        // O chão: grama anotada e, com tudo pronto, o campo inteiro.
        for cell in marks.indices where marks[cell] == .grass || board.trees[cell] || analysis.isSolved {
            inner.fill(Path(rect(cell)), with: .color(Self.meadow))
        }
        for cell in analysis.touching.union(analysis.lonely).union(analysis.blocked) {
            inner.fill(Path(rect(cell)), with: .color(Theme.error.opacity(0.3)))
        }
        for cell in hinted.keys { inner.fill(Path(rect(cell)), with: .color(Theme.selection.opacity(0.28))) }

        var lines = Path()
        for column in 1..<size.columns {
            lines.move(to: CGPoint(x: CGFloat(column) * side, y: 0))
            lines.addLine(to: CGPoint(x: CGFloat(column) * side, y: bounds.maxY))
        }
        for row in 1..<size.rows {
            lines.move(to: CGPoint(x: 0, y: CGFloat(row) * side))
            lines.addLine(to: CGPoint(x: bounds.maxX, y: CGFloat(row) * side))
        }
        inner.stroke(lines, with: .color(analysis.isSolved ? Self.blade.opacity(0.5) : Theme.line), lineWidth: 1)

        for cell in marks.indices {
            if board.trees[cell] {
                tree(rect(cell), &inner)
                continue
            }
            // A dica mostra a casa como vai ficar, mais clara.
            var layer = inner
            let mark = hinted[cell].flatMap { $0 == .empty ? nil : $0 } ?? marks[cell]
            if hinted[cell] != nil { layer.opacity = 0.7 }
            switch mark {
            case .empty: break
            case .tent: tent(rect(cell), &layer)
            case .grass: grass(rect(cell), &layer)
            }
        }
        context.stroke(outline, with: .color(Theme.line), lineWidth: 1)

        let thick = max(2, side * 0.06)
        // Barracas erradas também ganham um contorno, para não depender da cor.
        for cell in analysis.touching.union(analysis.lonely).union(analysis.blocked) {
            context.stroke(
                Path(roundedRect: rect(cell).insetBy(dx: thick, dy: thick), cornerRadius: side * 0.14),
                with: .color(Theme.error), lineWidth: max(1.5, side * 0.04))
        }
        for cell in hint?.evidence ?? [] {
            context.stroke(
                Path(roundedRect: rect(cell).insetBy(dx: thick * 0.7, dy: thick * 0.7), cornerRadius: side * 0.18),
                with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: thick, lineCap: .round, dash: [side * 0.1, side * 0.14]))
        }

        for line in 0..<board.lineCount {
            let place = line < size.rows ? GridPoint(line, size.columns) : GridPoint(size.rows, line - size.rows)
            number(line, metrics.center(place), side, &context)
        }
    }

    // MARK: Partes

    private func number(_ line: Int, _ center: CGPoint, _ side: CGFloat, _ context: inout GraphicsContext) {
        let status = analysis.lines[line]
        let color = status.isViolated ? Theme.error : status == .satisfied ? Theme.faintInk : Theme.ink
        // O sublinhado avisa do erro sem depender da cor.
        context.draw(
            Text(verbatim: "\(state.board.clue(ofLine: line))")
                .font(.system(size: side * 0.44, weight: status == .satisfied ? .medium : .semibold, design: .rounded))
                .underline(status.isViolated).foregroundStyle(color),
            at: center)
        if hint?.line == line {
            let radius = side * 0.36
            context.stroke(
                Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: max(2, side * 0.06), lineCap: .round, dash: [side * 0.09, side * 0.13]))
        }
    }

    /// Um ponto na casa, em frações do lado.
    private func at(_ rect: CGRect, _ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y)
    }

    private func tree(_ rect: CGRect, _ context: inout GraphicsContext) {
        let side = rect.width
        func disc(_ x: Double, _ y: Double, _ radius: Double) -> Path {
            let center = at(rect, x, y)
            return Path(ellipseIn: CGRect(
                x: center.x - side * radius, y: center.y - side * radius, width: side * radius * 2, height: side * radius * 2))
        }
        let stem = CGRect(x: rect.minX + side * 0.45, y: rect.minY + side * 0.55, width: side * 0.1, height: side * 0.33)
        context.fill(Path(roundedRect: stem, cornerRadius: side * 0.03), with: .color(Self.trunk))
        for (x, y, radius) in [(0.33, 0.5, 0.17), (0.67, 0.5, 0.17), (0.5, 0.52, 0.16)] {
            context.fill(disc(x, y, radius), with: .color(Self.crownShade))
        }
        for (x, y, radius) in [(0.5, 0.31, 0.2), (0.36, 0.42, 0.17), (0.64, 0.42, 0.17)] {
            context.fill(disc(x, y, radius), with: .color(Self.crown))
        }
    }

    private func tent(_ rect: CGRect, _ context: inout GraphicsContext) {
        func shape(_ points: [(Double, Double)]) -> Path {
            var path = Path()
            path.addLines(points.map { at(rect, $0.0, $0.1) })
            path.closeSubpath()
            return path
        }
        let style = StrokeStyle(lineWidth: rect.width * 0.05, lineJoin: .round)
        let body = shape([(0.5, 0.22), (0.85, 0.78), (0.15, 0.78)])
        context.fill(body, with: .color(Self.canvas))
        context.stroke(body, with: .color(Self.canvas), style: style)
        context.fill(shape([(0.5, 0.22), (0.85, 0.78), (0.6, 0.78)]), with: .color(Self.canvasShade))
        context.fill(shape([(0.5, 0.42), (0.62, 0.8), (0.38, 0.8)]), with: .color(Self.opening))
    }

    private func grass(_ rect: CGRect, _ context: inout GraphicsContext) {
        var path = Path()
        for (x, y) in [(0.36, 0.44), (0.62, 0.68)] {
            for lean in [-0.08, 0, 0.08] {
                path.move(to: at(rect, x, y))
                path.addLine(to: at(rect, x + lean, y - (lean == 0 ? 0.13 : 0.09)))
            }
        }
        context.stroke(
            path, with: .color(Self.blade), style: StrokeStyle(lineWidth: max(1, rect.width * 0.035), lineCap: .round))
    }
}

/// Um acampamento pequeno, quase montado.
struct TentsArtwork: View {
    private static let state = TentsState(
        board: TentsBoard(
            rows: ["..T..", "....T", ".T.T.", "....T", ".T..."], rowClues: [2, 0, 2, 0, 2], columnClues: [1, 1, 2, 0, 2])!,
        marks: Array("xA.xAxxxx.A.A.xxxxx.x...A").compactMap(TentsMark.init))!
    private static let analysis = TentsAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: TentsPainter.grid(of: Self.state.board),
                fitting: CGSize(width: proxy.size.width * 0.96, height: proxy.size.height * 0.96),
                maximumCell: 64)
            let painter = TentsPainter(state: Self.state, analysis: Self.analysis)
            Canvas { context, _ in painter.draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
