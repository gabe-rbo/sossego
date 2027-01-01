import SuiteUI
import SwiftUI
import VincoRules

enum VincoInk {
    static let front = Color(light: 0xE8A07C, dark: 0xC97F5E)
    static let back = Color(light: 0xF7E6CB, dark: 0xE6DCCB)
    /// A beirada de cada camada, para contar as dobras.
    static let edge = Color(light: 0x8A5A42, dark: 0x5E3A28)
    /// O tracejado é escuro com um halo claro, nos dois modos: assim aparece sobre a frente, o verso e a mesa.
    static let dash = Color(light: 0x2A3037, dark: 0x14171A)
    /// As retas também vão sobre o halo claro, então são escuras nos dois modos.
    static let crease = Color(light: 0x326EA7, dark: 0x2A66A0)
    static let refused = Color(light: 0xBC4137, dark: 0xB23A30)
    static let halo = Color(light: 0xFFFFFF, dark: 0xF4F4F0)
}

/// Converte entre a mesa das regras, em casas, e a tela.
struct VincoLayout {
    /// Folga em volta, em casas, para o tracejado que encosta na beirada da mesa aparecer inteiro.
    private static let margin = 0.14

    let range: ClosedRange<Int>
    /// Pontos por casa.
    let cell: Double
    let side: Double

    init(range: ClosedRange<Int>, fitting space: CGSize) {
        self.range = range
        side = max(1, min(space.width, space.height))
        cell = side / (Double(range.upperBound - range.lowerBound) + 2 * Self.margin)
    }

    func location(x: Double, y: Double) -> CGPoint {
        CGPoint(x: (x - Double(range.lowerBound) + Self.margin) * cell, y: (y - Double(range.lowerBound) + Self.margin) * cell)
    }

    func location(_ point: HalfPoint) -> CGPoint { location(x: Double(point.x) / 2, y: Double(point.y) / 2) }

    func place(at location: CGPoint) -> (x: Double, y: Double) {
        (location.x / cell + Double(range.lowerBound) - Self.margin, location.y / cell + Double(range.lowerBound) - Self.margin)
    }

    /// O trecho de uma reta que aparece na mesa.
    func ends(of crease: Crease) -> (CGPoint, CGPoint)? {
        let (low, high, c) = (Double(range.lowerBound), Double(range.upperBound), Double(crease.offset))
        switch crease.axis {
        case .vertical: return (location(x: c, y: low), location(x: c, y: high))
        case .horizontal: return (location(x: low, y: c), location(x: high, y: c))
        case .rising:
            let (from, to) = (max(low, c - high), min(high, c - low))
            return from < to ? (location(x: from, y: c - from), location(x: to, y: c - to)) : nil
        case .falling:
            let (from, to) = (max(low, c + low), min(high, c + high))
            return from < to ? (location(x: from, y: from - c), location(x: to, y: to - c)) : nil
        }
    }
}

struct VincoPainter {
    enum Mark { case preview, refused, hint }

    let layout: VincoLayout
    let stack: PaperStack
    let target: Silhouette
    /// Uma dobra que ainda não é jogada, ou a última enquanto se anima.
    var fold: Fold?
    /// De 0, aberta, a 1, dobrada.
    var progress = 1.0
    /// A reta em destaque.
    var line: (crease: Crease, mark: Mark)?
    /// Onde cai o pedaço que a dica manda levar.
    var landing: Silhouette?
    var showsDots = true

    func draw(_ context: inout GraphicsContext) {
        if showsDots { dots(&context, Theme.line) }
        hatch(&context)
        if let fold {
            let (kept, moved) = stack.split(by: fold)
            for layer in kept.layers { draw(layer.corners.map(layout.location), layer.showsFront, &context) }
            let turn = -cos(progress * .pi), isOver = turn >= 0
            // Antes da metade do caminho ainda se vê a face de antes, e a ordem é a de antes.
            for layer in isOver ? moved.layers : moved.layers.reversed() {
                let corners = layer.corners.map { corner in
                    let (landed, start) = (layout.location(corner), layout.location(fold.crease.reflect(corner)))
                    let share = (1 + turn) / 2
                    return CGPoint(x: start.x + (landed.x - start.x) * share, y: start.y + (landed.y - start.y) * share)
                }
                draw(corners, layer.showsFront == isOver, &context)
            }
        } else {
            for layer in stack.layers { draw(layer.corners.map(layout.location), layer.showsFront, &context) }
        }
        if showsDots { dots(&context, VincoInk.edge.opacity(0.28), onPaper: true) }
        outline(&context)
        if let landing {
            let path = path(around: landing)
            context.fill(path, with: .color(Theme.selection.opacity(0.22)))
            context.stroke(path, with: .color(Theme.selection), style: StrokeStyle(lineWidth: max(1.5, layout.cell * 0.025), lineJoin: .round))
        }
        if let line { draw(line.crease, line.mark, &context) }
    }

    private func draw(_ corners: [CGPoint], _ showsFront: Bool, _ context: inout GraphicsContext) {
        let path = Self.polygon(corners)
        context.fill(path, with: .color(showsFront ? VincoInk.front : VincoInk.back))
        context.stroke(path, with: .color(VincoInk.edge), style: StrokeStyle(lineWidth: max(0.8, layout.cell * 0.014), lineJoin: .round))
    }

    private static func polygon(_ corners: [CGPoint]) -> Path {
        Path { path in
            path.addLines(corners)
            path.closeSubpath()
        }
    }

    private func path(around shape: Silhouette) -> Path {
        Path { path in
            for loop in shape.outline {
                path.addLines(loop.map(layout.location))
                path.closeSubpath()
            }
        }
    }

    /// Os cantos das casas, para mirar. No papel, mais fracos.
    private func dots(_ context: inout GraphicsContext, _ color: Color, onPaper: Bool = false) {
        let radius = max(1.2, layout.cell * 0.028)
        var path = Path()
        for y in layout.range.dropFirst().dropLast() {
            for x in layout.range.dropFirst().dropLast() {
                let center = layout.location(x: Double(x), y: Double(y))
                path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
            }
        }
        context.fill(path, with: .color(color))
    }

    /// As riscas dentro da área, na mesa.
    private func hatch(_ context: inout GraphicsContext) {
        var inner = context
        inner.clip(to: path(around: target))
        let step = layout.cell / 5
        var lines = Path()
        for index in 0...Int(2 * layout.side / step) {
            let at = Double(index) * step
            lines.move(to: CGPoint(x: at, y: 0))
            lines.addLine(to: CGPoint(x: 0, y: at))
        }
        inner.stroke(lines, with: .color(Theme.faintInk), lineWidth: max(0.8, layout.cell * 0.014))
    }

    private func outline(_ context: inout GraphicsContext) {
        let width = max(2, layout.cell * 0.04), path = path(around: target)
        context.stroke(path, with: .color(VincoInk.halo), style: StrokeStyle(lineWidth: width * 2, lineJoin: .round))
        context.stroke(path, with: .color(VincoInk.dash), style: StrokeStyle(lineWidth: width, lineCap: .butt, lineJoin: .round, dash: [width * 3.2, width * 2.2]))
    }

    private func draw(_ crease: Crease, _ mark: Mark, _ context: inout GraphicsContext) {
        guard let (from, to) = layout.ends(of: crease) else { return }
        let path = Path { path in
            path.move(to: from)
            path.addLine(to: to)
        }
        let width = max(2.5, layout.cell * 0.05), color = mark == .refused ? VincoInk.refused : VincoInk.crease
        context.stroke(path, with: .color(VincoInk.halo.opacity(0.85)), lineWidth: width * 1.9)
        // A reta recusada é pontilhada, além de vermelha.
        context.stroke(path, with: .color(color), style: StrokeStyle(
            lineWidth: width, lineCap: .round, dash: mark == .refused ? [width * 0.1, width * 2.2] : []))
    }
}

/// O papel e a mesa em um `Canvas` só. A animação interpola `shown`; parado, nada é redesenhado.
struct VincoPaper: View, Animatable {
    let state: VincoState
    let layout: VincoLayout
    let preview: Fold?
    let line: (crease: Crease, mark: VincoPainter.Mark)?
    let landing: Silhouette?
    /// Acompanha `state.trail.count` com animação: a diferença é o que falta da última dobra.
    var shown: Double
    /// A posição antes da última dobra, só durante a animação.
    let before: PaperStack?

    nonisolated var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }

    var body: some View {
        let progress = min(1, max(0, shown - Double(state.trail.count - 1)))
        let isMoving = preview == nil && progress < 1 && before != nil && !state.trail.isEmpty
        let painter = VincoPainter(
            layout: layout, stack: isMoving ? before! : state.stack, target: state.target,
            fold: isMoving ? state.trail.last : preview, progress: isMoving ? progress : 1, line: line, landing: landing)
        Canvas { context, _ in painter.draw(&context) }
    }
}

/// Uma casinha pela metade: falta só dobrar a última ponta.
struct VincoArtwork: View {
    private static let folds = [Fold(Crease(.rising, 6), movesLow: true), Fold(Crease(.falling, 2), movesLow: false)]

    var body: some View {
        Canvas { context, size in
            let layout = VincoLayout(range: 1...7, fitting: CGSize(width: size.height * 1.34, height: size.height * 1.34))
            context.translateBy(x: (size.width - layout.side) / 2, y: (size.height - layout.side) / 2)
            VincoPainter(
                layout: layout, stack: VincoArt.stack(Array(Self.folds.prefix(1))), target: VincoArt.target(Self.folds),
                fold: Self.folds[1], progress: 0.72, showsDots: false).draw(&context)
        }
        .background(Theme.backdrop)
    }
}
