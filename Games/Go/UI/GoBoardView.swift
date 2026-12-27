import GoRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Casa sob o ponteiro. Só a sombra da pedra lê, então mover o mouse não redesenha o tabuleiro.
@MainActor @Observable private final class GoHover {
    var point: GridPoint?
}

private struct GoRejection: Equatable {
    let point: GridPoint
    let color: GoColor
    let reason: String
    let id: Int
}

struct GoBoardView: View {
    let state: GoState
    let session: GameSession<GoRules>
    let showsDanger: Bool
    let canMove: Bool
    let cell: CGFloat
    let margin: CGFloat
    @Binding var confirmsResign: Bool

    @State private var hover = GoHover()
    @State private var rejection: GoRejection?
    @State private var rejections = 0
    @State private var captured: [GridPoint] = []
    @State private var capturedColor = GoColor.black
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var side: Int { state.board.side }

    var body: some View {
        let length = cell * CGFloat(side)
        let owners = state.phase == .playing || state.resigned != nil ? [] : state.owners()
        let danger = showsDanger && state.phase == .playing ? stonesInDanger() : []
        ZStack {
            frame(length: length + 2 * margin)
            GridBoard(
                size: state.board.size,
                maximumCell: cell,
                label: { label(for: $0, owners: owners, danger: danger) },
                onPointer: { event in
                    guard event.button == .primary, event.phase == .began, let point = event.cell else { return }
                    act(at: point)
                },
                onKey: handle,
                draw: { context, metrics in draw(&context, metrics, owners: owners, danger: danger) },
                overlay: { effects($0) })
                .roundCursor(size: 0.9)
                .frame(width: length, height: length)
                .onContinuousHover { phase in
                    guard case .active(let location) = phase else { return hover.point = nil }
                    let point = GridMetrics(size: state.board.size, fitting: CGSize(width: length, height: length),
                                            maximumCell: cell).point(at: location)
                    if hover.point != point { hover.point = point }
                }
        }
        .overlay(alignment: noticeAlignment) { notice }
        .onChange(of: state) { old, new in
            rejection = nil
            // Só uma pedra nova faz as capturadas sumirem aos poucos; desfazer não.
            guard new.moveCount == old.moveCount + 1, !reduceMotion else { return captured = [] }
            captured = old.board.size.points.filter { old.board.color(at: $0) != nil && new.board.color(at: $0) == nil }
            capturedColor = new.turn
        }
        .task(id: rejection?.id) {
            guard rejection != nil else { return }
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { rejection = nil }
        }
    }

    // MARK: Jogar

    private func act(at point: GridPoint) {
        switch state.phase {
        case .playing:
            guard canMove, state.board.color(at: point) == nil, !session.play(.play(point)) else { return }
            let reason = state.isRepetition(at: point) ? "Repetiria a posição" : "Sem liberdades"
            rejections += 1
            rejection = GoRejection(point: point, color: state.turn, reason: reason, id: rejections)
            AccessibilityNotification.Announcement(reason).post()
        case .counting:
            if state.board.color(at: point) != nil { session.play(.toggleDead(point)) }
        case .over:
            break
        }
    }

    private func handle(_ cursor: GridPoint, _ press: KeyPress) -> Bool {
        let down = press.phase == .down
        switch (press.key, press.characters.lowercased()) {
        case (.space, _):
            if down { act(at: cursor) }
        case (.return, _) where state.phase == .counting:
            if down { session.play(.accept) }
        case (_, "c") where state.phase == .counting && press.modifiers.isEmpty:
            if down { session.play(.resume) }
        case (_, "p") where state.phase == .playing && press.modifiers.isEmpty:
            if down, canMove { session.play(.pass) }
        case (_, "d") where state.phase == .playing && press.modifiers.isEmpty:
            if down, canMove { confirmsResign = true }
        default:
            return false
        }
        return true
    }

    // MARK: Desenho

    /// A madeira e as coordenadas.
    private func frame(length: CGFloat) -> some View {
        Canvas { context, size in
            let wood = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 8)
            context.fill(wood, with: .color(GoStyle.wood))
            context.stroke(wood, with: .color(GoStyle.woodEdge), lineWidth: 1.5)
            let font = Font.system(size: min(13, max(8.5, cell * 0.24)), weight: .semibold, design: .rounded)
            for index in 0..<side {
                let offset = margin + (CGFloat(index) + 0.5) * cell
                context.draw(Text(GoText.column(index)).font(font).foregroundStyle(GoStyle.onWood),
                             at: CGPoint(x: offset, y: size.height - margin / 2))
                context.draw(Text("\(side - index)").font(font).foregroundStyle(GoStyle.onWood),
                             at: CGPoint(x: margin / 2, y: offset))
            }
        }
        .frame(width: length, height: length)
        .accessibilityHidden(true)
    }

    private func draw(_ context: inout GraphicsContext, _ metrics: GridMetrics, owners: [GoColor?],
                      danger: Set<GridPoint>) {
        let first = metrics.cell / 2, last = metrics.boardSize.width - first
        var lines = Path()
        for index in 0..<side {
            let offset = first + CGFloat(index) * metrics.cell
            lines.move(to: CGPoint(x: first, y: offset))
            lines.addLine(to: CGPoint(x: last, y: offset))
            lines.move(to: CGPoint(x: offset, y: first))
            lines.addLine(to: CGPoint(x: offset, y: last))
        }
        context.stroke(lines, with: .color(GoStyle.line), style: StrokeStyle(lineWidth: 1, lineCap: .square))
        let star = max(2.5, metrics.cell * 0.09)
        for point in GoRules.starPoints(side: side) {
            let center = metrics.center(point)
            context.fill(Path(ellipseIn: CGRect(x: center.x - star, y: center.y - star, width: 2 * star,
                                                height: 2 * star)), with: .color(GoStyle.line))
        }
        for point in metrics.size.points {
            let color = state.board.color(at: point)
            let isDead = state.dead.contains(point)
            if let color {
                var faded = context
                if isDead { faded.opacity = 0.42 }
                GoStyle.draw(&faded, color, in: metrics.rect(point))
                if danger.contains(point) {
                    let ring = metrics.rect(point).insetBy(dx: metrics.cell * 0.2, dy: metrics.cell * 0.2)
                    context.stroke(Path(ellipseIn: ring), with: .color(color == .black ? GoStyle.dangerOnBlack : GoStyle.dangerOnWhite),
                                   style: StrokeStyle(lineWidth: max(1.5, metrics.cell * 0.06),
                                                      dash: [max(2, metrics.cell * 0.12)]))
                }
            }
            if !owners.isEmpty, color == nil || isDead, let owner = owners[metrics.size.index(point)] {
                GoStyle.drawTerritory(&context, owner, at: metrics.center(point), cell: metrics.cell)
            }
        }
        if let last = state.lastMove {
            let inset = metrics.cell * 0.37
            context.fill(Path(ellipseIn: metrics.rect(last).insetBy(dx: inset, dy: inset)),
                         with: .color(GoStyle.lastMark))
        }
    }

    private func stonesInDanger() -> Set<GridPoint> {
        var seen: Set<GridPoint> = [], danger: Set<GridPoint> = []
        for point in state.board.size.points where state.board.color(at: point) != nil && !seen.contains(point) {
            let group = state.board.group(at: point)
            seen.formUnion(group)
            if state.board.liberties(of: group) == 1 { danger.formUnion(group) }
        }
        return danger
    }

    // MARK: Sombra e efeitos

    private func effects(_ metrics: GridMetrics) -> some View {
        ZStack(alignment: .topLeading) {
            GoGhost(state: state, hover: hover, isActive: canMove, metrics: metrics)
            ForEach(captured, id: \.self) { point in
                GoFadingStone(color: capturedColor)
                    .frame(width: metrics.cell, height: metrics.cell)
                    .position(metrics.center(point))
                    .id("\(state.moveCount)-\(point.row)-\(point.column)")
            }
            if let rejection {
                GoRejectedStone(color: rejection.color, amplitude: reduceMotion ? 0 : max(2, metrics.cell * 0.1))
                    .frame(width: metrics.cell, height: metrics.cell)
                    .position(metrics.center(rejection.point))
                    .id(rejection.id)
            }
        }
        .frame(width: metrics.boardSize.width, height: metrics.boardSize.height)
    }

    /// O aviso fica do lado oposto ao ponto recusado, para não cobri-lo.
    private var noticeAlignment: Alignment { (rejection?.point.row ?? side) < side / 2 ? .bottom : .top }

    @ViewBuilder private var notice: some View {
        if let rejection {
            Label(rejection.reason, systemImage: "nosign")
                .font(.callout.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Theme.cell, in: .capsule)
                .overlay(Capsule().strokeBorder(Theme.error, lineWidth: 1.5))
                .padding(margin + 4)
                .allowsHitTesting(false)
        }
    }

    private func label(for point: GridPoint, owners: [GoColor?], danger: Set<GridPoint>) -> String {
        var parts = [GoText.name(point, side: side)]
        let color = state.board.color(at: point)
        switch color {
        case .black: parts.append("pedra preta")
        case .white: parts.append("pedra branca")
        case nil: parts.append("vazio")
        }
        if state.dead.contains(point) { parts.append("morta") }
        if danger.contains(point) { parts.append("em perigo") }
        if state.lastMove == point { parts.append("última jogada") }
        if !owners.isEmpty, color == nil, let owner = owners[state.board.size.index(point)] {
            parts.append("território das \(owner.name.lowercased())")
        }
        return parts.joined(separator: ", ")
    }
}

private struct GoGhost: View {
    let state: GoState
    let hover: GoHover
    let isActive: Bool
    let metrics: GridMetrics

    var body: some View {
        if isActive, let point = hover.point, metrics.size.contains(point), state.canPlay(at: point) {
            GoStoneView(color: state.turn)
                .frame(width: metrics.cell, height: metrics.cell)
                .opacity(0.5)
                .position(metrics.center(point))
        }
    }
}

private struct GoFadingStone: View {
    let color: GoColor
    @State private var isGone = false

    var body: some View {
        GoStoneView(color: color)
            .scaleEffect(isGone ? 0.55 : 1)
            .opacity(isGone ? 0 : 0.9)
            .onAppear { withAnimation(.easeOut(duration: 0.35)) { isGone = true } }
    }
}

private struct GoRejectedStone: View {
    let color: GoColor
    let amplitude: CGFloat
    @State private var progress: CGFloat = 0

    var body: some View {
        ZStack {
            GoStoneView(color: color).opacity(0.4)
            Image(systemName: "xmark").resizable().fontWeight(.bold).scaleEffect(0.45).foregroundStyle(GoStyle.rejected)
        }
        .modifier(GoShake(amplitude: amplitude, progress: progress))
        .onAppear { withAnimation(.linear(duration: 0.32)) { progress = 1 } }
    }
}

private struct GoShake: GeometryEffect {
    let amplitude: CGFloat
    nonisolated var progress: CGFloat

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: sin(progress * .pi * 6) * amplitude, y: 0))
    }
}
