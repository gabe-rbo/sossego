import CardCore
import CardUI
import MauMauRules
import SuiteUI
import SwiftUI

/// A mesa, os botões e o teclado.
struct MauMauTableView: View {
    let state: MauMauRules.State
    /// O jogador pode agir agora (não há computador pensando nem jogo sendo criado).
    let canAct: Bool
    let play: (MauMauRules.Move) -> Bool

    /// O valete ou curinga à espera do naipe.
    @State private var waiting: Card?
    @State private var isAnnouncing = false
    @State private var cursor = 0
    @State private var isCursorVisible = false
    @FocusState private var isFocused: Bool

    private var isMine: Bool { canAct && state.phase == .play && state.turn == 0 }
    private var legal: Set<Card> { isMine ? Set(MauMauRules.playable(in: state)) : [] }
    private var choosing: Card? { waiting.flatMap { legal.contains($0) ? $0 : nil } }
    private var canDraw: Bool { isMine && MauMauRules.canDraw(in: state) }
    private var canPass: Bool { isMine && MauMauRules.canPass(in: state) }
    private var canAnnounce: Bool { isMine && MauMauRules.canAnnounce(in: state) && !legal.isEmpty }

    var body: some View {
        GeometryReader { proxy in
            let layout = MauMauLayout(state: state, size: proxy.size)
            let legal = legal
            ZStack(alignment: .topLeading) {
                CardTable(
                    metrics: layout.metrics, placements: layout.placements, zones: layout.zones,
                    selection: choosing.map { [$0] } ?? [],
                    lift: { legal.contains($0) ? [$0] : [] },
                    canDrop: { cards, zone in zone == .pile && cards.allSatisfy(legal.contains) },
                    onDrop: { cards, _ in cards.first.map(choose) },
                    onTapCard: tap,
                    onTapZone: { zone in
                        isFocused = true
                        if zone == .stock { draw() }
                    })
                    // As mãos dos outros saem pela borda da janela, sem passar por baixo da barra.
                    .clipShape(Rectangle().inset(by: -20))
                MauMauOverlays(
                    state: state, layout: layout, lifted: choosing,
                    blocked: isMine ? Set(state.hands[0]).subtracting(legal) : [],
                    cursor: isCursorVisible && isFocused && isMine && !layout.hand.isEmpty ? min(cursor, layout.hand.count - 1) : nil)
                news.placed(in: layout.news)
                status.placed(in: layout.status)
                controls.placed(in: layout.controls)
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(phases: .down, action: handleKey)
        .onChange(of: isMine) {
            waiting = nil
            isAnnouncing = false
        }
        .onChange(of: spoken) { _, text in AccessibilityNotification.Announcement(text).post() }
    }

    private var hint: String { state.hint(choosingSuit: choosing != nil) }
    private var spoken: String { [state.news, hint].compactMap { $0 }.joined(separator: ". ") }

    // MARK: Jogadas

    private func tap(_ card: Card) {
        isFocused = true
        if state.stock.contains(card) { return draw() }
        guard state.hands[0].contains(card) else { return }
        isCursorVisible = false
        choose(card)
    }

    /// Joga a carta, ou espera o naipe se for um valete.
    private func choose(_ card: Card) {
        guard legal.contains(card) else { return }
        if card.choosesSuit, state.hands[0].count > 1 {
            waiting = choosing == card ? nil : card
        } else {
            send(card, suit: nil)
        }
    }

    private func ask(_ suit: Suit) {
        guard let choosing else { return }
        send(choosing, suit: suit)
    }

    private func send(_ card: Card, suit: Suit?) {
        guard play(.play(card, suit: suit, announces: isAnnouncing && canAnnounce)) else { return }
        waiting = nil
        isAnnouncing = false
    }

    private func draw() {
        guard canDraw else { return }
        waiting = nil
        _ = play(.draw)
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch press.key {
        case .leftArrow: moveCursor(-1)
        case .rightArrow: moveCursor(1)
        case .escape:
            guard choosing != nil else { return .ignored }
            waiting = nil
        case .space:
            guard isMine else { return .handled }
            if isCursorVisible { choose(sortedHand[min(cursor, sortedHand.count - 1)]) } else { moveCursor(0) }
        case .return:
            guard canAct, state.phase == .over, !state.isMatchOver else { return .ignored }
            _ = play(.nextRound)
        default:
            switch press.characters.lowercased() {
            case "c": draw()
            case "p": if canPass { _ = play(.pass) }
            case "m": if canAnnounce { isAnnouncing.toggle() }
            case "1": ask(.clubs)
            case "2": ask(.diamonds)
            case "3": ask(.hearts)
            case "4": ask(.spades)
            default: return .ignored
            }
        }
        return .handled
    }

    private var sortedHand: [Card] { state.hands[0].sortedForHand() }

    /// O primeiro toque só mostra onde o cursor está. Pula as cartas que não podem sair.
    private func moveCursor(_ delta: Int) {
        let hand = sortedHand, legal = legal
        let usable = hand.indices.filter { legal.contains(hand[$0]) }
        guard !usable.isEmpty else { return }
        if !isCursorVisible || delta == 0 || !usable.contains(cursor) {
            cursor = usable.min { abs($0 - cursor) < abs($1 - cursor) } ?? 0
        } else if let next = delta > 0 ? usable.first(where: { $0 > cursor }) : usable.last(where: { $0 < cursor }) {
            cursor = next
        }
        isCursorVisible = true
        AccessibilityNotification.Announcement(hand[cursor].name).post()
    }

    // MARK: Frases e botões

    private var news: some View {
        Text(state.phase == .play ? state.news ?? "" : "")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var status: some View {
        Text(hint)
            .font(.system(size: 13, weight: isMine || state.phase == .over ? .semibold : .regular))
            .foregroundStyle(isMine || state.phase == .over ? .primary : .secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                if state.phase == .over {
                    if !state.isMatchOver {
                        Button("Próxima rodada") { _ = play(.nextRound) }
                            .buttonStyle(.glassProminent)
                            .disabled(!canAct)
                            .help("Próxima rodada (Return)")
                    }
                } else if choosing != nil {
                    ForEach(Array(Suit.allCases.enumerated()), id: \.element) { index, suit in
                        Button(suit.name.capitalized, systemImage: suit.symbolName) { ask(suit) }
                            .labelStyle(.iconOnly)
                            .help("\(suit.name.capitalized) (\(index + 1))")
                    }
                    Button("Cancelar") { waiting = nil }.help("Escolher outra carta (Esc)")
                } else {
                    if canAnnounce { announceButton }
                    if canDraw {
                        Button(state.pending > 0 ? "Comprar \(state.pending)" : "Comprar", action: draw).help("Comprar do monte (C)")
                    }
                    if canPass { Button("Passar") { _ = play(.pass) }.help("Passar a vez (P)") }
                }
            }
            .buttonStyle(.glass)
        }
    }

    /// Fica marcado até a carta sair.
    private var announceButton: some View {
        Toggle(isOn: $isAnnouncing) { Label("Mau-mau!", systemImage: isAnnouncing ? "checkmark" : "megaphone") }
            .toggleStyle(.button)
            .help("Avisar que vai ficar com uma carta (M)")
    }
}
