import BridgesRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca.
struct BridgesPainter {
    let state: BridgesState
    let analysis: BridgesAnalysis
    var hint: BridgesHint?
    /// Como a ligação do arrasto em andamento vai ficar.
    var preview: BridgesMove.Change?

    private static let doneFill = Color(light: 0xDCE5E0, dark: 0x40494A)
    private static let doneInk = Color(light: 0x6F7983, dark: 0x99A3AD)

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let side = metrics.cell
        let bounds = CGRect(origin: .zero, size: metrics.boardSize)
        let corner = side * 0.22
        context.fill(Path(roundedRect: bounds, cornerRadius: corner), with: .color(Theme.cell))
        context.stroke(
            Path(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerRadius: corner),
            with: .color(Theme.line), lineWidth: 1)

        // Os pontinhos da água somem debaixo das pontes.
        let covered = Set(zip(state.board.links, state.marks).flatMap { $1.bridges > 0 ? $0.water : [] })
        for cell in state.board.size.points where state.board.count(at: cell) == nil && !covered.contains(cell) {
            context.fill(circle(metrics.center(cell), max(1, side * 0.035)), with: .color(Theme.line))
        }

        // Faixas por baixo de tudo: a da dica e a da prévia.
        for link in (hint?.move.changes.map(\.link) ?? []) + (preview.map { [$0.link] } ?? []) {
            context.stroke(
                line(link, metrics), with: .color(Theme.selection.opacity(0.25)),
                style: StrokeStyle(lineWidth: side * 0.5, lineCap: .round))
        }

        // A prévia e a dica mostram a ligação como vai ficar, sem misturar com o que está lá.
        // Quando o resultado é vazio, o que será tirado continua à vista dentro da faixa.
        let replaced = Set((hint?.move.changes ?? []).filter { $0.mark != .empty }.map(\.link))
        for (link, mark) in state.marks.enumerated() where link != preview?.link && !replaced.contains(link) {
            draw(mark, on: link, color: Theme.ink, cross: Theme.faintInk, &context, metrics)
        }
        if let preview {
            let color = Theme.selection.opacity(0.65)
            draw(preview.mark, on: preview.link, color: color, cross: color, &context, metrics)
        }

        if let hint {
            for link in hint.limited {
                // Ao lado da ponte que talvez já esteja lá, onde iria a segunda.
                context.stroke(
                    line(link, metrics, offset: side * 0.17), with: .color(Theme.selection),
                    style: StrokeStyle(lineWidth: max(1.5, side * 0.06), dash: [side * 0.13, side * 0.1]))
            }
            for change in hint.move.changes where change.link != preview?.link {
                draw(change.mark, on: change.link, color: Theme.selection, cross: Theme.selection, &context, metrics)
            }
        }

        for island in state.board.islands { draw(island, &context, metrics) }
    }

    /// De centro a centro: os discos cobrem as pontas.
    private func line(_ link: Int, _ metrics: GridMetrics, offset: CGFloat = 0) -> Path {
        let link = state.board.links[link]
        let shift = link.isHorizontal ? CGSize(width: 0, height: offset) : CGSize(width: offset, height: 0)
        let (start, end) = (metrics.center(link.start), metrics.center(link.end))
        var path = Path()
        path.move(to: CGPoint(x: start.x + shift.width, y: start.y + shift.height))
        path.addLine(to: CGPoint(x: end.x + shift.width, y: end.y + shift.height))
        return path
    }

    private func draw(
        _ mark: BridgesMark, on link: Int, color: Color, cross: Color,
        _ context: inout GraphicsContext, _ metrics: GridMetrics
    ) {
        let side = metrics.cell
        switch mark {
        case .empty:
            break
        case .single:
            context.stroke(line(link, metrics), with: .color(color), lineWidth: max(1.5, side * 0.09))
        case .double:
            for offset in [-side * 0.11, side * 0.11] {
                context.stroke(
                    line(link, metrics, offset: offset), with: .color(color), lineWidth: max(1.5, side * 0.08))
            }
        case .blocked:
            // No meio do vão; entre ilhas vizinhas, isso é a divisa das casas.
            let ends = state.board.links[link]
            let (start, end) = (metrics.center(ends.start), metrics.center(ends.end))
            let middle = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
            let arm = side * 0.085
            var path = Path()
            for direction in [-1.0, 1.0] {
                path.move(to: CGPoint(x: middle.x - arm, y: middle.y - arm * direction))
                path.addLine(to: CGPoint(x: middle.x + arm, y: middle.y + arm * direction))
            }
            context.stroke(
                path, with: .color(cross), style: StrokeStyle(lineWidth: max(1.2, side * 0.045), lineCap: .round))
        }
    }

    private func draw(_ island: GridPoint, _ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let side = metrics.cell
        let center = metrics.center(island)
        let status = analysis.islands[island]
        let isViolated = status?.isViolated == true
        let isSatisfied = status == .satisfied

        let disc = circle(center, side * 0.39)
        context.fill(disc, with: .color(isViolated ? Theme.error : isSatisfied ? Self.doneFill : Theme.cell))
        context.stroke(
            disc, with: .color(isViolated ? Theme.error : isSatisfied ? Self.doneInk : Theme.ink),
            lineWidth: max(1, side * (isSatisfied ? 0.025 : 0.055)))

        let color = isViolated ? Theme.cell : isSatisfied ? Self.doneInk : Theme.ink
        context.draw(
            Text(verbatim: "\(state.board.count(at: island) ?? 0)")
                .font(.system(size: side * 0.5, weight: .semibold, design: .rounded))
                .foregroundStyle(color),
            at: CGPoint(x: center.x, y: center.y - (isViolated ? side * 0.035 : 0)))
        if isViolated {
            // O sublinhado avisa sem depender da cor.
            let underline = CGRect(x: center.x - side * 0.13, y: center.y + side * 0.22,
                                   width: side * 0.26, height: max(1.5, side * 0.045))
            context.fill(Path(roundedRect: underline, cornerRadius: underline.height / 2), with: .color(color))
        }

        // Os anéis ficam dentro da casa, para não serem cortados na borda.
        if analysis.isolated.contains(island) {
            context.stroke(
                circle(center, side * 0.455), with: .color(Theme.error),
                style: StrokeStyle(lineWidth: max(1.5, side * 0.055), dash: [side * 0.13, side * 0.1]))
        }
        if hint?.islands.contains(island) == true {
            context.stroke(
                circle(center, side * 0.465), with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: max(2, side * 0.065), lineCap: .round, dash: [side * 0.1, side * 0.14]))
        }
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}

/// Um arquipélago pequeno já resolvido.
struct BridgesArtwork: View {
    private static let state: BridgesState = {
        let board = BridgesBoard(rows: ["3...4", ".....", "4.3.3", ".....", "3.4.2"])!
        let bridges: [(GridPoint, GridDirection, BridgesMark)] = [
            (GridPoint(0, 0), .right, .double), (GridPoint(0, 0), .down, .single),
            (GridPoint(0, 4), .down, .double), (GridPoint(2, 0), .right, .single),
            (GridPoint(2, 0), .down, .double), (GridPoint(2, 2), .down, .double),
            (GridPoint(2, 4), .down, .single), (GridPoint(4, 0), .right, .single),
            (GridPoint(4, 2), .right, .single),
        ]
        let move = BridgesMove(changes: bridges.map { island, direction, mark in
            BridgesMove.Change(link: board.link(from: island, direction)!, mark: mark)
        })
        return BridgesRules.applying(move, to: BridgesState(board: board))!
    }()
    private static let analysis = BridgesAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.board.size,
                fitting: CGSize(width: proxy.size.width * 0.84, height: proxy.size.height * 0.84),
                maximumCell: 64)
            let painter = BridgesPainter(state: Self.state, analysis: Self.analysis)
            Canvas { context, _ in painter.draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
