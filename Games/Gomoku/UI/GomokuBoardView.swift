import GomokuRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Casa sob o ponteiro. Só a sombra da pedra lê, então mover o mouse não redesenha o tabuleiro.
@MainActor @Observable private final class GomokuHover {
    var point: GridPoint?
}

struct GomokuBoardView: View {
    let state: GomokuState
    let session: GameSession<GomokuRules>
    let cell: CGFloat
    let margin: CGFloat

    @State private var hover = GomokuHover()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var side: Int { GomokuBoard.side }
    private var canMove: Bool {
        state.ending == nil && session.acceptsInput && state.seatToMove != state.computerSeat
    }

    var body: some View {
        let length = cell * CGFloat(side)
        let winning = state.winningStones
        ZStack {
            frame(length: length + 2 * margin)
            GridBoard(
                size: GomokuBoard.size,
                maximumCell: cell,
                label: { label(for: $0, winning: winning) },
                onPointer: { event in
                    guard event.button == .primary, event.phase == .began, let point = event.cell else { return }
                    act(at: point)
                },
                onKey: { cursor, press in
                    guard press.key == .space else { return false }
                    if press.phase == .down { act(at: cursor) }
                    return true
                },
                draw: { context, metrics in draw(&context, metrics) },
                overlay: { effects($0, winning: winning) })
                .roundCursor(size: 0.9)
                .frame(width: length, height: length)
                .onContinuousHover { phase in
                    guard case .active(let location) = phase else { return hover.point = nil }
                    let point = GridMetrics(size: GomokuBoard.size, fitting: CGSize(width: length, height: length),
                                            maximumCell: cell).point(at: location)
                    if hover.point != point { hover.point = point }
                }
        }
    }

    private func act(at point: GridPoint) {
        guard canMove, state.canPlace(at: point) else { return }
        session.play(.place(point))
    }

    // MARK: Desenho

    /// A madeira e as coordenadas.
    private func frame(length: CGFloat) -> some View {
        Canvas { context, size in
            let wood = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 8)
            context.fill(wood, with: .color(GomokuStyle.wood))
            context.stroke(wood, with: .color(GomokuStyle.woodEdge), lineWidth: 1.5)
            let font = Font.system(size: min(13, max(10, cell * 0.24)), weight: .semibold, design: .rounded)
            for index in 0..<side {
                let offset = margin + (CGFloat(index) + 0.5) * cell
                context.draw(Text(GomokuStyle.column(index)).font(font).foregroundStyle(GomokuStyle.onWood),
                             at: CGPoint(x: offset, y: size.height - margin * 0.6))
                context.draw(Text("\(side - index)").font(font).foregroundStyle(GomokuStyle.onWood),
                             at: CGPoint(x: margin * 0.6, y: offset))
            }
        }
        .frame(width: length, height: length)
        .accessibilityHidden(true)
    }

    private func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let first = metrics.cell / 2, last = metrics.boardSize.width - first
        var lines = Path()
        for index in 0..<side {
            let offset = first + CGFloat(index) * metrics.cell
            lines.move(to: CGPoint(x: first, y: offset))
            lines.addLine(to: CGPoint(x: last, y: offset))
            lines.move(to: CGPoint(x: offset, y: first))
            lines.addLine(to: CGPoint(x: offset, y: last))
        }
        context.stroke(lines, with: .color(GomokuStyle.line), style: StrokeStyle(lineWidth: 1, lineCap: .square))
        let star = max(2.5, metrics.cell * 0.09)
        for row in [3, 7, 11] {
            for column in [3, 7, 11] where (row == 7) == (column == 7) {
                let center = metrics.center(GridPoint(row, column))
                context.fill(Path(ellipseIn: CGRect(x: center.x - star, y: center.y - star, width: 2 * star, height: 2 * star)),
                             with: .color(GomokuStyle.line))
            }
        }
        if canMove { drawBlocked(&context, metrics) }
        for point in metrics.size.points {
            if let color = state.board.color(at: point) { GomokuStyle.draw(&context, color, in: metrics.rect(point)) }
        }
        if let last = state.lastPoint, state.ending == nil {
            let inset = metrics.cell * 0.37
            context.fill(Path(ellipseIn: metrics.rect(last).insetBy(dx: inset, dy: inset)), with: .color(GomokuStyle.mark))
        }
    }

    /// Na abertura afastada: a casa obrigatória com um anel, ou um xis nas proibidas.
    private func drawBlocked(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        guard state.opening == .pro else { return }
        if state.board.count == 0 {
            let inset = metrics.cell * 0.12
            context.stroke(Path(ellipseIn: metrics.rect(GomokuBoard.center).insetBy(dx: inset, dy: inset)),
                           with: .color(GomokuStyle.mark), lineWidth: max(2, metrics.cell * 0.07))
        } else if state.board.count == 2 {
            var marks = Path()
            for point in metrics.size.points where state.isRestricted(point) && state.board.color(at: point) == nil {
                let center = metrics.center(point), reach = metrics.cell * 0.16
                marks.move(to: CGPoint(x: center.x - reach, y: center.y - reach))
                marks.addLine(to: CGPoint(x: center.x + reach, y: center.y + reach))
                marks.move(to: CGPoint(x: center.x + reach, y: center.y - reach))
                marks.addLine(to: CGPoint(x: center.x - reach, y: center.y + reach))
            }
            context.stroke(marks, with: .color(GomokuStyle.blocked), style: StrokeStyle(lineWidth: max(1.5, metrics.cell * 0.06), lineCap: .round))
        }
    }

    // MARK: Sombra e linha vencedora

    private func effects(_ metrics: GridMetrics, winning: Set<GridPoint>) -> some View {
        ZStack(alignment: .topLeading) {
            GomokuGhost(state: state, hover: hover, isActive: canMove, metrics: metrics)
            if !winning.isEmpty {
                GomokuLines(stones: winning, last: state.lastPoint, metrics: metrics, animates: !reduceMotion)
                    .id(state.board.count)
            }
        }
        .frame(width: metrics.boardSize.width, height: metrics.boardSize.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private func label(for point: GridPoint, winning: Set<GridPoint>) -> String {
        var parts = [GomokuStyle.name(point)]
        switch state.board.color(at: point) {
        case .black: parts.append("pedra preta")
        case .white: parts.append("pedra branca")
        case nil: parts.append(canMove && state.isRestricted(point) ? "proibida nesta abertura" : "vazio")
        }
        if winning.contains(point) { parts.append("na linha vencedora") }
        if state.lastPoint == point { parts.append("última jogada") }
        return parts.joined(separator: ", ")
    }
}

private struct GomokuGhost: View {
    let state: GomokuState
    let hover: GomokuHover
    let isActive: Bool
    let metrics: GridMetrics

    var body: some View {
        if isActive, let point = hover.point, state.canPlace(at: point) {
            GomokuStoneView(color: state.colorToMove)
                .frame(width: metrics.cell, height: metrics.cell)
                .opacity(0.5)
                .position(metrics.center(point))
        }
    }
}

/// Um traço sobre cada linha que venceu, a partir da última pedra.
private struct GomokuLines: View {
    let stones: Set<GridPoint>
    let last: GridPoint?
    let metrics: GridMetrics
    let animates: Bool
    @State private var progress: CGFloat = 0

    var body: some View {
        let path = Path { path in
            for (start, end) in ends {
                path.move(to: metrics.center(start))
                path.addLine(to: metrics.center(end))
            }
        }
        path.trim(from: 0, to: animates ? progress : 1)
            .stroke(GomokuStyle.mark, style: StrokeStyle(lineWidth: max(3, metrics.cell * 0.13), lineCap: .round))
            .onAppear { withAnimation(.easeOut(duration: 0.45)) { progress = 1 } }
    }

    private var ends: [(GridPoint, GridPoint)] {
        guard let last else { return [] }
        return [(0, 1), (1, 0), (1, 1), (1, -1)].compactMap { down, right in
            func reach(_ sign: Int) -> GridPoint {
                var point = last
                while true {
                    let next = GridPoint(point.row + sign * down, point.column + sign * right)
                    guard stones.contains(next) else { return point }
                    point = next
                }
            }
            let start = reach(-1), end = reach(1)
            // Duas linhas podem se cruzar na última pedra; sobras curtas entre elas não contam.
            return max(abs(end.row - start.row), abs(end.column - start.column)) >= 4 ? (start, end) : nil
        }
    }
}
