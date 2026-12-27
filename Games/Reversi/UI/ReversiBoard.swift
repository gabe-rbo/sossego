import ReversiRules
import SuiteCore
import SuiteUI
import SwiftUI

struct ReversiBoard: View {
    let state: ReversiState
    let session: GameSession<ReversiRules>
    let showsTargets: Bool
    let cell: CGFloat

    /// Até onde a partida tinha ido no desenho anterior. Só uma jogada nova vira peças; desfazer não.
    @State private var seenMoves: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(state: ReversiState, session: GameSession<ReversiRules>, showsTargets: Bool, cell: CGFloat) {
        self.state = state
        self.session = session
        self.showsTargets = showsTargets
        self.cell = cell
        _seenMoves = State(initialValue: session.match?.cursor ?? 0)
    }

    private var position: ReversiPosition { state.position }
    private var canPlay: Bool {
        session.acceptsInput && position.colorToMove.seat != state.computerSeat
    }

    var body: some View {
        let legal: Set<GridPoint> = canPlay ? Set(position.legalPoints) : []
        let moves = session.match?.cursor ?? 0
        let isNewMove = moves > seenMoves
        GridBoard(
            size: position.size,
            maximumCell: cell,
            label: { label(for: $0, legal: legal) },
            onPointer: { event in
                guard event.button == .primary, event.phase == .began, let point = event.cell else { return }
                session.play(point)
            },
            onKey: { point, press in
                guard press.key == .space else { return false }
                if press.phase == .down { session.play(point) }
                return true
            },
            draw: { context, metrics in draw(&context, metrics, legal: showsTargets ? legal : []) },
            overlay: { discs($0, animates: isNewMove && !reduceMotion) })
            .frame(width: cell * CGFloat(position.side), height: cell * CGFloat(position.side))
            .onChange(of: moves) { seenMoves = moves }
    }

    private func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics, legal: Set<GridPoint>) {
        let bounds = CGRect(origin: .zero, size: metrics.boardSize)
        context.fill(Path(bounds), with: .color(ReversiStyle.board))
        if let last = state.lastMove {
            context.fill(Path(metrics.rect(last)), with: .color(ReversiStyle.lastSquare.opacity(0.6)))
        }
        var lines = Path()
        for index in 0...position.side {
            let offset = CGFloat(index) * metrics.cell
            lines.move(to: CGPoint(x: offset, y: 0))
            lines.addLine(to: CGPoint(x: offset, y: bounds.height))
            lines.move(to: CGPoint(x: 0, y: offset))
            lines.addLine(to: CGPoint(x: bounds.width, y: offset))
        }
        context.stroke(lines, with: .color(ReversiStyle.boardLine), lineWidth: max(1, metrics.cell * 0.025))
        drawCoordinates(&context, metrics)
        for point in legal {
            let inset = metrics.cell * 0.4
            context.fill(Path(ellipseIn: metrics.rect(point).insetBy(dx: inset, dy: inset)),
                         with: .color(ReversiStyle.onBoard.opacity(0.5)))
        }
    }

    /// Letras e números discretos nas bordas, para ler a lista de jogadas.
    private func drawCoordinates(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        let font = Font.system(size: max(10, metrics.cell * 0.14), weight: .semibold, design: .rounded)
        let margin = metrics.cell * 0.05
        for index in 0..<position.side {
            let name = GridPoint(index, index).reversiName
            let left = metrics.rect(GridPoint(index, 0))
            context.draw(
                Text(String(name.dropFirst())).font(font).foregroundStyle(ReversiStyle.onBoard.opacity(0.75)),
                at: CGPoint(x: left.minX + margin, y: left.minY + margin), anchor: .topLeading)
            let bottom = metrics.rect(GridPoint(position.side - 1, index))
            context.draw(
                Text(String(name.prefix(1))).font(font).foregroundStyle(ReversiStyle.onBoard.opacity(0.75)),
                at: CGPoint(x: bottom.maxX - margin, y: bottom.maxY - margin), anchor: .bottomTrailing)
        }
    }

    private func discs(_ metrics: GridMetrics, animates: Bool) -> some View {
        let flips = Set(state.lastFlips)
        return ZStack(alignment: .topLeading) {
            ForEach(metrics.size.points.filter { position.color(at: $0) != nil }, id: \.self) { point in
                let color = position.color(at: point)!
                ZStack {
                    ReversiFlippingDisc(color: color)
                        .animation(animates && flips.contains(point) ? .easeInOut(duration: 0.38) : nil, value: color)
                    if state.lastMove == point {
                        Circle().fill(ReversiStyle.lastMark)
                            .frame(width: metrics.cell * 0.18, height: metrics.cell * 0.18)
                    }
                }
                .frame(width: metrics.cell, height: metrics.cell)
                .position(metrics.center(point))
            }
        }
        .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
    }

    private func label(for point: GridPoint, legal: Set<GridPoint>) -> String {
        var parts = [point.reversiName]
        switch position.color(at: point) {
        case .black: parts.append("peça preta")
        case .white: parts.append("peça branca")
        case nil: parts.append("vazia")
        }
        if state.lastMove == point { parts.append("última jogada") }
        if state.lastFlips.contains(point) { parts.append("acabou de virar") }
        if legal.contains(point) { parts.append("pode jogar") }
        return parts.joined(separator: ", ")
    }
}
