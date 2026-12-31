import CachetaRules
import CardCore
import CardUI
import SuiteUI
import SwiftUI

/// A mesa, os botões e o teclado.
struct CachetaTableView: View {
    let state: CachetaRules.State
    /// O jogador pode agir agora (não há computador pensando nem jogo sendo criado).
    let canAct: Bool
    let play: (CachetaRules.Move) -> Bool

    @AppStorage("cacheta.ordem") private var order = HandOrder.suit
    @State private var selected: Card?
    @State private var cursor = 0
    @State private var isCursorVisible = false
    @FocusState private var isFocused: Bool

    private var isMine: Bool { canAct && CachetaRules.seatToMove(in: state)?.index == 0 }
    private var isDrawing: Bool { isMine && state.phase == .draw }
    private var isDiscarding: Bool { isMine && state.phase == .discard }
    private var chosen: Card? { isDiscarding ? selected.flatMap { state.hands[0].contains($0) ? $0 : nil } : nil }
    private var canKnock: Bool { isMine && (state.phase == .claim || state.phase == .discard && state.win(for: 0) != nil) }

    var body: some View {
        GeometryReader { proxy in
            let layout = CachetaLayout(state: state, order: order, size: proxy.size)
            ZStack(alignment: .topLeading) {
                CardTable(
                    metrics: layout.metrics, placements: layout.placements, zones: layout.zones,
                    selection: chosen.map { [$0] } ?? [],
                    lift: { canLift($0) ? [$0] : [] },
                    canDrop: { cards, zone in canDrop(cards, zone) },
                    onDrop: { cards, _ in cards.first.map(drop) },
                    onTapCard: tap,
                    onTapZone: { zone in
                        isFocused = true
                        switch zone {
                        case .stock: draw(.drawStock)
                        case .pile: if let chosen { discard(chosen) }
                        case .hand: break
                        }
                    })
                    // As mãos dos outros saem pela borda da janela, sem passar por baixo da barra.
                    .clipShape(Rectangle().inset(by: -20))
                CachetaOverlays(
                    state: state, layout: layout, lifted: chosen,
                    cursor: isCursorVisible && isFocused && isDiscarding && !layout.hand.isEmpty
                        ? min(cursor, layout.hand.count - 1) : nil)
                status.placed(in: layout.status)
                controls.placed(in: layout.controls)
                orderMenu.placed(in: layout.controls, alignment: .trailing)
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(phases: .down, action: handleKey)
        .onChange(of: state.phase) { selected = nil }
        .onChange(of: hint) { _, hint in AccessibilityNotification.Announcement(hint).post() }
    }

    private var hint: String { state.hint(selected: chosen) }

    // MARK: Jogadas

    private func canLift(_ card: Card) -> Bool {
        if isDrawing { return card == state.stock.last || card == state.pile.last }
        return isDiscarding && card != state.justTaken && state.hands[0].contains(card)
    }

    private func canDrop(_ cards: [Card], _ zone: CachetaLayout.Zone) -> Bool {
        isDrawing ? zone == .hand : isDiscarding && zone == .pile
    }

    private func drop(_ card: Card) {
        if isDrawing { draw(card == state.stock.last ? .drawStock : .takeDiscard) } else { discard(card) }
    }

    private func draw(_ move: CachetaRules.Move) {
        guard isDrawing else { return }
        _ = play(move)
    }

    private func discard(_ card: Card) {
        guard isDiscarding, play(.discard(card)) else { return }
        selected = nil
    }

    private func tap(_ card: Card) {
        isFocused = true
        if state.stock.contains(card) { return draw(.drawStock) }
        if card == state.pile.last {
            // Com uma carta escolhida, clicar no lixo descarta.
            if let chosen { discard(chosen) } else if isMine, state.phase == .claim { _ = play(.knock) } else { draw(.takeDiscard) }
            return
        }
        guard state.hands[0].contains(card) else { return }
        isCursorVisible = false
        choose(card)
    }

    /// A primeira vez levanta a carta; a segunda descarta. Descartar não tem volta depois que os outros jogam.
    private func choose(_ card: Card) {
        guard isDiscarding, card != state.justTaken else { return }
        if chosen == card { discard(card) } else { selected = card }
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch press.key {
        case .leftArrow: moveCursor(-1)
        case .rightArrow: moveCursor(1)
        case .space:
            guard isDiscarding else { return .handled }
            let hand = state.hand(in: order)
            if isCursorVisible { choose(hand[min(cursor, hand.count - 1)]) } else { moveCursor(0) }
        case .return:
            if isMine, state.phase == .over { _ = play(.nextHand) } else if let chosen { discard(chosen) } else { return .ignored }
        default:
            switch press.characters.lowercased() {
            case "m": draw(.drawStock)
            case "l": draw(.takeDiscard)
            case "b": if canKnock { _ = play(.knock) }
            case "f": if isMine, state.phase == .decide { _ = play(.stay) }
            case "c": if isMine, state.phase == .decide { _ = play(.run) }
            case "p": if isMine, state.phase == .claim { _ = play(.pass) }
            default: return .ignored
            }
        }
        return .handled
    }

    /// O primeiro toque só mostra onde o cursor está.
    private func moveCursor(_ delta: Int) {
        guard isDiscarding else { return }
        let hand = state.hand(in: order)
        cursor = min(max(cursor + (isCursorVisible ? delta : 0), 0), hand.count - 1)
        isCursorVisible = true
        let card = hand[cursor]
        AccessibilityNotification.Announcement(card.name + (state.isWild(card) ? ", curinga" : "")).post()
    }

    // MARK: Frase e botões

    private var status: some View {
        Text(hint)
            .font(.system(size: 13, weight: canKnock || state.phase == .over ? .semibold : .regular))
            .foregroundStyle(isMine ? Color.primary : Theme.quietInk)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                switch state.phase {
                case .decide where isMine:
                    Button("Ficar") { _ = play(.stay) }
                        .buttonStyle(.glassProminent)
                        .help("Ficar na rodada (F)")
                    Button("Correr") { _ = play(.run) }.help("Correr e perder 1 ponto (C)")
                case .over where !state.isMatchOver:
                    Button("Próxima rodada") { _ = play(.nextHand) }
                        .buttonStyle(.glassProminent)
                        .help("Próxima rodada (Return)")
                case .draw where isDrawing:
                    Button("Comprar do monte") { draw(.drawStock) }.help("Comprar do monte (M)")
                    if !state.pile.isEmpty { Button("Pegar do lixo") { draw(.takeDiscard) }.help("Pegar do lixo (L)") }
                case .discard where isDiscarding:
                    if canKnock { knockButton }
                    Button("Descartar") { if let chosen { discard(chosen) } }
                        .disabled(chosen == nil)
                        .help("Descartar a carta escolhida (Return)")
                case .claim where isMine:
                    knockButton
                    Button("Deixar passar") { _ = play(.pass) }.help("Deixar passar (P)")
                default: EmptyView()
                }
            }
            .buttonStyle(.action)
        }
    }

    private var knockButton: some View {
        Button("Bater") { _ = play(.knock) }
            .buttonStyle(.glassProminent)
            .help("Bater (B)")
    }

    private var orderMenu: some View {
        Menu {
            Picker("Arrumar a mão", selection: $order) {
                ForEach(HandOrder.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Arrumar a mão", systemImage: "arrow.up.arrow.down").labelStyle(.iconOnly)
        }
        .menuStyle(.button)
        .buttonStyle(.glass)
        .fixedSize()
        .help("Arrumar a mão")
    }
}
