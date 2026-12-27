import CampoMinadoRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Casas fechadas em relevo, abertas planas. A bandeira é um galhardete e a mina, uma boia com pontas.
struct MinePainter {
    let state: MineState
    var hint: MineHint?
    var pressed: GridPoint?

    private static let closed = Color(light: 0x9FB6AE, dark: 0x4A625B)
    private static let closedEdge = Color(light: 0x7E978F, dark: 0x2F413C)
    private static let pennant = Color(light: 0xC8453B, dark: 0xF07F74)
    /// Uma cor por número, sempre junto com o algarismo.
    private static let numbers: [Color] = [
        Color(light: 0x2866A8, dark: 0x86BDF0), Color(light: 0x2F7D51, dark: 0x8BD1A8),
        Color(light: 0xB8392F, dark: 0xF39A91), Color(light: 0x6146A3, dark: 0xBBA6EE),
        Color(light: 0x8E5A12, dark: 0xE3B66A), Color(light: 0x0F767A, dark: 0x6FCFD2),
        Color(light: 0x2A3037, dark: 0xE4E6E9), Color(light: 0x6B737C, dark: 0xA9B0B8),
    ]

    func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let side = metrics.cell
        let bounds = CGRect(origin: .zero, size: metrics.boardSize)
        let corner = side * 0.3
        var inner = context
        inner.clip(to: Path(roundedRect: bounds, cornerRadius: corner))
        inner.fill(Path(bounds), with: .color(Theme.cell))

        let isOver = state.isLost
        for i in 0..<state.field.count {
            let cell = GridPoint(i / state.field.columns, i % state.field.columns)
            let rect = metrics.rect(cell)
            if state.opened[i] {
                inner.stroke(Path(rect), with: .color(Theme.line.opacity(0.6)), lineWidth: 0.5)
                if state.mines[i] {
                    inner.fill(Path(rect), with: .color(Theme.error.opacity(0.85)))
                    mine(&inner, metrics.center(cell), side, Theme.cell)
                } else if state.number(i) > 0 {
                    let n = state.number(i)
                    inner.draw(
                        Text(verbatim: "\(n)").font(.system(size: side * 0.6, weight: .bold, design: .rounded))
                            .foregroundStyle(Self.numbers[n - 1]),
                        at: metrics.center(cell))
                }
                continue
            }
            // No fim de uma partida perdida, as minas aparecem.
            if isOver && state.mines[i] && !state.flags[i] {
                inner.stroke(Path(rect), with: .color(Theme.line.opacity(0.6)), lineWidth: 0.5)
                mine(&inner, metrics.center(cell), side, Theme.ink)
                continue
            }
            tile(&inner, rect, side, isPressed: pressed == cell)
            if state.flags[i] {
                flag(&inner, rect)
                if isOver && !state.mines[i] { wrong(&inner, rect) }
            }
        }

        if let hint { highlight(&inner, hint, metrics) }
        context.stroke(Path(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerRadius: corner),
                       with: .color(Theme.line), lineWidth: 1)
    }

    private func tile(_ context: inout GraphicsContext, _ rect: CGRect, _ side: CGFloat, isPressed: Bool) {
        let inset = rect.insetBy(dx: max(0.75, side * 0.04), dy: max(0.75, side * 0.04))
        let shape = Path(roundedRect: inset, cornerRadius: side * 0.18)
        if isPressed {
            context.fill(shape, with: .color(Self.closedEdge))
            return
        }
        context.fill(shape, with: .color(Self.closedEdge))
        let face = CGRect(x: inset.minX, y: inset.minY, width: inset.width, height: inset.height - side * 0.08)
        context.fill(Path(roundedRect: face, cornerRadius: side * 0.18), with: .color(Self.closed))
    }

    private func flag(_ context: inout GraphicsContext, _ rect: CGRect) {
        let w = rect.width, h = rect.height
        var pole = Path()
        pole.move(to: CGPoint(x: rect.minX + w * 0.36, y: rect.minY + h * 0.2))
        pole.addLine(to: CGPoint(x: rect.minX + w * 0.36, y: rect.minY + h * 0.76))
        pole.move(to: CGPoint(x: rect.minX + w * 0.24, y: rect.minY + h * 0.76))
        pole.addLine(to: CGPoint(x: rect.minX + w * 0.5, y: rect.minY + h * 0.76))
        context.stroke(pole, with: .color(Theme.ink),
                       style: StrokeStyle(lineWidth: max(1, w * 0.07), lineCap: .round))
        var cloth = Path()
        cloth.move(to: CGPoint(x: rect.minX + w * 0.38, y: rect.minY + h * 0.2))
        cloth.addLine(to: CGPoint(x: rect.minX + w * 0.76, y: rect.minY + h * 0.33))
        cloth.addLine(to: CGPoint(x: rect.minX + w * 0.38, y: rect.minY + h * 0.47))
        cloth.closeSubpath()
        context.fill(cloth, with: .color(Self.pennant))
    }

    private func mine(_ context: inout GraphicsContext, _ center: CGPoint, _ side: CGFloat, _ color: Color) {
        var spikes = Path()
        for k in 0..<6 {
            let angle = CGFloat(k) * .pi / 3
            spikes.move(to: CGPoint(x: center.x + cos(angle) * side * 0.16, y: center.y + sin(angle) * side * 0.16))
            spikes.addLine(to: CGPoint(x: center.x + cos(angle) * side * 0.33, y: center.y + sin(angle) * side * 0.33))
        }
        context.stroke(spikes, with: .color(color), style: StrokeStyle(lineWidth: max(1, side * 0.08), lineCap: .round))
        let r = side * 0.2
        context.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                     with: .color(color))
    }

    private func wrong(_ context: inout GraphicsContext, _ rect: CGRect) {
        let inset = rect.insetBy(dx: rect.width * 0.18, dy: rect.height * 0.18)
        var path = Path()
        path.move(to: CGPoint(x: inset.minX, y: inset.minY))
        path.addLine(to: CGPoint(x: inset.maxX, y: inset.maxY))
        path.move(to: CGPoint(x: inset.maxX, y: inset.minY))
        path.addLine(to: CGPoint(x: inset.minX, y: inset.maxY))
        context.stroke(path, with: .color(Theme.ink), style: StrokeStyle(lineWidth: max(1.5, rect.width * 0.09), lineCap: .round))
    }

    /// Borda cheia na casa da jogada; tracejada nos números que a justificam.
    private func highlight(_ context: inout GraphicsContext, _ hint: MineHint, _ metrics: GridMetrics) {
        let side = metrics.cell, columns = state.field.columns
        func outline(_ i: Int) -> Path {
            Path(roundedRect: metrics.rect(GridPoint(i / columns, i % columns)).insetBy(dx: 2, dy: 2),
                 cornerRadius: side * 0.18)
        }
        context.stroke(outline(hint.target), with: .color(Theme.selection), lineWidth: max(2, side * 0.1))
        for i in hint.evidence {
            context.stroke(outline(i), with: .color(Theme.selection),
                           style: StrokeStyle(lineWidth: max(1.5, side * 0.07), dash: [side * 0.16, side * 0.12]))
        }
    }
}

/// Um canto de campo aberto.
struct CampoMinadoArtwork: View {
    private static let state = MineState(
        field: MineField(rows: 5, columns: 7), mines: [3, 12, 27, 33],
        opened: [0, 1, 2, 7, 8, 9, 14, 15, 16, 21, 22, 23, 28, 29, 30, 17, 24, 31], flags: [3, 12])!

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: GridSize(rows: 5, columns: 7),
                fitting: CGSize(width: proxy.size.width * 0.82, height: proxy.size.height * 0.82), maximumCell: 40)
            Canvas { context, _ in MinePainter(state: Self.state).draw(&context, metrics) }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
