import NetRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O desenho do tabuleiro, usado pela partida e pela ilustração da biblioteca. Tudo opaco.
///
/// São duas camadas: o fundo, com travas e dica, e as peças, que giram por cima dele.
struct NetPainter {
    let state: NetState
    let analysis: NetAnalysis
    var hint: NetHint?
    /// Casas que o traço com Shift em andamento vai travar ou destravar.
    var preview: (cells: Set<GridPoint>, isLocked: Bool)?

    private static let power = Color(light: 0x0B7A86, dark: 0x45CDD1)
    private static let lockedCell = Color(light: 0xE2E4E2, dark: 0x1E2125)

    // MARK: Fundo

    func drawGround(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let size = state.board.size
        let side = metrics.cell
        let bounds = CGRect(origin: .zero, size: metrics.boardSize)
        let corner = side * 0.22
        var inner = context
        inner.clip(to: Path(roundedRect: bounds, cornerRadius: corner))

        inner.fill(Path(bounds), with: .color(Theme.cell))
        let locked = size.points.filter(isLocked)
        for cell in locked {
            inner.fill(Path(metrics.rect(cell)), with: .color(Self.lockedCell))
        }

        var lines = Path()
        for column in 1..<size.columns {
            lines.move(to: CGPoint(x: CGFloat(column) * side, y: 0))
            lines.addLine(to: CGPoint(x: CGFloat(column) * side, y: bounds.maxY))
        }
        for row in 1..<size.rows {
            lines.move(to: CGPoint(x: 0, y: CGFloat(row) * side))
            lines.addLine(to: CGPoint(x: bounds.maxX, y: CGFloat(row) * side))
        }
        inner.stroke(lines, with: .color(Theme.line), lineWidth: 1)

        for cell in locked { padlock(&inner, metrics.rect(cell)) }
        if let hint { highlight(&inner, hint, metrics) }
        context.stroke(
            Path(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerRadius: corner),
            with: .color(Theme.line), lineWidth: 1)
    }

    private func isLocked(_ cell: GridPoint) -> Bool {
        if let preview, preview.cells.contains(cell) { return preview.isLocked }
        return state.isLocked(cell)
    }

    /// Um cadeado no canto de cima à esquerda, longe dos braços.
    private func padlock(_ context: inout GraphicsContext, _ rect: CGRect) {
        let side = rect.width
        let body = CGRect(x: rect.minX + side * 0.08, y: rect.minY + side * 0.17,
                          width: side * 0.18, height: side * 0.13)
        var shackle = Path()
        shackle.move(to: CGPoint(x: body.midX - side * 0.05, y: body.minY))
        shackle.addArc(
            center: CGPoint(x: body.midX, y: body.minY - side * 0.035), radius: side * 0.05,
            startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        shackle.addLine(to: CGPoint(x: body.midX + side * 0.05, y: body.minY))
        context.stroke(shackle, with: .color(Theme.ink), lineWidth: max(1, side * 0.035))
        context.fill(Path(roundedRect: body, cornerRadius: side * 0.025), with: .color(Theme.ink))
    }

    /// Borda cheia e a posição certa esmaecida na casa da dica; borda tracejada nas que a justificam.
    private func highlight(_ context: inout GraphicsContext, _ hint: NetHint, _ metrics: GridMetrics) {
        let side = metrics.cell
        func outline(_ cell: GridPoint) -> Path {
            Path(roundedRect: metrics.rect(cell).insetBy(dx: 2.5, dy: 2.5), cornerRadius: side * 0.16)
        }
        let target = outline(hint.cell)
        context.fill(target, with: .color(Theme.selection.opacity(0.18)))
        context.stroke(target, with: .color(Theme.selection), lineWidth: 2)
        if state[hint.cell] != hint.target {
            // Uma camada só, para os braços não escurecerem onde se sobrepõem.
            var ghost = context
            ghost.opacity = 0.45
            ghost.drawLayer { layer in
                let center = metrics.center(hint.cell)
                for direction in hint.target.arms {
                    layer.stroke(
                        arm(direction, center, side), with: .color(Theme.selection), lineWidth: side * 0.34)
                }
                layer.fill(circle(center, side * 0.17), with: .color(Theme.selection))
            }
        }
        for cell in hint.evidence where cell != hint.cell {
            context.stroke(
                outline(cell), with: .color(Theme.selection),
                style: StrokeStyle(lineWidth: max(2, side * 0.05), lineCap: .round, dash: [side * 0.14, side * 0.12]))
        }
    }

    // MARK: Peças

    /// `angles` são os graus que cada peça ainda tem a girar para chegar à posição atual.
    func drawPieces(_ context: inout GraphicsContext, _ metrics: GridMetrics, angles: [GridPoint: Double] = [:]) {
        let side = metrics.cell
        for cell in state.board.size.points {
            let center = metrics.center(cell)
            var turned = context
            if let angle = angles[cell] {
                turned.translateBy(x: center.x, y: center.y)
                turned.rotate(by: .degrees(angle))
                turned.translateBy(x: -center.x, y: -center.y)
            }
            piece(&turned, cell, center, side)
            // A fonte não gira com a peça.
            if cell == state.board.source { source(&context, center, side) }
        }
    }

    /// Energia se vê pela cor e pela espessura; circuito, pela cor e pelo miolo tracejado.
    private func piece(_ context: inout GraphicsContext, _ cell: GridPoint, _ center: CGPoint, _ side: CGFloat) {
        let piece = state[cell]
        let isPowered = analysis.powered.contains(cell)
        let loop = analysis.loopArms[cell] ?? []
        let color = isPowered ? Self.power : Theme.faintInk
        let width = max(2, side * (isPowered ? 0.24 : 0.13))
        let loopWidth = max(2, side * 0.24)

        for direction in piece.arms where !loop.reaches(direction) {
            context.stroke(arm(direction, center, side), with: .color(color), lineWidth: width)
        }
        for direction in loop.arms {
            context.stroke(arm(direction, center, side), with: .color(Theme.error), lineWidth: loopWidth)
        }
        // O disco do meio arredonda a junção dos braços.
        context.fill(
            circle(center, (loop.isEmpty ? width : loopWidth) / 2),
            with: .color(loop.isEmpty ? color : Theme.error))
        if piece.armCount == 1 {
            context.fill(circle(center, side * (isPowered ? 0.25 : 0.21)), with: .color(color))
        }
        for direction in loop.arms {
            context.stroke(
                arm(direction, center, side), with: .color(Theme.cell),
                style: StrokeStyle(lineWidth: max(1, side * 0.06), dash: [side * 0.11, side * 0.09]))
        }
    }

    private func source(_ context: inout GraphicsContext, _ center: CGPoint, _ side: CGFloat) {
        func square(_ half: CGFloat, radius: CGFloat) -> Path {
            Path(roundedRect: CGRect(x: center.x - half, y: center.y - half, width: half * 2, height: half * 2),
                 cornerRadius: radius)
        }
        context.fill(square(side * 0.25, radius: side * 0.07), with: .color(Theme.ink))
        context.fill(square(side * 0.13, radius: side * 0.03), with: .color(Self.power))
    }

    /// Do centro da casa até o meio do lado, onde encontra o braço da vizinha.
    private func arm(_ direction: GridDirection, _ center: CGPoint, _ side: CGFloat) -> Path {
        let step = GridPoint(0, 0).moved(direction)
        var path = Path()
        path.move(to: center)
        path.addLine(to: CGPoint(
            x: center.x + CGFloat(step.column) * side / 2, y: center.y + CGFloat(step.row) * side / 2))
        return path
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}

/// Uma rede pequena já resolvida.
struct NetArtwork: View {
    private static let state = NetState(rows: ["468", "3bc", "2a9"])!
    private static let analysis = NetAnalysis(of: state)

    var body: some View {
        GeometryReader { proxy in
            let metrics = GridMetrics(
                size: Self.state.board.size,
                fitting: CGSize(width: proxy.size.width * 0.82, height: proxy.size.height * 0.82),
                maximumCell: 64)
            let painter = NetPainter(state: Self.state, analysis: Self.analysis)
            Canvas { context, _ in
                painter.drawGround(&context, metrics)
                painter.drawPieces(&context, metrics)
            }
            .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.backdrop)
        .accessibilityHidden(true)
    }
}
