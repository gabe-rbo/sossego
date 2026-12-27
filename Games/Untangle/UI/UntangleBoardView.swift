import SuiteCore
import SuiteUI
import SwiftUI
import UntangleRules

/// A mesa com os pontos. O ponto no ar vive aqui: só vira jogada ao ser solto, para desfazer de uma vez.
struct UntangleBoardView: View {
    let state: UntangleState
    let hint: UntangleHint?
    let session: GameSession<UntangleRules>
    let requestHint: () -> Void

    @State private var selected: Int?
    /// Onde está o ponto escolhido enquanto não é solto.
    @State private var held: UntanglePoint?
    /// Do ponteiro ao centro do ponto, para ele não pular ao ser pego.
    @State private var grip: CGSize?
    /// Depois de Esc, o resto do arrasto não vale mais.
    @State private var isCancelled = false
    @FocusState private var isFocused: Bool

    private var points: [UntanglePoint] {
        var points = state.points
        if let selected, let held, points.indices.contains(selected) { points[selected] = held }
        return points
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = UntangleLayout(fitting: proxy.size)
            let painter = UntanglePainter(
                board: state.board, points: points, layout: layout, selected: selected, isHolding: held != nil, hint: hint)

            Canvas { context, _ in painter.draw(&context) }
                .frame(width: layout.size.width, height: layout.size.height)
                .background(Theme.cell, in: .rect(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
                .contentShape(.rect)
                .gesture(drag(layout))
                .accessibilityLabel("Mesa de Desembaraçar")
                .accessibilityChildren { accessibleElements(layout) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear { isFocused = true }
        .onChange(of: state.board) {
            selected = nil
            isFocused = true
        }
        // Desfazer ou começar outra partida com um ponto no ar: ele não tem mais para onde voltar.
        .onChange(of: state) {
            if held != nil { cancel() }
        }
        .onChange(of: session.acceptsInput) { _, accepts in
            if !accepts { selected = nil }
        }
        // A dica leva o olhar para o ponto de que ela fala.
        .onChange(of: hint) { _, hint in
            guard let hint else { return }
            if held != nil { cancel() }
            selected = hint.move.point
        }
    }

    // MARK: Ponteiro

    private func drag(_ layout: UntangleLayout) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard session.acceptsInput, !isCancelled else { return }
                if grip == nil {
                    isFocused = true
                    held = nil
                    selected = point(near: value.startLocation, layout)
                    let center = selected.map { layout.location(state.points[$0]) } ?? value.startLocation
                    grip = CGSize(width: center.x - value.startLocation.x, height: center.y - value.startLocation.y)
                }
                // Um clique que treme não tira o ponto do lugar.
                let isMoving = held != nil || hypot(value.translation.width, value.translation.height) >= 3
                if selected != nil, isMoving, let grip {
                    held = layout.place(at: CGPoint(x: value.location.x + grip.width, y: value.location.y + grip.height))
                }
            }
            .onEnded { _ in
                if !isCancelled { drop() }
                grip = nil
                isCancelled = false
            }
    }

    /// O ponto mais perto do ponteiro, com uma folga generosa.
    private func point(near location: CGPoint, _ layout: UntangleLayout) -> Int? {
        func gap(_ index: Int) -> Double {
            let place = layout.location(state.points[index])
            return hypot(place.x - location.x, place.y - location.y)
        }
        return state.points.indices.min { gap($0) < gap($1) }.flatMap { gap($0) <= max(18, layout.radius * 2) ? $0 : nil }
    }

    private func drop() {
        if let selected, let held { session.play(UntangleMove(selected, to: held)) }
        held = nil
    }

    private func cancel() {
        held = nil
        if grip != nil { isCancelled = true }
    }

    // MARK: Teclado

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        let step = press.modifiers.contains(.shift) ? 10 : 50
        switch press.key {
        case .upArrow: arrow(0, -1, step)
        case .downArrow: arrow(0, 1, step)
        case .leftArrow: arrow(-1, 0, step)
        case .rightArrow: arrow(1, 0, step)
        case .space, .return:
            guard press.phase == .down, session.acceptsInput, grip == nil else { return .handled }
            if held != nil { drop() } else if let selected { held = state.points[selected] } else { selected = first }
        case .escape:
            guard held != nil else { return .ignored }
            cancel()
        default:
            switch press.characters.lowercased() {
            case "h": if press.phase == .down { requestHint() }
            case "n": cycle(by: press.modifiers.contains(.shift) ? -1 : 1)
            default: return .ignored
            }
        }
        return .handled
    }

    /// O ponto mais alto e, entre iguais, o mais à esquerda.
    private var first: Int? {
        state.points.indices.min { (state.points[$0].y, state.points[$0].x) < (state.points[$1].y, state.points[$1].x) }
    }

    /// Passa por todos os pontos, de cima para baixo. As setas nem sempre alcançam todos.
    private func cycle(by step: Int) {
        guard session.acceptsInput, held == nil, grip == nil else { return }
        let order = state.points.indices.sorted { (state.points[$0].y, state.points[$0].x) < (state.points[$1].y, state.points[$1].x) }
        guard let place = order.firstIndex(where: { $0 == selected }) else {
            selected = step > 0 ? order.first : order.last
            return
        }
        selected = order[(place + step + order.count) % order.count]
    }

    /// Leva o ponto que está no ar ou escolhe o próximo naquela direção.
    private func arrow(_ x: Int, _ y: Int, _ step: Int) {
        guard session.acceptsInput, grip == nil else { return }
        guard let selected else {
            selected = first
            return
        }
        if let place = held {
            held = UntanglePoint(
                min(UntangleBoard.width, max(0, place.x + x * step)), min(UntangleBoard.height, max(0, place.y + y * step)))
            return
        }
        let origin = state.points[selected]
        // Desviar para o lado custa o dobro de seguir em frente.
        let options = state.points.indices.compactMap { index -> (index: Int, cost: Int)? in
            let (dx, dy) = (state.points[index].x - origin.x, state.points[index].y - origin.y)
            let ahead = dx * x + dy * y, aside = abs(dx * y) + abs(dy * x)
            return index != selected && ahead > 0 ? (index, ahead + 2 * aside) : nil
        }
        if let next = options.min(by: { $0.cost < $1.cost }) { self.selected = next.index }
    }

    // MARK: Acessibilidade

    private func accessibleElements(_ layout: UntangleLayout) -> some View {
        let tangles = state.tangles, incident = state.board.incident, side = max(24, layout.radius * 3)
        return ZStack(alignment: .topLeading) {
            ForEach(state.points.indices, id: \.self) { point in
                let center = layout.location(state.points[point])
                Rectangle()
                    .frame(width: side, height: side)
                    .offset(x: center.x - side / 2, y: center.y - side / 2)
                    .accessibilityLabel(label(point, tangles, incident[point]))
                    .accessibilityAddTraits(selected == point ? .isSelected : [])
                    .accessibilityAction { selected = point }
                    .accessibilityAction(named: "Mover para cima") { nudge(point, 0, -100) }
                    .accessibilityAction(named: "Mover para baixo") { nudge(point, 0, 100) }
                    .accessibilityAction(named: "Mover para a esquerda") { nudge(point, -100, 0) }
                    .accessibilityAction(named: "Mover para a direita") { nudge(point, 100, 0) }
            }
        }
    }

    private func label(_ point: Int, _ tangles: UntangleTangles, _ edges: [Int]) -> String {
        let place = state.points[point]
        let others = edges.map { "\(state.board.other($0, from: point) + 1)" }.joined(separator: ", ")
        let count = edges.count { tangles.byEdge[$0] > 0 }
        var parts = [
            "Ponto \(point + 1)", "a \(place.x * 100 / UntangleBoard.width)% da esquerda e \(place.y * 100 / UntangleBoard.height)% do alto",
            "ligado a \(others)", count == 0 ? "ligações livres" : count == 1 ? "1 ligação embaraçada" : "\(count) ligações embaraçadas",
        ]
        if tangles.covered.contains(point) { parts.append("sobre uma ligação de outros pontos") }
        if hint?.move.point == point { parts.append("indicado pela dica") }
        return parts.joined(separator: ", ")
    }

    private func nudge(_ point: Int, _ x: Int, _ y: Int) {
        guard session.acceptsInput else { return }
        let place = state.points[point]
        session.play(UntangleMove(point, to: UntanglePoint(
            min(UntangleBoard.width, max(0, place.x + x)), min(UntangleBoard.height, max(0, place.y + y)))))
    }
}
