import StainedGlassRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O vitral. Os cacos são views separadas, presas à sua identidade, para cair e trocar de lugar.
struct StainedGlassBoard: View {
    let state: StainedGlassState
    let session: GameSession<StainedGlassRules>
    @Binding var hint: PaneSwap?

    @FocusState private var isFocused: Bool
    @State private var cursor = 0
    @State private var isCursorShown = false
    @State private var selected: Int?
    /// O que está na tela. Acompanha a posição quadro a quadro enquanto a jogada se desenrola.
    @State private var shown: StainedGlassRules.Frame
    @State private var isAnimating = false
    @State private var animation: Task<Void, Never>?
    @State private var dragged = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let grid = StainedGlassState.size

    init(state: StainedGlassState, session: GameSession<StainedGlassRules>, hint: Binding<PaneSwap?>) {
        self.state = state
        self.session = session
        _hint = hint
        _shown = State(initialValue: state.panes.map(Optional.some))
    }

    var body: some View {
        GeometryReader { proxy in
            let cell = max(8, floor(min(proxy.size.width / CGFloat(grid.columns),
                                        proxy.size.height / CGFloat(grid.rows), GridMetrics.largestCell)))
            let width = cell * CGFloat(grid.columns), height = cell * CGFloat(grid.rows)

            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: cell * 0.2).fill(Theme.block)
                ForEach(panes, id: \.pane.id) { entry in
                    StainedGlassPane(color: entry.pane.color, special: entry.pane.special, size: cell)
                        .equatable()
                        .offset(origin(entry.index, cell))
                        .transition(reduceMotion ? .identity : .asymmetric(
                            insertion: .offset(y: -cell * 2).combined(with: .opacity),
                            removal: .scale(scale: 0.2, anchor: anchor(entry.index)).combined(with: .opacity)))
                }
                outlines(cell)
            }
            .frame(width: width, height: height, alignment: .topLeading)
            .clipShape(.rect(cornerRadius: cell * 0.2))
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag($0, cell: cell) }
                    .onEnded { value in
                        if !dragged, let index = index(at: value.startLocation, cell: cell) { choose(index) }
                        dragged = false
                    })
            .accessibilityElement()
            .accessibilityLabel("Vitral, \(quantity(state.score, "ponto", "pontos"))")
            .accessibilityValue(spoken)
            .accessibilityAction(named: "Cursor para cima") { move(.up) }
            .accessibilityAction(named: "Cursor para baixo") { move(.down) }
            .accessibilityAction(named: "Cursor para a esquerda") { move(.left) }
            .accessibilityAction(named: "Cursor para a direita") { move(.right) }
            .accessibilityAction { choose(cursor) }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear { isFocused = true }
        .onChange(of: state) { old, new in play(from: old, to: new) }
        .onDisappear { animation?.cancel() }
    }

    /// Em ordem de identidade, para o SwiftUI não recriar as views quando os cacos trocam de casa.
    private var panes: [(index: Int, pane: Pane)] {
        shown.enumerated()
            .compactMap { index, pane in pane.map { (index, $0) } }
            .sorted { $0.pane.id < $1.pane.id }
    }

    private func origin(_ index: Int, _ cell: CGFloat) -> CGSize {
        let point = grid.point(index)
        return CGSize(width: CGFloat(point.column) * cell, height: CGFloat(point.row) * cell)
    }

    private func anchor(_ index: Int) -> UnitPoint {
        let point = grid.point(index)
        return UnitPoint(x: CGFloat(point.column) + 0.5, y: CGFloat(point.row) + 0.5)
    }

    /// Cursor, escolha e dica.
    @ViewBuilder private func outlines(_ cell: CGFloat) -> some View {
        if let hint {
            ring(hint.from, Theme.glow, width: cell * 0.09, cell: cell)
            ring(hint.to, Theme.glow, width: cell * 0.09, cell: cell)
        }
        if isCursorShown { ring(cursor, Theme.onBlock.opacity(0.8), width: 2, cell: cell) }
        if let selected { ring(selected, Theme.selection, width: cell * 0.09, cell: cell) }
    }

    private func ring(_ index: Int, _ color: Color, width: CGFloat, cell: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: cell * 0.18)
            .strokeBorder(color, lineWidth: width)
            .frame(width: cell, height: cell)
            .offset(origin(index, cell))
    }

    private var spoken: String {
        let point = grid.point(cursor)
        let name = StainedGlassPane.name(of: state.panes[cursor])
        let mark = selected == cursor ? ", escolhido" : ""
        return "Linha \(point.row + 1), coluna \(point.column + 1): \(name)\(mark)"
    }

    // MARK: Jogadas

    private func index(at location: CGPoint, cell: CGFloat) -> Int? {
        let point = GridPoint(Int(floor(location.y / cell)), Int(floor(location.x / cell)))
        return grid.contains(point) ? grid.index(point) : nil
    }

    private func drag(_ value: DragGesture.Value, cell: CGFloat) {
        isFocused = true
        let (dx, dy) = (value.translation.width, value.translation.height)
        guard !dragged, max(abs(dx), abs(dy)) > cell * 0.35,
              let from = index(at: value.startLocation, cell: cell) else { return }
        dragged = true
        isCursorShown = false
        let direction: GridDirection = abs(dx) > abs(dy) ? (dx > 0 ? .right : .left) : (dy > 0 ? .down : .up)
        if let to = neighbor(from, direction) { swap(from, to) }
    }

    private func neighbor(_ index: Int, _ direction: GridDirection) -> Int? {
        let point = grid.point(index).moved(direction)
        return grid.contains(point) ? grid.index(point) : nil
    }

    private func choose(_ index: Int) {
        guard !isAnimating else { return }
        cursor = index
        if let selected, StainedGlassRules.isNeighbor(selected, index) {
            swap(selected, index)
        } else {
            selected = selected == index ? nil : index
        }
    }

    private func swap(_ from: Int, _ to: Int) {
        guard !isAnimating, session.acceptsInput else { return }
        selected = nil
        cursor = to
        if session.play(PaneSwap(from, to)) {
            hint = nil
        } else if !reduceMotion {
            // Troca que não forma trio: vai e volta.
            var frame: StainedGlassRules.Frame = state.panes.map(Optional.some)
            frame.swapAt(from, to)
            run([frame, state.panes.map(Optional.some)], wait: .milliseconds(180))
        }
    }

    /// Refaz o caminho da jogada: troca, cacos que saem e cacos que caem.
    private func play(from old: StainedGlassState, to new: StainedGlassState) {
        animation?.cancel()
        hint = nil
        selected = nil
        guard !reduceMotion, let last = new.lastSwap, let result = StainedGlassRules.resolve(last, in: old),
              result.state == new
        else {
            isAnimating = false
            withAnimation(reduceMotion ? nil : Theme.motion) { shown = new.panes.map(Optional.some) }
            return
        }
        run(result.frames, wait: .milliseconds(230))
    }

    private func run(_ frames: [StainedGlassRules.Frame], wait: Duration) {
        animation?.cancel()
        isAnimating = true
        animation = Task {
            for frame in frames {
                withAnimation(.easeInOut(duration: 0.2)) { shown = frame }
                try? await Task.sleep(for: wait)
                if Task.isCancelled { return }
            }
            isAnimating = false
        }
    }

    // MARK: Teclado

    private func move(_ direction: GridDirection) {
        isCursorShown = true
        if let selected {
            if let to = neighbor(selected, direction) { swap(selected, to) }
        } else if let next = neighbor(cursor, direction) {
            cursor = next
        }
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        let direction: GridDirection? = switch press.key {
        case .upArrow: .up
        case .downArrow: .down
        case .leftArrow: .left
        case .rightArrow: .right
        default:
            switch press.characters.lowercased() {
            case "w": .up
            case "s": .down
            case "a": .left
            case "d": .right
            default: nil
            }
        }
        if let direction {
            // Com um caco escolhido, segurar a seta não dispara uma sequência de trocas.
            if press.phase == .down || selected == nil { move(direction) }
            return .handled
        }
        switch press.key {
        case .space, .return:
            if press.phase == .down {
                isCursorShown = true
                choose(cursor)
            }
            return .handled
        case .escape where selected != nil:
            selected = nil
            return .handled
        default:
            return .ignored
        }
    }
}
