import SnakeRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Desenha uma posição. Entre um movimento e outro a cabeça e a cauda deslizam.
struct SnakeDrawing {
    let state: SnakeState
    let progress: Double
    let cell: CGFloat

    static let body = Color(light: 0x3E8E62, dark: 0x6FC193)
    static let fruit = Color(light: 0xC8453B, dark: 0xF07F74)
    static let star = Color(light: 0xD9961A, dark: 0xF2C14E)

    private var board: CGRect {
        CGRect(x: 0, y: 0, width: cell * CGFloat(state.size.columns), height: cell * CGFloat(state.size.rows))
    }

    private func center(_ point: GridPoint) -> CGPoint {
        CGPoint(x: (CGFloat(point.column) + 0.5) * cell, y: (CGFloat(point.row) + 0.5) * cell)
    }

    private func adjacent(_ a: GridPoint, _ b: GridPoint) -> Bool {
        abs(a.row - b.row) + abs(a.column - b.column) == 1
    }

    private func between(_ a: GridPoint, _ b: GridPoint, _ fraction: CGFloat) -> CGPoint {
        // Ao atravessar a borda não há caminho a percorrer.
        guard adjacent(a, b) else { return center(b) }
        let (from, to) = (center(a), center(b))
        return CGPoint(x: from.x + (to.x - from.x) * fraction, y: from.y + (to.y - from.y) * fraction)
    }

    private var fraction: CGFloat {
        guard state.end == nil, !state.isWaiting else { return 1 }
        return min(1, (CGFloat(state.sinceStep) + progress) / CGFloat(state.interval))
    }

    /// Só o que se move; o campo fica em outro `Canvas`, que não é refeito a cada quadro.
    func draw(_ context: inout GraphicsContext) {
        drawFood(&context)
        drawSnake(&context)
        if state.isWaiting, state.end == nil { drawReady(&context) }
    }

    private func drawFood(_ context: inout GraphicsContext) {
        if let food = state.food {
            let middle = center(food)
            let radius = cell * 0.34
            context.fill(Path(ellipseIn: CGRect(x: middle.x - radius, y: middle.y - radius + cell * 0.04,
                                                width: radius * 2, height: radius * 2)),
                         with: .color(Self.fruit))
            var leaf = Path()
            let stem = CGPoint(x: middle.x, y: middle.y - radius + cell * 0.04)
            leaf.move(to: stem)
            leaf.addQuadCurve(to: CGPoint(x: stem.x + cell * 0.24, y: stem.y - cell * 0.12),
                              control: CGPoint(x: stem.x + cell * 0.04, y: stem.y - cell * 0.22))
            leaf.addQuadCurve(to: stem, control: CGPoint(x: stem.x + cell * 0.2, y: stem.y + cell * 0.04))
            context.fill(leaf, with: .color(Self.body))
        }
        if let bonus = state.bonus {
            let middle = center(bonus.point)
            var star = Path()
            for index in 0..<10 {
                let angle = CGFloat(index) * .pi / 5 - .pi / 2
                let radius = cell * (index.isMultiple(of: 2) ? 0.38 : 0.17)
                let point = CGPoint(x: middle.x + cos(angle) * radius, y: middle.y + sin(angle) * radius)
                index == 0 ? star.move(to: point) : star.addLine(to: point)
            }
            star.closeSubpath()
            context.fill(star, with: .color(Self.star))
            // O anel encolhe com o tempo que resta.
            var ring = Path()
            ring.addArc(center: middle, radius: cell * 0.46, startAngle: .degrees(-90),
                        endAngle: .degrees(-90 + 360 * Double(bonus.ticksLeft) / 480), clockwise: false)
            context.stroke(ring, with: .color(Self.star), lineWidth: max(1.5, cell * 0.06))
        }
    }

    private func drawSnake(_ context: inout GraphicsContext) {
        let cells = state.body
        guard cells.count > 1 else { return }
        let fraction = fraction
        let head = between(cells[1], cells[0], fraction)
        var path = Path()
        let tail = cells[cells.count - 1]
        if let previous = state.previousTail, adjacent(previous, tail) {
            path.move(to: between(previous, tail, fraction))
            path.addLine(to: center(tail))
        } else {
            path.move(to: center(tail))
        }
        // Do fim para o começo. Onde a cobra atravessa a borda, o traço recomeça do outro lado.
        for index in stride(from: cells.count - 2, through: 1, by: -1) {
            if adjacent(cells[index + 1], cells[index]) {
                path.addLine(to: center(cells[index]))
            } else {
                path.move(to: center(cells[index]))
            }
        }
        if adjacent(cells[1], cells[0]) {
            path.addLine(to: head)
        } else {
            path.move(to: head)
        }
        let color = state.end == .crashed ? Theme.faintInk : Self.body
        context.stroke(path, with: .color(color),
                       style: StrokeStyle(lineWidth: cell * 0.74, lineCap: .round, lineJoin: .round))

        let radius = cell * 0.44
        context.fill(Path(ellipseIn: CGRect(x: head.x - radius, y: head.y - radius,
                                            width: radius * 2, height: radius * 2)), with: .color(color))
        let forward = CGVector(dx: state.heading.columnDelta, dy: state.heading.rowDelta)
        for side in [-1.0, 1.0] {
            let eye = CGPoint(x: head.x + forward.dx * cell * 0.14 - forward.dy * cell * 0.19 * side,
                              y: head.y + forward.dy * cell * 0.14 + forward.dx * cell * 0.19 * side)
            let size = cell * 0.2
            context.fill(Path(ellipseIn: CGRect(x: eye.x - size / 2, y: eye.y - size / 2, width: size, height: size)),
                         with: .color(Theme.cell))
            if state.end == .crashed {
                context.stroke(Path { path in
                    path.move(to: CGPoint(x: eye.x - size / 2.5, y: eye.y - size / 2.5))
                    path.addLine(to: CGPoint(x: eye.x + size / 2.5, y: eye.y + size / 2.5))
                }, with: .color(Theme.ink), lineWidth: 1.5)
            } else {
                context.fill(Path(ellipseIn: CGRect(x: eye.x - size / 4 + forward.dx * size / 6,
                                                    y: eye.y - size / 4 + forward.dy * size / 6,
                                                    width: size / 2, height: size / 2)),
                             with: .color(Theme.block))
            }
        }
    }

    private func drawReady(_ context: inout GraphicsContext) {
        let text = context.resolve(
            Text("Setas, WASD ou clique para começar").font(.headline).foregroundStyle(Theme.ink))
        let size = text.measure(in: board.size)
        // Numa altura em que não cubra a fruta nem a cobra.
        let things = ([state.food].compactMap { $0 } + state.body).map { point in
            CGRect(x: CGFloat(point.column) * cell, y: CGFloat(point.row) * cell, width: cell, height: cell)
        }
        let places = [0.28, 0.14, 0.72, 0.86].map { height in
            CGRect(x: board.midX - size.width / 2 - 14, y: board.height * height - size.height / 2 - 8,
                   width: size.width + 28, height: size.height + 16)
        }
        let back = places.first { place in !things.contains { $0.intersects(place) } } ?? places[0]
        let middle = CGPoint(x: back.midX, y: back.midY)
        context.fill(Path(roundedRect: back, cornerRadius: back.height / 2), with: .color(Theme.backdrop))
        context.draw(text, at: middle)
    }
}

/// O campo quadriculado e a borda. Só muda com o tamanho ou com a regra das paredes.
struct SnakeField: View, Equatable {
    let size: GridSize
    let wraps: Bool
    let cell: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.size == b.size && a.wraps == b.wraps && a.cell == b.cell
    }

    var body: some View {
        Canvas { context, _ in draw(&context) }.id(colorScheme)
    }

    private func draw(_ context: inout GraphicsContext) {
        let board = CGRect(x: 0, y: 0, width: cell * CGFloat(size.columns), height: cell * CGFloat(size.rows))
        let shape = Path(roundedRect: board, cornerRadius: cell * 0.35)
        context.fill(shape, with: .color(Theme.cell))
        var checker = Path()
        for point in size.points where (point.row + point.column).isMultiple(of: 2) {
            checker.addRect(CGRect(x: CGFloat(point.column) * cell, y: CGFloat(point.row) * cell,
                                   width: cell, height: cell))
        }
        context.drawLayer { layer in
            layer.clip(to: shape)
            layer.fill(checker, with: .color(Theme.line.opacity(0.16)))
        }
        // Parede inteira é sólida; borda aberta é tracejada.
        context.stroke(shape, with: .color(wraps ? Theme.faintInk : Theme.block),
                       style: StrokeStyle(lineWidth: wraps ? 2 : 4, dash: wraps ? [6, 8] : []))
    }
}
