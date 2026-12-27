import AppKit
import DobraRules
import SuiteCore
import SuiteUI
import SwiftUI

/// As peças deslizam como views separadas, cada uma presa à sua identidade.
struct DobraBoardView: View {
    let state: DobraState
    let session: GameSession<DobraRules>

    @FocusState private var isFocused: Bool
    @State private var swipe = SwipeMonitor()
    @State private var isShowingGoal = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let side = max(1, min(proxy.size.width, proxy.size.height, 520).rounded(.down))
            let cell = (side / CGFloat(state.side)).rounded(.down)
            let length = cell * CGFloat(state.side)

            ZStack(alignment: .topLeading) {
                DobraGround(side: state.side, cell: cell)
                ForEach(tiles, id: \.tile.id) { entry in
                    // O deslocamento não muda o lugar da view no layout, então a peça nova precisa crescer a
                    // partir do centro da casa dela.
                    let anchor = UnitPoint(x: CGFloat(entry.index % state.side) + 0.5,
                                           y: CGFloat(entry.index / state.side) + 0.5)
                    DobraTileView(exponent: entry.tile.exponent, size: cell)
                        .frame(width: cell, height: cell)
                        .offset(x: CGFloat(entry.index % state.side) * cell, y: CGFloat(entry.index / state.side) * cell)
                        .transition(reduceMotion ? .identity : .scale(scale: 0.4, anchor: anchor).combined(with: .opacity))
                }
            }
            .frame(width: length, height: length, alignment: .topLeading)
            .animation(reduceMotion ? nil : Theme.motion, value: state)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 20).onEnded { value in
                isFocused = true
                let (dx, dy) = (value.translation.width, value.translation.height)
                play(abs(dx) > abs(dy) ? (dx > 0 ? .right : .left) : (dy > 0 ? .down : .up))
            })
            .onTapGesture { isFocused = true }
            .onHover { swipe.isOverBoard = $0 }
            .accessibilityElement()
            .accessibilityLabel("Tabuleiro da Dobra")
            .accessibilityValue(spoken)
            .accessibilityAction(named: "Deslizar para cima") { play(.up) }
            .accessibilityAction(named: "Deslizar para baixo") { play(.down) }
            .accessibilityAction(named: "Deslizar para a esquerda") { play(.left) }
            .accessibilityAction(named: "Deslizar para a direita") { play(.right) }
            .overlay(alignment: .top) { goalBanner }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear {
            isFocused = true
            swipe.start { play($0) }
        }
        .onDisappear { swipe.stop() }
        .onChange(of: state.hasReachedGoal) { had, has in
            // Só quando acontece agora, não ao abrir uma partida que já passou da meta.
            isShowingGoal = has && !had
        }
    }

    /// Em ordem de identidade, para o SwiftUI não recriar as views quando as peças trocam de casa.
    private var tiles: [(index: Int, tile: DobraTile)] {
        state.cells.enumerated()
            .compactMap { index, tile in tile.map { (index, $0) } }
            .sorted { $0.tile.id < $1.tile.id }
    }

    private var spoken: String {
        (0..<state.side).map { row in
            "linha \(row + 1): " + (0..<state.side).map { column in
                state.cells[row * state.side + column].map { "\($0.value)" } ?? "vazia"
            }.joined(separator: ", ")
        }.joined(separator: "; ")
    }

    @ViewBuilder private var goalBanner: some View {
        if isShowingGoal, !session.status.isFinished {
            HStack(spacing: 12) {
                Text("Você chegou a \(1 << state.goal). Dá para continuar.").font(.headline)
                Button("Continuar") {
                    isShowingGoal = false
                    isFocused = true
                }
                .buttonStyle(.glassProminent)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            .padding(.top, 10)
        }
    }

    private func play(_ direction: GridDirection) {
        if session.play(direction) { isShowingGoal = isShowingGoal && !session.status.isFinished }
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
        guard let direction else { return .ignored }
        // Segurar a tecla não dispara uma sequência de jogadas.
        if press.phase == .down { play(direction) }
        return .handled
    }
}

/// Dois dedos no trackpad: um gesto vale uma jogada. O SwiftUI não entrega esse arrasto, então o evento é
/// observado direto, só enquanto o ponteiro está sobre o tabuleiro.
@MainActor
private final class SwipeMonitor {
    var isOverBoard = false
    private var monitor: Any?
    private var travel = CGSize.zero
    private var hasFired = false

    func start(_ move: @escaping (GridDirection) -> Void) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event, move) == true } ? nil : event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// Devolve `true` se o evento era do tabuleiro.
    private func handle(_ event: NSEvent, _ move: (GridDirection) -> Void) -> Bool {
        // A rolagem de rodinha não tem fases; a inércia depois do gesto não conta.
        guard isOverBoard, event.hasPreciseScrollingDeltas else { return false }
        guard event.momentumPhase.isEmpty else { return true }
        if event.phase.contains(.began) {
            travel = .zero
            hasFired = false
        }
        // O sentido segue os dedos, com ou sem a rolagem natural.
        let sign: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        travel.width += sign * event.scrollingDeltaX
        travel.height += sign * event.scrollingDeltaY
        if !hasFired, max(abs(travel.width), abs(travel.height)) > 40 {
            hasFired = true
            move(abs(travel.width) > abs(travel.height)
                ? (travel.width > 0 ? .right : .left)
                : (travel.height > 0 ? .down : .up))
        }
        return true
    }
}
