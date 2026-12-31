import CardCore
import CardUI
import SuiteUI
import SwiftUI
import TrucoRules

/// A mesa, os botões e o teclado.
struct TrucoTableView: View {
    let state: TrucoRules.State
    /// O jogador pode agir agora (não há computador pensando nem jogo sendo criado).
    let canAct: Bool
    let play: (TrucoRules.Move) -> Bool

    @State private var cursor = 0
    @State private var isCursorVisible = false
    @State private var isCovering = false
    @FocusState private var isFocused: Bool

    private var isMyTurn: Bool { canAct && state.phase == .play && state.turn == 0 }
    private var mustAnswer: Bool {
        canAct && (state.phase == .answer || state.phase == .special) && TrucoRules.seatToMove(in: state)?.index == 0
    }
    private var raiseStep: Int? { canAct ? state.raiseStep(for: 0) : nil }

    var body: some View {
        GeometryReader { proxy in
            let layout = TrucoLayout(state: state, size: proxy.size)
            ZStack(alignment: .topLeading) {
                CardTable(
                    metrics: layout.metrics, placements: layout.placements,
                    zones: [CardZone(TrucoLayout.Zone.table, frame: layout.tableZone, isOutlined: false, label: "Mesa")],
                    lift: { card in isMyTurn && state.hands[0].contains(card) ? [card] : [] },
                    canDrop: { _, _ in isMyTurn },
                    onDrop: { cards, _ in cards.first.map(playCard) },
                    onTapCard: playCard,
                    onTapZone: { _ in isFocused = true })
                TrucoOverlays(
                    state: state, layout: layout,
                    cursor: isCursorVisible && isFocused && isMyTurn ? min(cursor, state.hands[0].count - 1) : nil)
                status.placed(in: layout.status)
                controls.placed(in: layout.controls)
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(phases: .down, action: handleKey)
        .onChange(of: state.tricks.count) { isCovering = false }
        .onChange(of: state.hint(canAct: canAct)) { _, hint in
            AccessibilityNotification.Announcement(hint).post()
        }
    }

    // MARK: Jogadas

    private func playCard(_ card: Card) {
        isFocused = true
        guard let index = state.hands[0].firstIndex(of: card) else { return }
        isCursorVisible = false
        playCard(at: index, covered: isCovering)
    }

    private func playCard(at index: Int, covered: Bool) {
        guard isMyTurn, play(.play(index, covered: covered && state.canCover)) else { return }
        isCovering = false
        cursor = min(cursor, max(0, state.hands[0].count - 2))
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch press.key {
        case .leftArrow: moveCursor(-1)
        case .rightArrow: moveCursor(1)
        case .space:
            guard isMyTurn else { return .handled }
            if isCursorVisible { playCard(at: min(cursor, state.hands[0].count - 1), covered: isCovering) } else { moveCursor(0) }
        case .return:
            guard state.phase == .over, !state.isMatchOver else { return .ignored }
            _ = play(.nextHand)
        default:
            if let number = Int(press.characters), (1...3).contains(number) {
                playCard(at: number - 1, covered: isCovering)
                return .handled
            }
            switch press.characters.lowercased() {
            case "t": if raiseStep != nil { _ = play(.raise) }
            case "a": if mustAnswer { _ = play(.accept) }
            case "c": if mustAnswer { _ = play(.run) }
            case "v": if isMyTurn, state.canCover { isCovering.toggle() }
            default: return .ignored
            }
        }
        return .handled
    }

    /// O primeiro toque só mostra onde o cursor está.
    private func moveCursor(_ delta: Int) {
        guard isMyTurn else { return }
        let last = state.hands[0].count - 1
        cursor = isCursorVisible ? min(max(cursor + delta, 0), last) : min(cursor, last)
        isCursorVisible = true
        let name = state.isPlayedBlind ? "Carta \(cursor + 1), fechada" : state.hands[0][cursor].name
        AccessibilityNotification.Announcement(name).post()
    }

    // MARK: Botões

    private var status: some View {
        Text(state.hint(canAct: canAct))
            .font(.system(size: 13, weight: mustAnswer || state.phase == .over ? .semibold : .regular))
            .foregroundStyle(mustAnswer || state.phase == .over ? Color.primary : Theme.quietInk)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                if state.phase == .over {
                    if !state.isMatchOver {
                        Button(state.isGameOver ? "Próxima partida" : "Próxima mão") { _ = play(.nextHand) }
                            .buttonStyle(.glassProminent)
                            .help(state.isGameOver ? "Próxima partida (Return)" : "Próxima mão (Return)")
                    }
                } else if mustAnswer {
                    Button(state.phase == .special ? "Jogar" : "Aceitar") { _ = play(.accept) }
                        .buttonStyle(.glassProminent)
                        .help("Aceitar (A)")
                    raiseButton
                    Button("Correr") { _ = play(.run) }
                        .help("Correr (C)")
                } else {
                    raiseButton
                    if state.options.allowsCovered, !state.isPlayedBlind {
                        Toggle(isOn: $isCovering) { Label("Jogar coberta", systemImage: "rectangle.portrait.on.rectangle.portrait.slash") }
                            .toggleStyle(.button)
                            .disabled(!isMyTurn || !state.canCover)
                            .help("A próxima carta vai virada para baixo e não vale nada (V). Só da segunda vaza em diante.")
                    }
                }
            }
            .buttonStyle(.action)
        }
    }

    @ViewBuilder private var raiseButton: some View {
        if let step = raiseStep {
            Button("\(state.options.call(step))! (vale \(state.options.ladder.values[step]))") { _ = play(.raise) }
                .help("Pedir \(state.options.call(step).lowercased()) (T)")
        } else if state.phase == .play {
            Button("Truco!") {}.disabled(true)
        }
    }
}

extension View {
    /// Põe a view em um retângulo do espaço da mesa.
    func placed(in frame: CGRect, alignment: Alignment = .center) -> some View {
        self.frame(width: max(0, frame.width), height: max(0, frame.height), alignment: alignment)
            .offset(x: frame.minX, y: frame.minY)
    }
}
