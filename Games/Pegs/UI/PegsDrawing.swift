import PegsRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
struct PegsPainter {
    let state: PegsState
    var hint: PegsHint?
    /// O pino escolhido.
    var selected: Int?
    /// Onde está o ponteiro que leva o pino escolhido.
    var carried: CGPoint?

    private static let wood = Color(light: 0xD8B78F, dark: 0x5B4635)
    private static let hole = Color(light: 0x9C7A55, dark: 0x33261C)
    private static let peg = Color(light: 0x2D6E6A, dark: 0x4FA49C)
    private static let pegEdge = Color(light: 0x1D4B48, dark: 0x24524E)
    private static let shine = Color(light: 0x7FBDB6, dark: 0xA9DDD6)
    private static let mark = Color(light: 0x23262C, dark: 0xFFFFFF)

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let board = state.board, side = metrics.cell
        func center(_ hole: Int) -> CGPoint { metrics.center(board.point(hole)) }
        func disc(_ center: CGPoint, _ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: center.x - radius * side, y: center.y - radius * side, width: radius * side * 2, height: radius * side * 2))
        }

        // A tábua: cantos redondos por fora, sem emendas entre furos vizinhos.
        var plank = Path()
        for index in board.holes.indices {
            let point = board.point(index), rect = metrics.rect(point)
            plank.addPath(Path(roundedRect: rect, cornerRadius: side * 0.28))
            if board.hole(at: point.moved(.right)) != nil { plank.addRect(rect.offsetBy(dx: side / 2, dy: 0)) }
            if board.hole(at: point.moved(.down)) != nil { plank.addRect(rect.offsetBy(dx: 0, dy: side / 2)) }
        }
        context.fill(plank, with: .color(Self.wood))
        for index in board.holes.indices { context.fill(disc(center(index), 0.2), with: .color(Self.hole)) }

        for index in board.holes.indices where state.hasPeg(index) && index != selected { peg(center(index), 1, side, &context) }

        // Onde o pino escolhido pode cair.
        let dash = StrokeStyle(lineWidth: max(2, side * 0.05), lineCap: .round, dash: [side * 0.09, side * 0.11])
        if let selected {
            for jump in state.legalJumps where jump.from == selected { context.stroke(disc(center(jump.to), 0.33), with: .color(Self.mark), style: dash) }
            peg(carried ?? center(selected), 1.18, side, &context)
            context.stroke(disc(carried ?? center(selected), 0.42), with: .color(Self.mark), lineWidth: max(2, side * 0.05))
        }

        if case .jump(let from, let to) = hint?.move {
            let (start, end) = (center(from), center(to)), length = max(1, hypot(end.x - start.x, end.y - start.y))
            let unit = CGPoint(x: (end.x - start.x) / length, y: (end.y - start.y) / length)
            func along(_ distance: CGFloat, _ across: CGFloat = 0) -> CGPoint {
                CGPoint(x: start.x + unit.x * distance - unit.y * across, y: start.y + unit.y * distance + unit.x * across)
            }
            let width = max(3, side * 0.09), tip = length - side * 0.12
            let arrow = Path { path in
                path.addLines([along(side * 0.42), along(tip)])
                path.addLines([along(tip - side * 0.2, side * 0.17), along(tip), along(tip - side * 0.2, -side * 0.17)])
            }
            // Contorno claro para a seta aparecer sobre o pino e sobre a madeira.
            context.stroke(arrow, with: .color(Theme.cell), style: StrokeStyle(lineWidth: width * 2, lineCap: .round, lineJoin: .round))
            context.stroke(arrow, with: .color(Theme.selection), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            context.stroke(disc(start, 0.42), with: .color(Theme.cell), lineWidth: width * 1.5)
            context.stroke(disc(start, 0.42), with: .color(Theme.selection), lineWidth: width * 0.8)
        }
    }

    private func peg(_ center: CGPoint, _ scale: CGFloat, _ side: CGFloat, _ context: inout GraphicsContext) {
        func disc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
            let reach = radius * scale * side
            return Path(ellipseIn: CGRect(x: center.x + x * scale * side - reach, y: center.y + y * scale * side - reach, width: reach * 2, height: reach * 2))
        }
        context.fill(disc(0, 0.035, 0.32), with: .color(Self.pegEdge))
        context.fill(disc(0, 0, 0.3), with: .color(Self.peg))
        context.fill(disc(-0.09, -0.1, 0.085), with: .color(Self.shine))
    }
}

/// A cruz no meio de uma partida.
struct PegsArtwork: View {
    private static let state = PegsState(rows: ["  oo.  ", "  ooo  ", "oo.oooo", "ooo.o.o", "ooooo.o", "  .oo  ", "  ooo  "])!

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.board.size, fitting: CGSize(width: proxy.size.width * 0.92, height: proxy.size.height * 0.92), maximumCell: 64)
            let painter = PegsPainter(state: Self.state)
            Canvas { context, _ in painter.draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
