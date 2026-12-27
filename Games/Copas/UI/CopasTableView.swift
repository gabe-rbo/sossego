import CardCore
import CardUI
import CopasRules
import SuiteUI
import SwiftUI

/// A mesa, os botões e o teclado.
struct CopasTableView: View {
    let state: CopasRules.State
    /// O jogador pode agir agora (não há computador pensando nem jogo sendo criado).
    let canAct: Bool
    let play: (CopasRules.Move) -> Bool

    @State private var selection: Set<Card> = []
    @State private var cursor = 0
    @State private var isCursorVisible = false
    @FocusState private var isFocused: Bool

    private var isPassing: Bool { canAct && state.phase == .pass && state.passed[0] == nil }
    private var isMyTurn: Bool { canAct && state.phase == .play && state.turn == 0 }
    private var legal: Set<Card> { isMyTurn ? Set(CopasRules.legalCards(in: state)) : [] }
    /// A escolha só vale para cartas que ainda estão na mão.
    private var chosen: Set<Card> { isPassing ? selection.intersection(state.hands[0]) : [] }

    var body: some View {
        GeometryReader { proxy in
            let layout = CopasLayout(state: state, size: proxy.size)
            let legal = legal
            ZStack(alignment: .topLeading) {
                CardTable(
                    metrics: layout.metrics, placements: layout.placements,
                    zones: [CardZone(CopasLayout.Zone.table, frame: layout.tableZone, isOutlined: false, label: "Mesa")],
                    selection: chosen,
                    lift: { legal.contains($0) ? [$0] : [] },
                    canDrop: { cards, _ in cards.allSatisfy(legal.contains) },
                    onDrop: { cards, _ in cards.first.map(tap) },
                    onTapCard: tap,
                    onTapZone: { _ in isFocused = true })
                    // As mãos dos outros saem pela borda da janela, sem passar por baixo da barra.
                    .clipShape(Rectangle().inset(by: -20))
                CopasOverlays(
                    state: state, layout: layout,
                    lifted: chosen, blocked: isMyTurn ? Set(state.hands[0]).subtracting(legal) : [],
                    cursor: isCursorVisible && isFocused && (isMyTurn || isPassing) && !state.hands[0].isEmpty
                        ? min(cursor, state.hands[0].count - 1) : nil)
                status.placed(in: layout.status)
                controls.placed(in: layout.controls)
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(phases: .down, action: handleKey)
        .onChange(of: state.phase) { selection = [] }
        .onChange(of: hint) { _, hint in AccessibilityNotification.Announcement(hint).post() }
    }

    private var hint: String { state.hint(selected: chosen.count) }

    // MARK: Jogadas

    private func tap(_ card: Card) {
        isFocused = true
        guard state.hands[0].contains(card) else { return }
        isCursorVisible = false
        act(on: card)
    }

    private func act(on card: Card) {
        if isPassing {
            if selection.contains(card) { selection.remove(card) } else if chosen.count < 3 { selection.insert(card) }
        } else if isMyTurn {
            _ = play(.play(card))
        }
    }

    private func pass() {
        guard isPassing, chosen.count == 3 else { return }
        // Na ordem da mão, para a partida salva não depender da ordem dos cliques.
        _ = play(.pass(state.hands[0].filter(chosen.contains)))
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch press.key {
        case .leftArrow: moveCursor(-1)
        case .rightArrow: moveCursor(1)
        case .space:
            guard isMyTurn || isPassing, !state.hands[0].isEmpty else { return .handled }
            if isCursorVisible { act(on: state.hands[0][min(cursor, state.hands[0].count - 1)]) } else { moveCursor(0) }
        case .return:
            if state.phase == .over, !state.isMatchOver { _ = play(.nextHand) } else if isPassing { pass() } else { return .ignored }
        default: return .ignored
        }
        return .handled
    }

    /// O primeiro toque só mostra onde o cursor está. Na vez de jogar, pula as cartas que não podem sair.
    private func moveCursor(_ delta: Int) {
        let hand = state.hands[0], legal = legal
        guard isMyTurn || isPassing, !hand.isEmpty else { return }
        let usable = hand.indices.filter { isPassing || legal.contains(hand[$0]) }
        if !isCursorVisible || delta == 0 || !usable.contains(cursor) {
            cursor = usable.min { abs($0 - cursor) < abs($1 - cursor) } ?? 0
        } else if let next = delta > 0 ? usable.first(where: { $0 > cursor }) : usable.last(where: { $0 < cursor }) {
            cursor = next
        }
        isCursorVisible = true
        let isChosen = chosen.contains(hand[cursor])
        AccessibilityNotification.Announcement(hand[cursor].name + (isChosen ? ", escolhida" : "")).post()
    }

    // MARK: Frase e botões

    private var status: some View {
        Text(hint)
            .font(.system(size: 13, weight: state.phase == .play ? .regular : .semibold))
            .foregroundStyle(isMyTurn || isPassing || state.phase == .over ? Color.primary : Theme.quietInk)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    @ViewBuilder private var controls: some View {
        if state.phase == .pass, state.passed[0] == nil {
            Button("Passar 3 cartas \(state.passTarget)", action: pass)
                .buttonStyle(.glassProminent)
                .disabled(!isPassing || chosen.count != 3)
                .help("Passar as cartas escolhidas (Return)")
        } else if state.phase == .over, !state.isMatchOver {
            Button("Próxima rodada") { _ = play(.nextHand) }
                .buttonStyle(.glassProminent)
                .help("Próxima rodada (Return)")
        }
    }
}
