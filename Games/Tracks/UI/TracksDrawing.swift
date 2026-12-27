import SuiteCore
import SuiteUI
import SwiftUI
import TracksRules

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct TracksPainter {
    let state: TracksState
    let analysis: TracksAnalysis
    var hint: TracksHint?
    /// O que o arrasto em andamento vai mudar.
    var preview: [TracksMove.Change] = []

    private static let ballast = Color(light: 0xEFE6D8, dark: 0x3A3730)
    private static let printed = Color(light: 0xD9D3C8, dark: 0x4A4943)
    private static let meadow = Color(light: 0xD9EACB, dark: 0x33442E)
    private static let tie = Color(light: 0xA9805A, dark: 0x9A7551)
    private static let rail = Color(light: 0x3F4850, dark: 0xD5DBE0)

    /// O tabuleiro com uma margem de uma casa em volta.
    static func grid(of board: TracksBoard) -> GridSize { GridSize(rows: board.size.rows + 2, columns: board.size.columns + 2) }

    /// A fileira cujo número fica neste lugar da grade: à direita ou embaixo.
    static func line(at point: GridPoint, on board: TracksBoard) -> Int? {
        if point.column == board.size.columns + 1, (1...board.size.rows).contains(point.row) { return point.row - 1 }
        if point.row == board.size.rows + 1, (1...board.size.columns).contains(point.column) { return board.size.rows + point.column - 1 }
        return nil
    }

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let shown = preview.isEmpty ? state : TracksRules.applying(TracksMove(changes: preview), to: state) ?? state
        let board = state.board, size = board.size, side = metrics.cell
        func rect(_ cell: GridPoint) -> CGRect { metrics.rect(GridPoint(cell.row + 1, cell.column + 1)) }
        let bounds = CGRect(x: side, y: side, width: side * CGFloat(size.columns), height: side * CGFloat(size.rows))
        let outline = Path(roundedRect: bounds, cornerRadius: side * 0.16)
        let wrong = analysis.knots.union(analysis.loops)

        // O chão.
        context.fill(outline, with: .color(analysis.isSolved ? Self.meadow : Theme.cell))
        var ground = context
        ground.clip(to: outline)
        for cell in size.points {
            let isPrinted = board.givens[size.index(cell)] != nil
            if isPrinted || !shown.directions(at: cell).isEmpty || shown.marks[shown.place(ofCell: cell)] == .track {
                ground.fill(Path(rect(cell)), with: .color(isPrinted && !analysis.isSolved ? Self.printed : Self.ballast))
            }
            if wrong.contains(cell) { ground.fill(Path(rect(cell)), with: .color(Theme.error.opacity(0.22))) }
        }
        var lines = Path()
        for column in 1..<size.columns {
            lines.move(to: CGPoint(x: bounds.minX + CGFloat(column) * side, y: bounds.minY))
            lines.addLine(to: CGPoint(x: bounds.minX + CGFloat(column) * side, y: bounds.maxY))
        }
        for row in 1..<size.rows {
            lines.move(to: CGPoint(x: bounds.minX, y: bounds.minY + CGFloat(row) * side))
            lines.addLine(to: CGPoint(x: bounds.maxX, y: bounds.minY + CGFloat(row) * side))
        }
        context.stroke(lines, with: .color(Theme.line.opacity(analysis.isSolved ? 0.4 : 1)), lineWidth: 1)
        context.stroke(outline, with: .color(Theme.line), lineWidth: 1)

        // A dica pinta as casas e as passagens antes das marcas.
        let tint = hint?.reason == .mistake ? Theme.error : Theme.selection
        for change in hint?.move.changes ?? [] {
            if change.place < board.edgeCount {
                let (a, b) = board.ends(of: change.place)
                let (from, to) = (rect(a), rect(b))
                let band = CGRect(x: from.midX, y: from.midY, width: to.midX - from.midX, height: to.midY - from.midY)
                    .insetBy(dx: -side * 0.24, dy: -side * 0.24)
                context.fill(Path(roundedRect: band, cornerRadius: side * 0.24), with: .color(tint.opacity(0.32)))
            } else {
                context.fill(Path(rect(size.point(change.place - board.edgeCount))), with: .color(tint.opacity(0.32)))
            }
        }

        // Os trilhos.
        for cell in size.points {
            let ways = shown.directions(at: cell)
            if !ways.isEmpty {
                track(ways, rect(cell), tie: Self.tie, rail: wrong.contains(cell) ? Theme.error : Self.rail, &context)
            } else if !analysis.isSolved {
                note(shown.marks[shown.place(ofCell: cell)], center(rect(cell)), side * 0.13, Theme.faintInk, &context)
            }
        }
        // As passagens fechadas pelo jogador, onde ainda informam alguma coisa.
        for edge in 0..<board.edgeCount where shown.marks[edge] == .blocked && !shown.isGiven(edge) && !analysis.isSolved {
            let (a, b) = board.ends(of: edge)
            if [a, b].allSatisfy({ shown.marks[shown.place(ofCell: $0)] != .blocked && shown.directions(at: $0).count < 2 }) {
                note(.blocked, middle(rect(a), rect(b)), side * 0.07, Theme.faintInk, &context)
            }
        }
        for change in hint?.move.changes ?? [] where change.mark != .empty {
            guard change.place < board.edgeCount else {
                note(change.mark, center(rect(size.point(change.place - board.edgeCount))), side * 0.17, Theme.selection, &context)
                continue
            }
            let (a, b) = board.ends(of: change.place)
            if change.mark == .track {
                let isAcross = a.row == b.row
                track([isAcross ? .right : .down], rect(a), tie: Theme.selection, rail: Theme.selection, &context)
                track([isAcross ? .left : .up], rect(b), tie: Theme.selection, rail: Theme.selection, &context)
            } else {
                note(.blocked, middle(rect(a), rect(b)), side * 0.13, Theme.selection, &context)
            }
        }

        let thick = max(2, side * 0.06)
        // Casas erradas também ganham um contorno, para não depender da cor.
        for cell in wrong {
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

        // A linha continua para fora do tabuleiro e some na margem.
        for (cell, inward, outward) in [
            (board.entry.moved(.left), GridDirection.right, GridDirection.left), (board.exit.moved(.up), .down, .up),
        ] {
            let place = rect(cell)
            let edge = CGPoint(x: outward == .left ? place.minX : place.midX, y: outward == .up ? place.minY : place.midY)
            let start = CGPoint(x: outward == .left ? place.maxX : place.midX, y: outward == .up ? place.maxY : place.midY)
            context.drawLayer { layer in
                track([inward, outward], place, tie: Self.tie, rail: Self.rail, &layer)
                layer.blendMode = .destinationIn
                layer.fill(Path(place.insetBy(dx: -1, dy: -1)), with: .linearGradient(
                    Gradient(colors: [.black, .black.opacity(0)]), startPoint: start, endPoint: edge))
            }
        }

        for line in 0..<board.lineCount {
            let place = line < size.rows ? GridPoint(line + 1, size.columns + 1) : GridPoint(size.rows + 1, line - size.rows + 1)
            number(line, metrics.center(place), side, &context)
        }
    }

    // MARK: Partes

    private func center(_ rect: CGRect) -> CGPoint { CGPoint(x: rect.midX, y: rect.midY) }
    private func middle(_ a: CGRect, _ b: CGRect) -> CGPoint { CGPoint(x: (a.midX + b.midX) / 2, y: (a.midY + b.midY) / 2) }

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

    /// Um ponto para "tem trilho" e um × para "não tem".
    private func note(_ mark: TracksMark, _ center: CGPoint, _ arm: CGFloat, _ color: Color, _ context: inout GraphicsContext) {
        switch mark {
        case .empty: break
        case .track:
            let dot = CGRect(x: center.x - arm * 0.8, y: center.y - arm * 0.8, width: arm * 1.6, height: arm * 1.6)
            context.fill(Path(ellipseIn: dot), with: .color(color))
        case .blocked:
            var path = Path()
            for slope in [-1.0, 1.0] {
                path.move(to: CGPoint(x: center.x - arm, y: center.y - arm * slope))
                path.addLine(to: CGPoint(x: center.x + arm, y: center.y + arm * slope))
            }
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: max(1.2, arm * 0.35), lineCap: .round))
        }
    }

    /// Dois trilhos sobre dormentes: uma curva entre dois lados que formam um canto, ou uma reta de cada lado até o meio.
    private func track(_ ways: Set<GridDirection>, _ rect: CGRect, tie: Color, rail: Color, _ context: inout GraphicsContext) {
        /// Um ponto do trecho: `along` vai de 0 a 1 e `aside` se afasta do eixo, em frações do lado.
        typealias Curve = (_ along: Double, _ aside: Double) -> CGPoint
        let side = rect.width, middle = center(rect)
        func vector(_ direction: GridDirection) -> CGPoint {
            let moved = GridPoint(0, 0).moved(direction)
            return CGPoint(x: Double(moved.column), y: Double(moved.row))
        }
        var curves: [(curve: Curve, ties: [Double])] = []
        if ways.count == 2, let first = ways.first, !ways.contains(first.opposite) {
            let a = vector(first), b = vector(ways.first { $0 != first }!)
            let corner = CGPoint(x: middle.x + (a.x + b.x) * side / 2, y: middle.y + (a.y + b.y) * side / 2)
            curves.append(({ along, aside in
                let angle = along * .pi / 2, radius = side * (0.5 + aside)
                return CGPoint(
                    x: corner.x - (b.x * cos(angle) + a.x * sin(angle)) * radius,
                    y: corner.y - (b.y * cos(angle) + a.y * sin(angle)) * radius)
            }, [1.0 / 6, 0.5, 5.0 / 6]))
        } else {
            for direction in ways {
                let way = vector(direction)
                curves.append(({ along, aside in
                    CGPoint(x: middle.x + (way.x * (1 - along) / 2 - way.y * aside) * side,
                            y: middle.y + (way.y * (1 - along) / 2 + way.x * aside) * side)
                }, [0.25, 0.75]))
            }
        }
        var ties = Path(), rails = Path()
        for (curve, places) in curves {
            for place in places {
                ties.move(to: curve(place, -0.2))
                ties.addLine(to: curve(place, 0.2))
            }
            for aside in [-0.11, 0.11] {
                rails.move(to: curve(0, aside))
                for step in 1...12 { rails.addLine(to: curve(Double(step) / 12, aside)) }
            }
        }
        context.stroke(ties, with: .color(tie), style: StrokeStyle(lineWidth: side * 0.085))
        context.stroke(rails, with: .color(rail), style: StrokeStyle(lineWidth: max(1.2, side * 0.05), lineJoin: .round))
    }
}

/// Uma linha pequena, à qual só falta um trecho.
struct TracksArtwork: View {
    private static let state: TracksState = {
        func board(_ rows: [String]) -> TracksBoard {
            TracksBoard(rows: rows, rowClues: [1, 3, 4, 4, 3], columnClues: [1, 3, 4, 4, 3], entryRow: 3, exitColumn: 3)!
        }
        let full = TracksState(board: board(["...│.", ".┌┐│.", ".││└┐", "─┘│.│", "..└─┘"]))
        let start = TracksState(board: board(["...│.", ".....", "..│..", "─....", "....┘"]))
        let gap = full.board.edge(from: GridPoint(1, 3), .down)
        let laid = (0..<full.board.edgeCount).filter { full.marks[$0] == .track && start.marks[$0] != .track && $0 != gap }
        return TracksRules.applying(TracksMove(changes: laid.map { .init(place: $0, mark: .track) }), to: start)!
    }()
    private static let analysis = TracksAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: TracksPainter.grid(of: Self.state.board),
                fitting: CGSize(width: proxy.size.width * 0.98, height: proxy.size.height * 0.98),
                maximumCell: 64)
            let painter = TracksPainter(state: Self.state, analysis: Self.analysis)
            Canvas { context, _ in painter.draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
