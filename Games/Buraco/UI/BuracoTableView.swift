import BuracoRules
import CardCore
import CardUI
import SuiteUI
import SwiftUI

/// A mesa com os botões, o teclado e o placar entre rodadas.
struct BuracoTableView: View {
    let state: BuracoRules.State
    /// O jogador pode jogar agora (não há computador pensando nem tabuleiro sendo criado).
    let canAct: Bool
    let play: (BuracoRules.Move) -> Bool

    @State private var selection: Set<Card> = []
    @State private var cursor: Card?
    @State private var isCursorVisible = false
    @State private var message: String?
    @State private var messageTask: Task<Void, Never>?
    @State private var isSheetHidden = false
    /// O lado cujos jogos aparecem primeiro na janela de jogos, se ela está aberta.
    @State private var inspected: Int?
    @AppStorage("buraco.sortByRank") private var sortsByRank = false
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var hand: [Card] { sortsByRank ? state.hands[0].sortedByRank() : state.hands[0].sortedForHand() }
    /// A seleção na ordem da mão.
    private var chosen: [Card] { hand.filter(selection.contains) }
    private var actions: BuracoActions { BuracoActions(state: state) }
    private var isMyTurn: Bool { canAct && state.turn == 0 && state.phase != .over }

    var body: some View {
        GeometryReader { proxy in
            let layout = BuracoLayout(state: state, hand: hand, size: proxy.size)
            ZStack(alignment: .topLeading) {
                BuracoAreas(state: state, layout: layout)
                table(layout)
                BuracoOverlays(
                    state: state, layout: layout, showsNumbers: isFocused,
                    cursor: BuracoCursor(card: cursor, isVisible: isCursorVisible && isFocused,
                                         isSelected: cursor.map(selection.contains) ?? false),
                    tapMeld: tapMeld, draw: { perform(actions.draw()) }, tapPile: tapPile)
                controls.placed(in: layout.controlsFrame)
                status.placed(in: layout.statusFrame)
                if state.phase == .over { scoreSheet }
                if let inspected {
                    ZStack {
                        shade.onTapGesture(perform: closeMelds)
                        BuracoMeldsSheet(state: state, first: inspected, size: proxy.size, close: closeMelds)
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(phases: [.down, .repeat], action: handleKey)
        .onChange(of: hand, handChanged)
        .onChange(of: state.turn) { show(nil) }
        // Desfazer ou recomeçar saem do placar: o próximo precisa aparecer de novo.
        .onChange(of: state.phase) { if state.phase == .over { inspected = nil } else { isSheetHidden = false } }
        .onChange(of: state.handNumber) {
            inspected = nil
            selection = []
            cursor = nil
            show(nil)
        }
    }

    private func table(_ layout: BuracoLayout) -> some View {
        CardTable(
            metrics: layout.metrics,
            placements: layout.placements,
            zones: layout.zones,
            selection: selection,
            lift: { card in
                guard layout.places[card] == .hand else { return [] }
                // A carta pega vem primeiro: é por ela que a mesa mede onde o grupo caiu.
                return selection.contains(card) ? [card] + chosen.filter { $0 != card } : [card]
            },
            canDrop: { _, zone in isMyTurn && zone != .stock },
            onDrop: drop,
            onTapCard: { tap($0, layout: layout) },
            onTapZone: tap)
    }

    /// Esquece a seleção do que saiu da mão. O cursor fica no mesmo lugar, na carta vizinha.
    private func handChanged(from old: [Card], to new: [Card]) {
        selection.formIntersection(new)
        guard let cursor, !new.contains(cursor), let index = old.firstIndex(of: cursor) else { return }
        self.cursor = new.isEmpty ? nil : new[min(index, new.count - 1)]
    }

    // MARK: Gestos

    private func tap(_ card: Card, layout: BuracoLayout) {
        isFocused = true
        switch layout.places[card] {
        case .hand:
            isCursorVisible = false
            cursor = card
            toggle(card)
        case .stock: perform(actions.draw())
        case .pile: tapPile()
        case .meld(let team, let index): tapMeld(team, index)
        default: break
        }
    }

    private func tap(_ zone: BuracoLayout.Zone) {
        isFocused = true
        switch zone {
        case .stock: perform(actions.draw())
        case .pile: tapPile()
        case .meld(let index): tapMeld(0, index)
        case .newMeld: lay(chosen)
        case .free: break
        }
    }

    private func drop(_ cards: [Card], _ zone: BuracoLayout.Zone) {
        isFocused = true
        switch zone {
        case .stock: break
        case .pile: perform(state.phase == .draw ? actions.takePile(with: cards) : actions.discard(cards))
        case .meld(let index): perform(actions.add(cards, to: index))
        case .newMeld, .free:
            perform(state.phase == .draw ? actions.takePile(with: cards) : actions.lay(cards))
        }
    }

    private func toggle(_ card: Card) {
        show(nil)
        if selection.remove(card) == nil { selection.insert(card) }
    }

    /// Antes de comprar, o lixo é levado; depois, é onde se descarta.
    private func tapPile() {
        perform(state.phase == .draw ? actions.takePile(with: chosen) : actions.discard(chosen))
    }

    private func add(to index: Int) { perform(actions.add(chosen, to: index)) }

    /// Com cartas selecionadas, um jogo do jogador as recebe. Sem elas, e nos do adversário, o clique mostra os jogos de perto.
    private func tapMeld(_ team: Int, _ index: Int) {
        if team == 0, !chosen.isEmpty || takesPile(onto: index) { add(to: index) } else { showMelds(of: team) }
    }

    /// Se a carta de cima do lixo cabe nesse jogo e também em outro lugar: aí é o clique no jogo que escolhe.
    private func takesPile(onto index: Int) -> Bool {
        // A vez vem antes: as jogadas possíveis olham a mão de quem joga.
        isMyTurn && state.phase == .draw && state.options.pile == .closed
            && BuracoRules.pileMoves(in: state).count > 1 && actions.canTakePile(onto: index)
    }

    private func showMelds(of team: Int) {
        show(nil)
        inspected = team
    }

    private func closeMelds() {
        inspected = nil
        isFocused = true
    }

    private func lay(_ cards: [Card]) { perform(actions.lay(cards)) }

    private func perform(_ attempt: BuracoAttempt) {
        guard state.phase != .over else { return }
        guard canAct else { return show("Aguarde a sua vez.") }
        switch attempt {
        case .move(let move):
            if play(move) { show(nil) }
        case .refused(let reason): show(reason)
        }
    }

    private func show(_ text: String?) {
        messageTask?.cancel()
        message = text
        guard let text else { return }
        AccessibilityNotification.Announcement(text).post()
        messageTask = Task {
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { message = nil }
        }
    }

    // MARK: Teclado

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        // Com os jogos à mostra, nenhuma tecla joga.
        if inspected != nil {
            guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
            if press.key == .escape || press.characters.lowercased() == "v" { closeMelds() }
            return .handled
        }
        if press.phase == .down, press.characters.lowercased() == "v", hasMelds, state.phase != .over || isSheetHidden,
           press.modifiers.isDisjoint(with: [.command, .control, .option]) {
            showMelds(of: 1)
            return .handled
        }
        if state.phase == .over {
            guard press.key == .return, !state.isMatchOver else { return .ignored }
            nextHand()
            return .handled
        }
        switch press.key {
        case .leftArrow: moveCursor(-1)
        case .rightArrow: moveCursor(1)
        case .space:
            // Segurar a tecla não pode ficar marcando e desmarcando.
            guard press.phase == .down else { return .handled }
            if isCursorVisible, let cursor, state.hands[0].contains(cursor) {
                toggle(cursor)
            } else {
                moveCursor(0)
            }
        case .escape:
            guard !selection.isEmpty || message != nil || isCursorVisible else { return .ignored }
            selection = []
            isCursorVisible = false
            show(nil)
        default:
            guard press.phase == .down, press.modifiers.isDisjoint(with: [.command, .control, .option]) else {
                return .ignored
            }
            if let number = Int(press.characters), (1...9).contains(number) {
                add(to: number - 1)
                return .handled
            }
            switch press.characters.lowercased() {
            case "c": perform(actions.draw())
            case "l": perform(actions.takePile(with: chosen))
            case "b": lay(chosen)
            case "d": discard()
            default: return .ignored
            }
        }
        return .handled
    }

    /// O primeiro toque só mostra onde o cursor está.
    private func moveCursor(_ delta: Int) {
        let hand = hand
        guard !hand.isEmpty else { return }
        if let cursor, let index = hand.firstIndex(of: cursor) {
            if isCursorVisible { self.cursor = hand[min(max(index + delta, 0), hand.count - 1)] }
        } else {
            cursor = delta < 0 ? hand.last : hand.first
        }
        isCursorVisible = true
        if let cursor { AccessibilityNotification.Announcement(cursor.name).post() }
    }

    /// A selecionada ou, sem seleção, a que está sob o cursor.
    private func discard() {
        var cards = chosen
        if cards.isEmpty, isCursorVisible, let cursor, state.hands[0].contains(cursor) { cards = [cursor] }
        perform(actions.discard(cards))
    }

    private func nextHand() {
        _ = play(.nextHand)
    }

    // MARK: Botões e avisos

    /// Durante a rodada, as jogadas; com o placar fechado, só o que ainda dá para fazer.
    private var controls: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                if state.phase == .over {
                    if isSheetHidden {
                        Button("Ver o placar") { isSheetHidden = false }
                        meldsButton
                        if !state.isMatchOver { Button("Próxima rodada", action: nextHand) }
                    }
                } else {
                    playButtons
                }
            }
            .buttonStyle(.action)
        }
    }

    @ViewBuilder private var playButtons: some View {
        Button("Comprar") { perform(actions.draw()) }
            .disabled(!isMyTurn || state.phase != .draw)
            .help("Comprar do monte (C)")
        Button("Levar o lixo") { perform(actions.takePile(with: chosen)) }
            .disabled(!isMyTurn || state.phase != .draw || state.pile.isEmpty)
            .help("Levar o lixo (L)")
        Button("Baixar") { lay(chosen) }
            .disabled(!isMyTurn || state.phase != .play || selection.isEmpty)
            .help("Baixar as cartas selecionadas (B)")
        Button("Descartar", action: discard)
            .disabled(!isMyTurn || state.phase != .play
                || !(selection.count == 1 || (selection.isEmpty && isCursorVisible)))
            .help("Descartar a carta selecionada (D)")
        meldsButton
        Button {
            sortsByRank.toggle()
        } label: {
            Image(systemName: sortsByRank ? "textformat.123" : "suit.spade.fill")
                .frame(width: 26)
        }
        .help(sortsByRank ? "Ordenada por valor. Ordenar por naipe" : "Ordenada por naipe. Ordenar por valor")
        .accessibilityLabel(sortsByRank ? "Ordenar a mão por naipe" : "Ordenar a mão por valor")
    }

    private var hasMelds: Bool { state.melds.contains { !$0.isEmpty } }

    private var meldsButton: some View {
        Button("Ver jogos") { showMelds(of: 1) }
            .disabled(!hasMelds)
            .help("Ver de perto os jogos dos dois lados (V)")
    }

    private var status: some View {
        HStack(spacing: 5) {
            if let message {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Theme.error)
                Text(message).fontWeight(.semibold)
            } else {
                Text(hint).foregroundStyle(Theme.quietInk)
            }
        }
        .font(.system(size: 12))
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }

    private var hint: String {
        if state.phase == .over { return state.isMatchOver ? "Partida encerrada." : "Rodada encerrada." }
        guard state.turn == 0 else { return "\(BuracoNames(state.options).turn(of: state.turn))." }
        if state.phase == .play { return "Baixe o que quiser e termine com um descarte." }
        if state.pile.isEmpty { return "Sua vez: compre do monte." }
        // Só conta o lixo quando é a vez do jogador: a conta olha a mão de quem joga.
        return canAct && !BuracoRules.pileMoves(in: state).isEmpty
            ? "Sua vez: compre do monte. Você também pode levar o lixo."
            : state.options.pile == .open
                ? "Sua vez: compre do monte ou leve o lixo."
                : state.options.pileNeedsHandCard
                    ? "Sua vez: compre do monte, ou leve o lixo usando a carta de cima com outra da mão."
                    : "Sua vez: compre do monte, ou use a carta de cima para levar o lixo."
    }

    // MARK: Placar

    private var nextAction: (() -> Void)? {
        if state.isMatchOver { return nil }
        return { nextHand() }
    }

    private var shade: some View {
        Color.black.opacity(0.25)
            .contentShape(Rectangle())
            .accessibilityHidden(true)
            // Cobre também a margem da moldura.
            .padding(-20)
    }

    @ViewBuilder private var scoreSheet: some View {
        if let result = state.results.last, !isSheetHidden {
            ZStack {
                shade
                BuracoScoreSheet(
                    state: state, result: result, next: nextAction, hide: { isSheetHidden = true })
                    .padding(8)
            }
            .transition(.opacity)
            .animation(reduceMotion ? nil : .smooth, value: isSheetHidden)
        }
    }
}
