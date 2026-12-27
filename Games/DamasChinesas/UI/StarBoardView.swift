import DamasChinesasRules
import SuiteCore
import SuiteUI
import SwiftUI

/// A estrela com mouse, teclado e VoiceOver.
struct StarBoardView: View {
    let state: StarState
    let session: GameSession<DamasChinesasRules>

    @State private var selected: Int?
    @State private var hover: Int?
    /// Onde o botão do mouse desceu, para distinguir clique de arrasto.
    @State private var pressed: Int?
    @State private var cursor = Star.hole(at: Star.places[Star.count / 2])!
    @State private var isCursorVisible = false
    /// De 0 a 1 enquanto a última peça anda.
    @State private var progress: CGFloat = 1
    @FocusState private var isFocused: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var canPlay: Bool {
        isEnabled && session.acceptsInput && state.ending == nil
            && (state.options.opponent.level == nil || state.turn == state.viewer)
    }

    var body: some View {
        // Em um Mac só, a vista não gira a cada vez.
        GeometryReader { proxy in
            let geometry = StarGeometry(fitting: proxy.size, point: state.point(of: state.viewer))
            let targets = selected.map { canPlay ? state.destinations(from: $0) : HoleSet() } ?? HoleSet()
            ZStack(alignment: .topLeading) {
                StarFloor(geometry: geometry, corners: corners).equatable()
                Canvas { context, _ in drawPieces(&context, geometry, targets) }
                    .accessibilityLabel("Tabuleiro")
                    .accessibilityChildren { accessibleHoles(geometry, targets) }
                if let last = state.lastMove {
                    StarBall(seat: last.seat)
                        .frame(width: geometry.ball, height: geometry.ball)
                        .scaleEffect(selected == last.path.last ? 1.12 : 1)
                        .modifier(Walk(path: last.path.map(geometry.center), progress: progress))
                }
                Canvas { context, _ in drawMarks(&context, geometry, targets) }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                let hole: Int? = if case .active(let location) = phase { geometry.hole(at: location) } else { nil }
                if hole != hover { hover = hole }
            }
            .gesture(gesture(geometry))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handleKey)
        .onAppear { isFocused = true }
        .onChange(of: state.moveCount) { old, new in
            selected = nil
            animate(isForward: new == old + 1)
        }
    }

    // MARK: Jogar

    private func tap(_ hole: Int?) {
        guard canPlay, let hole else { return selected = nil }
        if let from = selected, state.destinations(from: from).contains(hole) {
            session.play(.init(from: from, to: hole))
        } else if state.seat(at: hole) == state.turn, hole != selected {
            selected = hole
        } else {
            selected = nil
        }
    }

    /// Clicar na peça e no destino, ou arrastar de um ao outro.
    private func gesture(_ geometry: StarGeometry) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                let hole = geometry.hole(at: drag.location)
                if hole != hover { hover = hole }
                guard pressed == nil else { return }
                isFocused = true
                isCursorVisible = false
                pressed = geometry.hole(at: drag.startLocation) ?? -1
                if let hole = geometry.hole(at: drag.startLocation) { cursor = hole }
                tap(geometry.hole(at: drag.startLocation))
            }
            .onEnded { drag in
                let hole = geometry.hole(at: drag.location)
                if let hole, hole != pressed, selected == pressed, let from = selected, state.destinations(from: from).contains(hole) {
                    tap(hole)
                }
                pressed = nil
            }
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        // Com a partida encerrada, Return fica para o botão "Jogar de novo".
        guard state.ending == nil, press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        let step: (row: Int, column: Int)? = switch press.key {
        case .upArrow: (-1, 0)
        case .downArrow: (1, 0)
        case .leftArrow: (0, -2)
        case .rightArrow: (0, 2)
        default: nil
        }
        if let step {
            // O primeiro toque só mostra onde o cursor está.
            if isCursorVisible { move(step) }
            isCursorVisible = true
            hover = nil
            return .handled
        }
        switch press.key {
        case .space, .return:
            // Segurar a tecla não joga várias vezes.
            if press.phase == .down {
                if isCursorVisible { tap(cursor) } else { isCursorVisible = true }
            }
            return .handled
        case .escape:
            guard selected != nil else { return .ignored }
            selected = nil
            return .handled
        default: return .ignored
        }
    }

    /// Para os lados, a vizinha; para cima e para baixo, a casa mais próxima da outra linha.
    private func move(_ step: (row: Int, column: Int)) {
        let geometry = StarGeometry(fitting: .zero, point: state.point(of: state.viewer))
        let here = geometry.place(cursor)
        let options = (0..<Star.count).filter { geometry.place($0).row == here.row + step.row && $0 != cursor }
        if step.row == 0 {
            if let next = options.first(where: { geometry.place($0).column == here.column + step.column }) { cursor = next }
            return
        }
        // Em empate, as linhas pares vão para um lado e as ímpares para o outro: subir em linha reta.
        func cost(_ hole: Int) -> Int {
            let place = geometry.place(hole)
            return 4 * abs(place.column - here.column) + (here.row.isMultiple(of: 2) == (place.column > here.column) ? 0 : 1)
        }
        if let next = options.min(by: { cost($0) < cost($1) }) { cursor = next }
    }

    // MARK: Movimento

    private func animate(isForward: Bool) {
        guard isForward, !reduceMotion, let last = state.lastMove else { return progress = 1 }
        progress = 0
        withAnimation(.linear(duration: min(0.6, 0.12 + 0.12 * Double(last.path.count - 1)))) { progress = 1 }
    }

    // MARK: Desenho

    private var corners: [Int: Int] {
        Dictionary(uniqueKeysWithValues: (0..<state.players).map { (state.point(of: $0), $0) })
    }

    private func drawPieces(_ context: inout GraphicsContext, _ geometry: StarGeometry, _ targets: HoleSet) {
        drawTraces(&context, geometry)
        for seat in 0..<state.players {
            for hole in state.pieces[seat] where hole != state.lastMove?.path.last {
                let side = geometry.ball * (hole == selected ? 1.12 : 1)
                StarStyle.draw(&context, seat: seat, in: geometry.rect(hole, side: side))
            }
        }
    }

    /// O que cada um fez desde a sua última vez: o caminho e a casa de onde saiu.
    private func drawTraces(_ context: inout GraphicsContext, _ geometry: StarGeometry) {
        guard let match = session.match, match.cursor > 0 else { return }
        for index in max(1, match.cursor - state.players + 1)...match.cursor {
            guard let trace = match.state(after: index).lastMove else { continue }
            var path = Path()
            path.addLines(trace.path.map(geometry.center))
            let isLast = index == match.cursor
            context.stroke(path, with: .color(StarStyle.trace.opacity(isLast ? 0.55 : 0.25)),
                           style: StrokeStyle(lineWidth: max(1.5, geometry.spacing * 0.07), lineCap: .round, lineJoin: .round))
            if let from = trace.path.first, state.seat(at: from) == nil {
                context.stroke(Path(ellipseIn: geometry.rect(from, side: geometry.ball * 0.8)),
                               with: .color(StarStyle.looks[trace.seat].color.opacity(isLast ? 1 : 0.6)), lineWidth: max(2, geometry.spacing * 0.08))
            }
        }
    }

    private func drawMarks(_ context: inout GraphicsContext, _ geometry: StarGeometry, _ targets: HoleSet) {
        let line = max(2, geometry.spacing * 0.08)
        if canPlay, selected == nil, let hover, state.seat(at: hover) == state.turn {
            context.stroke(Path(ellipseIn: geometry.rect(hover, side: geometry.ball * 1.08)), with: .color(Theme.selection.opacity(0.6)), lineWidth: line)
        }
        if let selected {
            context.stroke(Path(ellipseIn: geometry.rect(selected, side: geometry.ball * 1.2)), with: .color(Theme.selection), lineWidth: line)
            // O caminho até a casa apontada.
            let aim = isCursorVisible && isFocused ? cursor : hover
            if let aim, targets.contains(aim), let trace = state.path(from: selected, to: aim) {
                var path = Path()
                path.addLines(trace.path.map(geometry.center))
                context.stroke(path, with: .color(Theme.selection), style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round, dash: [1, line * 2]))
            }
        }
        for hole in targets {
            context.fill(Path(ellipseIn: geometry.rect(hole, side: geometry.spacing * 0.36)), with: .color(Theme.selection))
        }
        if isCursorVisible, isFocused, state.ending == nil {
            context.stroke(Path(ellipseIn: geometry.rect(cursor, side: geometry.spacing * 0.98)), with: .color(Theme.selection), lineWidth: max(3, line))
        }
    }

    // MARK: VoiceOver

    private func accessibleHoles(_ geometry: StarGeometry, _ targets: HoleSet) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(0..<Star.count, id: \.self) { hole in
                Rectangle()
                    .frame(width: geometry.spacing * 0.9, height: geometry.spacing * 0.9)
                    .accessibilityLabel(label(for: hole, geometry, targets))
                    .accessibilityAction { tap(hole) }
                    // Por último: `position` ocupa a área toda, e o quadro do VoiceOver seria o do tabuleiro.
                    .position(geometry.center(hole))
            }
        }
    }

    private func label(for hole: Int, _ geometry: StarGeometry, _ targets: HoleSet) -> String {
        let row = geometry.place(hole).row
        let place = (0..<Star.count).filter { geometry.place($0).row == row }
            .sorted { geometry.place($0).column < geometry.place($1).column }.firstIndex(of: hole)! + 1
        var parts = ["linha \(row + 9), casa \(place)"]
        parts.append(state.seat(at: hole).map { "peça das \(StarStyle.looks[$0].name)" } ?? "vazia")
        if selected == hole { parts.append("escolhida") }
        if targets.contains(hole) { parts.append("pode ir para cá") }
        if state.lastMove?.path.last == hole { parts.append("última jogada") }
        return parts.joined(separator: ", ")
    }
}

/// Leva uma peça pelas casas do caminho, com um pequeno arco em cada pulo.
private struct Walk: ViewModifier, @MainActor Animatable {
    let path: [CGPoint]
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let legs = CGFloat(path.count - 1)
        let along = min(max(progress, 0), 1) * legs
        let leg = min(Int(along), path.count - 2)
        let part = along - CGFloat(leg), a = path[leg], b = path[leg + 1]
        let lift = 4 * part * (1 - part)
        content
            .scaleEffect(1 + 0.18 * lift)
            .position(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part - 0.12 * lift * hypot(b.x - a.x, b.y - a.y))
    }
}

/// A madeira, as pontas coloridas e as casas: só muda com o tamanho.
private struct StarFloor: View, Equatable {
    let geometry: StarGeometry
    /// De quem é cada ponta ocupada no começo.
    let corners: [Int: Int]

    var body: some View {
        Canvas { context, _ in
            let outline = geometry.outline
            context.fill(outline, with: .color(StarStyle.board))
            context.stroke(outline, with: .color(StarStyle.edge), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            // O fundo diz quem sai da ponta; o contorno, quem vai chegar a ela.
            for (point, seat) in corners.sorted(by: { $0.key < $1.key }) {
                let color = StarStyle.looks[seat].color
                context.fill(geometry.tip(point), with: .color(color.opacity(0.28)))
                context.stroke(geometry.tip((point + 3) % Star.points), with: .color(color), lineWidth: max(1.5, geometry.spacing * 0.06))
            }
            for hole in 0..<Star.count {
                let circle = Path(ellipseIn: geometry.rect(hole, side: geometry.spacing * 0.42))
                context.fill(circle, with: .color(StarStyle.hole))
                context.stroke(circle, with: .color(StarStyle.holeEdge), lineWidth: 1)
            }
        }
        .accessibilityHidden(true)
    }
}
