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
    /// O jogador está escolhendo em que jogo as cartas entram.
    @State private var choice: Choice?
    /// Os jogos que o jogador montou para a primeira baixada e ainda não confirmou.
    @State private var draft: BuracoRules.Draft?
    @State private var message: String?
    @State private var messageTask: Task<Void, Never>?
    @State private var isSheetHidden = false
    /// O lado cujos jogos aparecem primeiro na janela de jogos, se ela está aberta.
    @State private var inspected: Int?
    @AppStorage("buraco.sortByRank") private var sortsByRank = false
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A montagem, só enquanto a partida está como quando ela começou: desfazer ou outra jogada a esquecem.
    private var building: BuracoRules.Draft? { draft?.state == state ? draft : nil }
    /// A mesa como aparece, com os jogos montados no lugar.
    private var shown: BuracoRules.State { building?.shown ?? state }
    private var hand: [Card] { sortsByRank ? shown.hands[0].sortedByRank() : shown.hands[0].sortedForHand() }
    /// A seleção na ordem da mão.
    private var chosen: [Card] { hand.filter(selection.contains) }
    private var actions: BuracoActions { BuracoActions(state: state, draft: building) }
    private var isMyTurn: Bool { canAct && state.turn == 0 && state.phase != .over }

    /// O que espera um lugar na mesa.
    private enum Choice: Equatable {
        /// A carta de cima do lixo fechado, com as que o jogador selecionar.
        case pile(Card)
        /// Estas cartas da mão.
        case hand([Card])
    }

    /// A escolha em andamento, só enquanto ela ainda faz sentido: outra seleção ou outra carta em cima do lixo a desfazem.
    private var placing: Choice? {
        guard isMyTurn, let choice else { return nil }
        let isCurrent = switch choice {
        case .pile(let card): needsTop && state.pile.last == card
        case .hand(let cards): !needsTop && cards == chosen
        }
        return isCurrent ? choice : nil
    }

    /// A carta de cima do lixo ainda não foi usada nem trocada por uma do monte.
    private var needsTop: Bool { building?.needsTop ?? (state.phase == .draw) }

    private var pickedFromPile: Card? { if case .pile(let card) = placing { card } else { nil } }

    /// Os lugares realçados durante a escolha e, na montagem, assim que a seleção serve.
    private var targets: Set<BuracoRules.Target> {
        placing != nil || isMyTurn && building != nil && !selection.isEmpty ? actions.targets(for: chosen) : []
    }

    var body: some View {
        GeometryReader { proxy in
            let (building, shown) = (building, shown)
            let layout = BuracoLayout(state: shown, hand: hand, size: proxy.size, hidesPile: building?.usesTop ?? false)
            let targets = targets
            ZStack(alignment: .topLeading) {
                BuracoAreas(state: shown, draft: building, layout: layout)
                table(layout)
                BuracoOverlays(
                    state: shown, draft: building, layout: layout, showsNumbers: isFocused, targets: targets,
                    cursor: BuracoCursor(card: cursor, isVisible: isCursorVisible && isFocused,
                                         isSelected: cursor.map(selection.contains) ?? false),
                    tapMeld: tapMeld, draw: { perform(actions.draw()) }, tapPile: tapPile)
                controls.placed(in: layout.controlsFrame)
                status(targets).placed(in: layout.statusFrame)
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
        .onChange(of: state.phase) { choice = nil }
        .onChange(of: state) { if building == nil { draft = nil } }
        // Desfazer ou recomeçar saem do placar: o próximo precisa aparecer de novo.
        .onChange(of: state.phase) { if state.phase == .over { inspected = nil } else { isSheetHidden = false } }
        .onChange(of: state.handNumber) {
            inspected = nil
            selection = []
            cursor = nil
            choice = nil
            show(nil)
        }
    }

    private func table(_ layout: BuracoLayout) -> some View {
        CardTable(
            metrics: layout.metrics,
            placements: layout.placements,
            zones: layout.zones,
            selection: selection.union(pickedFromPile.map { [$0] } ?? []),
            lift: { card in
                // A de cima do lixo fechado também se arrasta, com as que foram selecionadas para ir com ela.
                if layout.places[card] == .pile { return card == liftableTop ? [card] + chosen : [] }
                // Uma carta de um jogo montado não está mais na mão: para tirá-la, desfaz-se o jogo.
                guard layout.places[card] == .hand else { return [] }
                // A carta pega vem primeiro: é por ela que a mesa mede onde o grupo caiu.
                return selection.contains(card) ? [card] + chosen.filter { $0 != card } : [card]
            },
            canDrop: { _, zone in isMyTurn && zone != .stock },
            onDrop: drop,
            onTapCard: { tap($0, layout: layout) },
            onTapZone: tap)
    }

    private var liftableTop: Card? {
        isMyTurn && state.phase == .draw && state.options.pile == .closed && needsTop ? state.pile.last : nil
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
        case .newMeld: placeInNew()
        case .free: break
        }
    }

    private func drop(_ cards: [Card], _ zone: BuracoLayout.Zone) {
        isFocused = true
        let fromHand = cards.filter(state.hands[0].contains)
        // A carta de cima do lixo, solta de volta nele.
        if zone == .pile, fromHand.count < cards.count { return }
        switch zone {
        case .stock: break
        case .pile: perform(state.phase == .draw ? actions.takePile(with: fromHand) : actions.discard(fromHand), with: fromHand)
        case .meld(let index): perform(actions.lay(fromHand, into: .meld(index)), with: fromHand)
        case .newMeld: perform(actions.lay(fromHand, into: .new), with: fromHand)
        case .free: perform(actions.lay(fromHand), with: fromHand)
        }
    }

    private func toggle(_ card: Card) {
        show(nil)
        if selection.remove(card) == nil { selection.insert(card) }
    }

    /// Antes de comprar, o lixo é levado; depois, é onde se descarta.
    private func tapPile() {
        if state.phase == .draw { takePile() } else { perform(actions.discard(chosen)) }
    }

    /// Com a carta de cima já escolhida e nada selecionado, o segundo pedido desiste dela.
    private func takePile() {
        if pickedFromPile != nil, chosen.isEmpty {
            choice = nil
            show(nil)
        } else {
            perform(actions.takePile(with: chosen))
        }
    }

    private func add(to index: Int) { perform(actions.lay(chosen, into: .meld(index))) }

    /// Antes de comprar, baixar só vale com a carta de cima do lixo já escolhida: quem esqueceu de comprar não leva o lixo sem querer.
    private func placeInNew() { perform(actions.lay(chosen, into: .new, takingPile: pickedFromPile != nil)) }

    /// Com cartas escolhidas, da mão ou do lixo, um jogo do jogador as recebe. Sem elas, e nos do adversário, o clique mostra
    /// os jogos de perto. Um jogo montado, sem nada escolhido, volta para a mão.
    private func tapMeld(_ team: Int, _ index: Int) {
        if team == 0, !chosen.isEmpty || pickedFromPile != nil || building != nil { add(to: index) } else { showMelds(of: team) }
    }

    private func showMelds(of team: Int) {
        show(nil)
        inspected = team
    }

    private func closeMelds() {
        inspected = nil
        isFocused = true
    }

    private func confirm() { perform(actions.confirm()) }

    private func cancelDraft() {
        draft = nil
        choice = nil
        show(nil)
        AccessibilityNotification.Announcement("Montagem cancelada. As cartas voltaram.").post()
    }

    private func layChosen() { perform(actions.lay(chosen, takingPile: pickedFromPile != nil)) }

    /// `cards` são as da jogada tentada: se falta escolher o lugar, elas ficam selecionadas.
    private func perform(_ attempt: BuracoAttempt, with cards: [Card]? = nil) {
        guard state.phase != .over else { return }
        guard canAct else { return show("Aguarde a sua vez.") }
        switch attempt {
        case .move(let move):
            if play(move) {
                choice = nil
                draft = nil
                show(nil)
            }
        case .choose(let reason):
            let cards = cards.map { hand.filter($0.contains) } ?? chosen
            selection = Set(cards)
            choice = needsTop ? state.pile.last.map(Choice.pile) : .hand(cards)
            show(reason)
            if reason == nil { AccessibilityNotification.Announcement(choiceHint(for: cards, actions.targets(for: cards))).post() }
        case .build(let next):
            draft = next.melds.isEmpty ? nil : next
            choice = nil
            show(nil)
            AccessibilityNotification.Announcement(next.melds.isEmpty ? "Nenhum jogo montado." : draftHint(next)).post()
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
            if isCursorVisible, let cursor, hand.contains(cursor) {
                toggle(cursor)
            } else {
                moveCursor(0)
            }
        case .return:
            guard building != nil else { return .ignored }
            if press.phase == .down { confirm() }
        case .escape:
            // O primeiro Esc limpa a seleção; o segundo devolve os jogos montados.
            if building != nil, selection.isEmpty, placing == nil {
                if press.phase == .down { cancelDraft() }
                return .handled
            }
            guard !selection.isEmpty || message != nil || isCursorVisible || placing != nil else { return .ignored }
            selection = []
            choice = nil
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
            case "l": if state.phase == .draw { takePile() } else { perform(actions.takePile(with: chosen)) }
            case "n": placeInNew()
            case "b": layChosen()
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
        if cards.isEmpty, isCursorVisible, let cursor, hand.contains(cursor) { cards = [cursor] }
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
                } else if let building {
                    draftButtons(building)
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
        Button("Levar o lixo", action: takePile)
            .disabled(!isMyTurn || state.phase != .draw || state.pile.isEmpty)
            .help("Levar o lixo (L)")
        Button("Baixar", action: layChosen)
            .disabled(!isMyTurn || selection.isEmpty || state.phase != .play && pickedFromPile == nil)
            .help("Baixar as cartas selecionadas (B)")
        Button("Descartar", action: discard)
            .disabled(!isMyTurn || state.phase != .play
                || !(selection.count == 1 || (selection.isEmpty && isCursorVisible)))
            .help("Descartar a carta selecionada (D)")
        meldsButton
        sortButton
    }

    /// Enquanto se monta a primeira baixada, só se monta, confirma ou cancela.
    @ViewBuilder private func draftButtons(_ draft: BuracoRules.Draft) -> some View {
        Button("Montar jogo", action: layChosen)
            .disabled(!isMyTurn || selection.isEmpty)
            .help("Montar um jogo com as cartas selecionadas (B)")
        Button(draft.confirmation, action: confirm)
            .disabled(!isMyTurn || draft.move == nil)
            .help("\(draft.confirmation) (Return)")
        Button("Cancelar", action: cancelDraft)
            .help("Devolver todas as cartas dos jogos montados (Esc)")
        meldsButton
        sortButton
    }

    private var sortButton: some View {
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

    private func status(_ targets: Set<BuracoRules.Target>) -> some View {
        HStack(spacing: 5) {
            if let message {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Theme.error)
                Text(message).fontWeight(.semibold)
            } else {
                // Durante a escolha, é o que falta fazer.
                let isBusy = placing != nil || building != nil
                Text(placing != nil ? choiceHint(for: chosen, targets) : building.map(draftHint) ?? hint)
                    .fontWeight(isBusy ? .semibold : .regular)
                    .foregroundStyle(isBusy ? Theme.ink : Theme.quietInk)
            }
        }
        .font(.system(size: 12))
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }

    /// O que falta para as cartas entrarem na mesa.
    private func choiceHint(for cards: [Card], _ targets: Set<BuracoRules.Target>) -> String {
        let top = needsTop ? state.pile.last : nil
        let melds = targets.count { $0 != .new }
        if let top, cards.isEmpty, !actions.topGoesAlone {
            return "Selecione o que vai com \(top.name) e clique \(melds == 0 ? "no +" : "no jogo que recebe")."
        }
        if targets.isEmpty { return "Essas cartas não servem\(top.map { " com \($0.name)" } ?? ""). Troque a seleção." }
        if melds == 0 {
            return state.needsOpening(team: 0) ? "Clique no + para montar esse jogo." : "Clique no + para baixar um jogo novo."
        }
        return (melds == 1 ? "Clique no jogo realçado" : "Clique em um dos jogos realçados")
            + (targets.contains(.new) ? ", ou no + para um jogo novo." : ".")
    }

    /// Quanto a montagem soma e o que falta para confirmar.
    private func draftHint(_ draft: BuracoRules.Draft) -> String {
        if draft.needsTop, let top = draft.top { return "Selecione o que vai com \(top.name) e clique no +." }
        if draft.missing > 0 {
            return "Somam \(tally(draft.points)) de \(tally(state.options.openingMinimum)) pontos. Selecione outro jogo e clique no +."
        }
        // A soma basta, mas a mão ficaria com cartas de menos.
        if draft.move == nil, case .refused(let reason) = BuracoActions(state: state, draft: draft).confirm() { return reason }
        return "Somam \(tally(draft.points)) pontos. Confirme, ou clique em um jogo montado para desfazê-lo."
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

extension BuracoRules.Draft {
    /// O que a confirmação faz, no botão e no aviso.
    var confirmation: String { top == nil ? "Baixar os jogos" : "Levar o lixo" }
    /// A carta de cima do lixo está em um dos jogos montados.
    var usesTop: Bool { top != nil && !needsTop }
}
