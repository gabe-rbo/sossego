import SuiteCore
import SuiteUI
import SwiftUI
import TrilhaRules

struct TrilhaBoard: View {
    let state: TrilhaState
    let session: GameSession<TrilhaRules>
    let choice: TrilhaChoice
    let cell: CGFloat

    @State private var pressed: TrilhaPoint?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Onde ficam as letras e os números, em volta das casas.
    static func margin(_ cell: CGFloat) -> CGFloat { max(12, cell * 0.24).rounded() }

    private static let size = GridSize(rows: 7, columns: 7)

    private var position: TrilhaPosition { state.position }
    private var canPlay: Bool {
        state.ending == nil && session.acceptsInput && position.colorToMove.seat != state.computerSeat
    }

    var body: some View {
        let moves = session.match?.cursor ?? 0
        let removable = choice.removable(in: state)
        let targets: Set<TrilhaPoint> = choice.selected.map { from in
            Set(state.legalMoves.filter { $0.from == from }.map(\.to))
        } ?? []
        GridBoard(
            size: Self.size,
            maximumCell: cell,
            label: { label(for: $0, removable: removable, targets: targets) },
            onPointer: handle,
            onKey: { grid, press in
                if press.key == .escape, choice.selected != nil || choice.closing != nil {
                    choice.clear()
                    return true
                }
                guard press.key == .space else { return false }
                if press.phase == .down, let point = TrilhaPoint(grid) { tap(point) }
                return true
            },
            draw: { context, metrics in draw(&context, metrics) },
            overlay: { metrics in
                ZStack(alignment: .topLeading) {
                    stones(metrics, removable: removable, moves: moves)
                    Canvas { context, _ in marks(&context, metrics, removable: removable, targets: targets) }
                }
                .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
            })
            .roundCursor(size: 0.96)
            .frame(width: cell * 7, height: cell * 7)
            .padding(Self.margin(cell))
            .background {
                Canvas { context, size in drawCoordinates(&context, size) }
                    .background(TrilhaStyle.board, in: .rect(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(TrilhaStyle.edge, lineWidth: 1.5))
            }
            // Desfazer, refazer ou a jogada do outro lado cancelam o que estava pela metade.
            .onChange(of: moves) { choice.clear() }
    }

    // MARK: Jogar

    private func tap(_ point: TrilhaPoint) {
        guard canPlay, let move = choice.tap(point, in: state) else { return }
        session.play(move)
    }

    /// Clicar na peça e no destino, ou arrastar de um ao outro.
    private func handle(_ event: GridPointerEvent) {
        guard event.button == .primary else { return }
        let point = event.cell.flatMap { TrilhaPoint($0) }
        switch event.phase {
        case .began:
            pressed = point
            if let point { tap(point) } else { choice.selected = nil }
        case .moved: break
        case .ended:
            if let point, point != pressed, choice.selected == pressed, pressed != nil { tap(point) }
            pressed = nil
        }
    }

    // MARK: Desenho

    private func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics) {
        // A trilha que acabou de ser fechada brilha atrás das peças.
        if choice.closing == nil, let last = state.lastMove, !last.captures.isEmpty {
            glow(&context, metrics, through: last.to, of: position.colorToMove.opposite)
        }
        TrilhaStyle.drawLines(&context, cell: metrics.cell, hasDiagonals: position.rules.hasDiagonals)
    }

    /// Letras e números na margem, para ler a lista de jogadas.
    private func drawCoordinates(_ context: inout GraphicsContext, _ size: CGSize) {
        let font = Font.system(size: max(10, cell * 0.19), weight: .medium, design: .rounded)
        let margin = Self.margin(cell)
        for index in 0..<7 {
            let along = margin + (CGFloat(index) + 0.5) * cell
            for (text, x, y) in [
                (String(TrilhaPoint.columnName(index)), along, size.height - margin * 0.55), ("\(7 - index)", margin * 0.55, along),
            ] {
                context.draw(Text(text).font(font).foregroundStyle(TrilhaStyle.line), at: CGPoint(x: x, y: y))
            }
        }
    }

    private func glow(_ context: inout GraphicsContext, _ metrics: GridMetrics, through point: TrilhaPoint, of color: TrilhaColor) {
        for line in TrilhaPosition.lines(hasDiagonals: position.rules.hasDiagonals)
        where line.contains(point) && line.allSatisfy({ position.color(at: $0) == color }) {
            var path = Path()
            path.addLines(line.map { metrics.center($0.grid) })
            context.stroke(path, with: .color(TrilhaStyle.mill.opacity(0.75)),
                           style: StrokeStyle(lineWidth: metrics.cell * 0.36, lineCap: .round, lineJoin: .round))
        }
    }

    private func stones(_ metrics: GridMetrics, removable: Set<TrilhaPoint>, moves: Int) -> some View {
        let taken = choice.closing?.taken ?? []
        return ZStack(alignment: .topLeading) {
            ForEach(trilhaStones(session.match, closing: choice.closing)) { stone in
                TrilhaPieceView(color: stone.color)
                    .opacity(taken.contains(stone.point) ? 0.3 : 1)
                    .frame(width: metrics.cell * 0.88, height: metrics.cell * 0.88)
                    .scaleEffect(choice.selected == stone.point ? 1.1 : 1)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                    .position(metrics.center(stone.point.grid))
            }
        }
        .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: moves)
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: choice.closing)
        .animation(reduceMotion ? nil : .snappy(duration: 0.12), value: choice.selected)
    }

    private func marks(
        _ context: inout GraphicsContext, _ metrics: GridMetrics, removable: Set<TrilhaPoint>, targets: Set<TrilhaPoint>
    ) {
        let cell = metrics.cell
        func ring(_ point: TrilhaPoint, _ inset: CGFloat, _ color: Color, _ width: CGFloat) {
            context.stroke(Path(ellipseIn: metrics.rect(point.grid).insetBy(dx: cell * inset, dy: cell * inset)),
                           with: .color(color), lineWidth: max(2, cell * width))
        }
        for point in targets {
            context.fill(Path(ellipseIn: metrics.rect(point.grid).insetBy(dx: cell * 0.34, dy: cell * 0.34)),
                         with: .color(Theme.selection))
        }
        if let selected = choice.selected { ring(selected, 0.02, Theme.selection, 0.06) }
        for point in removable {
            ring(point, 0.03, Theme.error, 0.06)
            cross(&context, metrics.center(point.grid), cell * 0.13, Theme.error, max(2, cell * 0.06))
        }
        guard choice.closing == nil, let last = state.lastMove else { return }
        context.fill(Path(ellipseIn: metrics.rect(last.to.grid).insetBy(dx: cell * 0.42, dy: cell * 0.42)),
                     with: .color(TrilhaStyle.mark))
        if let from = last.from, position.color(at: from) == nil { ring(from, 0.3, TrilhaStyle.mark.opacity(0.8), 0.035) }
        // Onde estavam as peças tiradas.
        for point in last.captures where position.color(at: point) == nil && !targets.contains(point) {
            cross(&context, metrics.center(point.grid), cell * 0.17, TrilhaStyle.mark, max(2, cell * 0.06))
        }
    }

    private func cross(_ context: inout GraphicsContext, _ center: CGPoint, _ reach: CGFloat, _ color: Color, _ width: CGFloat) {
        var path = Path()
        for sign in [CGFloat(1), -1] {
            path.move(to: CGPoint(x: center.x - reach, y: center.y - sign * reach))
            path.addLine(to: CGPoint(x: center.x + reach, y: center.y + sign * reach))
        }
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    private func label(for grid: GridPoint, removable: Set<TrilhaPoint>, targets: Set<TrilhaPoint>) -> String {
        guard let point = TrilhaPoint(grid) else { return "fora das linhas" }
        var parts = [point.name]
        switch position.color(at: point) {
        case .white: parts.append("peça branca")
        case .black: parts.append("peça preta")
        case nil: parts.append(choice.closing?.to == point ? "sua peça, que fechou trilha" : "vazio")
        }
        if choice.selected == point { parts.append("escolhida") }
        if targets.contains(point) { parts.append("pode ir para cá") }
        if removable.contains(point) { parts.append("pode ser tirada") }
        if let color = position.color(at: point), position.millPoints(color).contains(point) { parts.append("em trilha") }
        if state.lastMove?.to == point { parts.append("última jogada") }
        return parts.joined(separator: ", ")
    }
}
