import HexRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O tabuleiro inteiro em um `Canvas`. Só redesenha a cada quadro enquanto a última jogada se anima.
struct HexCanvas: View, Animatable {
    let geometry: HexGeometry
    let state: HexState
    /// Casa sob o ponteiro, quando dá para jogar nela.
    let preview: GridPoint?
    let cursor: GridPoint?
    /// Acompanha `state.moveCount` com animação: a diferença entre os dois é o que falta da última jogada.
    var shown: Double

    nonisolated var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }

    var body: some View {
        let progress = min(1, max(0, shown - Double(state.moveCount - 1)))
        let path = state.winner.flatMap { state.board.connection(of: $0) }
        Canvas { context, _ in
            drawEdges(&context)
            for point in state.board.size.points {
                HexStyle.drawCell(&context, geometry.hexagon(at: point))
            }
            drawCoordinates(&context)
            drawStones(&context, path: path, progress: progress)
            if let preview {
                HexStyle.drawStone(
                    &context, state.colorToMove, at: geometry.center(of: preview), radius: geometry.radius,
                    opacity: 0.4)
            }
            if let path { drawPath(&context, path) }
            if let cursor {
                let hexagon = geometry.hexagon(at: cursor)
                context.stroke(hexagon, with: .color(Theme.cell), lineWidth: 6)
                context.stroke(hexagon, with: .color(Theme.selection), lineWidth: 3)
            }
        }
    }

    private func drawEdges(_ context: inout GraphicsContext) {
        let radius = geometry.radius
        // As casas, desenhadas depois, cobrem a metade de dentro da faixa.
        let style = StrokeStyle(lineWidth: radius * HexGeometry.band * 2, lineCap: .butt, lineJoin: .round)
        for edge in HexGeometry.Edge.allCases {
            let color = edge == .top || edge == .bottom ? HexStyle.red : HexStyle.blue
            context.stroke(geometry.outline(of: edge), with: .color(color), style: style)
        }
        for corner in geometry.acuteCorners {
            for (color, turn) in [(HexStyle.blue, 0.0), (HexStyle.red, 30.0)] {
                var wedge = Path()
                wedge.move(to: corner.position)
                wedge.addArc(
                    center: corner.position, radius: radius * HexGeometry.band,
                    startAngle: .degrees(corner.outside + turn), endAngle: .degrees(corner.outside + turn + 30),
                    clockwise: false)
                context.fill(wedge, with: .color(color))
            }
        }
        let offset = radius * (sqrt(3) / 2 + HexGeometry.band / 2)
        for row in 0..<geometry.side {
            for (column, direction) in [(0, -1.0), (geometry.side - 1, 1.0)] {
                var center = geometry.center(of: GridPoint(row, column))
                center.x += offset * direction
                HexStyle.drawRing(&context, at: center, radius: radius * 0.11, width: radius * 0.06)
            }
        }
    }

    private func drawCoordinates(_ context: inout GraphicsContext) {
        let radius = geometry.radius
        let font = Font.system(size: max(10, radius * 0.55), weight: .semibold, design: .rounded)
        func draw(_ value: Substring, at position: CGPoint) {
            context.draw(Text(value).font(font).foregroundStyle(Theme.faintInk), at: position)
        }
        for index in 0..<geometry.side {
            let column = geometry.center(of: GridPoint(0, index))
            draw(GridPoint(0, index).hexName.prefix(1), at: CGPoint(x: column.x, y: column.y - radius * 1.82))
            let row = geometry.center(of: GridPoint(index, 0))
            draw(GridPoint(index, 0).hexName.dropFirst(), at: CGPoint(x: row.x - radius * 1.73, y: row.y))
        }
    }

    private func drawStones(_ context: inout GraphicsContext, path: [GridPoint]?, progress: Double) {
        let winning = path.map(Set.init)
        let radius = geometry.radius
        for point in state.board.size.points {
            guard let color = state.board[point] else { continue }
            let center = geometry.center(of: point)
            let opacity = winning?.contains(point) == false ? 0.35 : 1
            guard point == state.lastStone, progress < 1 else {
                HexStyle.drawStone(&context, color, at: center, radius: radius, opacity: opacity)
                continue
            }
            if state.hasSwapped, state.moveCount == 2 {
                // A pedra trocada sai do lugar espelhado e muda de cor no caminho.
                let start = geometry.center(of: point.hexMirror)
                let current = CGPoint(
                    x: start.x + (center.x - start.x) * progress, y: start.y + (center.y - start.y) * progress)
                HexStyle.drawStone(&context, .red, at: current, radius: radius)
                HexStyle.drawStone(&context, .blue, at: current, radius: radius, opacity: progress)
            } else {
                HexStyle.drawStone(
                    &context, color, at: center, radius: radius, scale: 0.55 + 0.45 * progress,
                    opacity: opacity * progress)
            }
        }
        if path == nil, progress == 1, let last = state.lastStone {
            context.stroke(
                HexStyle.circle(geometry.center(of: last), radius * 0.8), with: .color(Theme.ink),
                lineWidth: max(1.5, radius * 0.09))
        }
    }

    private func drawPath(_ context: inout GraphicsContext, _ points: [GridPoint]) {
        var line = Path()
        line.addLines(points.map(geometry.center(of:)))
        for (color, width) in [(Theme.block, 0.34), (Theme.onBlock, 0.18)] {
            context.stroke(line, with: .color(color), style: StrokeStyle(
                lineWidth: geometry.radius * width, lineCap: .round, lineJoin: .round))
        }
    }
}
