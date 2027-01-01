import CardCore
import CardUI
import FairRules
import SuiteCore
import SuiteUI
import SwiftUI

/// A mesa: o placar à esquerda, as prendas em cima e, embaixo, a rodada ou a barraca.
struct FairBoard: View {
    let state: FairState
    let session: GameSession<FairRules>

    enum Order: String { case rank, suit }

    /// A fila: as cartas escolhidas, na ordem em que foram escolhidas, que é a ordem em que contam.
    @State private var selected: [Card] = []
    @State private var countTask: Task<Void, Never>?
    @AppStorage("fair-ordem") private var order = Order.rank
    /// Quantas parcelas da conta já apareceram; `nil` quando não está contando.
    @State private var counting: Int?
    /// A prenda cujo quadro está aberto.
    @State private var openTrinket: Int?
    @State private var isShowingHands = false
    @State private var isShowingDeck = false
    /// A janela menor com a barra lateral aberta deixa uns 500 pontos para a mesa.
    @State private var isNarrow = false
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var hand: [FairCard] {
        let suitFirst = order == .suit
        return state.hand.compactMap(state.card).sorted { a, b in
            func key(_ card: FairCard) -> (Int, Int, Int) {
                let rank = card.card.rank!, height = rank == .ace ? 14 : rank.rawValue
                let suit = card.card.suit!.rawValue
                return suitFirst ? (suit, height, card.card.deck) : (height, suit, card.card.deck)
            }
            return key(a) > key(b)
        }
    }

    private var isRoundShown: Bool { !state.isShopping || counting != nil }

    var body: some View {
        HStack(alignment: .top, spacing: isNarrow ? 10 : 16) {
            scorePanel
            VStack(spacing: 12) {
                trinketRow
                if state.pending != nil {
                    FairPicker(state: state, session: session)
                } else if isRoundShown {
                    round
                } else {
                    FairShop(state: state, session: session, isNarrow: isNarrow)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onGeometryChange(for: Bool.self) { $0.size.width < 640 } action: { isNarrow = $0 }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        // Só a tecla apertada: repetida, ela pularia a conta e sairia da barraca.
        .onKeyPress(phases: .down, action: handle)
        .onAppear { isFocused = true }
        .onChange(of: state.hand) { selected.removeAll { !state.hand.contains($0) } }
        .onChange(of: state.handsPlayed) { old, new in
            // Desfazer não reconta; só uma mão nova.
            if new == old + 1 { count() } else { stopCounting() }
        }
        .onDisappear { stopCounting() }
    }

    // MARK: Placar

    private var scorePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Noite \(state.night) de \(FairState.nights)").font(.headline)
            Text("\(state.stage.name) · meta \(state.target.formatted(.number.locale(.init(identifier: "pt_BR"))))").font(.subheadline)
            Text(shownScore.formatted(.number.locale(.init(identifier: "pt_BR"))))
                .font(.system(size: isNarrow ? 26 : 34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .accessibilityLabel("Pontos da rodada: \(tally(shownScore))")
            ProgressView(value: Double(min(shownScore, state.target)), total: Double(max(1, state.target)))
            if !isRoundShown {
                let next = FairRules.nextRound(after: state)
                Text("A seguir: \(next.stage.name) · meta \(next.target.formatted(.number.locale(.init(identifier: "pt_BR"))))")
                    .font(.subheadline.weight(.semibold))
            }
            LabeledContent("Mãos", value: "\(state.handsLeft)")
            LabeledContent("Descartes", value: "\(state.discardsLeft)")
            LabeledContent("Dinheiro", value: "R$ \(tally(state.money))")
            VStack(alignment: .leading, spacing: 2) {
                Text(state.stage == .auction ? "Leilão: \(state.auctioneer.name)"
                     : "No leilão desta noite: \(state.auctioneer.name)")
                    .font(.caption.weight(.semibold))
                Text(state.auctioneer.text).font(.caption)
            }
            .foregroundStyle(state.rule == nil ? AnyShapeStyle(Theme.quietInk) : AnyShapeStyle(Theme.errorInk))
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Tipos de mão", systemImage: "list.number") { isShowingHands = true }
                .popover(isPresented: $isShowingHands) { FairHandList(state: state) }
            Button("Baralho (\(state.deck.count))", systemImage: "rectangle.stack") { isShowingDeck = true }
                .popover(isPresented: $isShowingDeck) { FairDeckList(state: state) }
        }
        .buttonStyle(.glass)
        .frame(width: isNarrow ? 128 : 180)
    }

    private var shownScore: Int {
        guard counting != nil, let tally = state.lastTally else { return state.score }
        return state.score - tally.total
    }

    // MARK: Prendas

    private var trinketRow: some View {
        let lit: Int? =
            if let counting, counting > 0, let tally = state.lastTally, counting <= tally.steps.count,
               case .trinket(let slot) = tally.steps[counting - 1].source { slot } else { nil }
        return HStack(spacing: isNarrow ? 4 : 8) {
            ForEach(0..<FairState.trinketSlots, id: \.self) { slot in
                if state.trinkets.indices.contains(slot) {
                    let owned = state.trinkets[slot]
                    Button { openTrinket = slot } label: {
                        TrinketTile(kind: owned.kind, counter: owned.counter, isActive: lit == slot, isNarrow: isNarrow)
                    }
                    .buttonStyle(.plain)
                    .help("\(owned.kind.name): \(owned.kind.text)")
                    .popover(isPresented: Binding(get: { openTrinket == slot }, set: { if !$0 { openTrinket = nil } })) {
                        details(slot, owned)
                    }
                } else {
                    Text("Vaga")
                        .font(.caption)
                        .foregroundStyle(Theme.quietInk)
                        .frame(maxWidth: 112)
                        .frame(height: 92)
                        .background {
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(Theme.faintInk, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                        }
                        .accessibilityLabel("Vaga de prenda livre")
                }
            }
        }
    }

    private func details(_ slot: Int, _ owned: OwnedTrinket) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(owned.kind.name).font(.headline)
            Text(owned.kind.rarity.name).font(.caption).foregroundStyle(owned.kind.tint)
            Text(owned.kind.text).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Mover para a esquerda", systemImage: "arrow.left") {
                    if session.play(.shift(slot, by: -1)) { openTrinket = slot - 1 }
                }
                .disabled(slot == 0)
                Button("Mover para a direita", systemImage: "arrow.right") {
                    if session.play(.shift(slot, by: 1)) { openTrinket = slot + 1 }
                }
                .disabled(slot >= state.trinkets.count - 1)
                Spacer()
                Button("Vender por R$ \(owned.kind.sellPrice)") {
                    openTrinket = nil
                    session.play(.sell(slot))
                }
            }
            .labelStyle(.iconOnly)
        }
        .padding(14)
        .frame(width: 280)
    }

    // MARK: Rodada

    private var round: some View {
        GeometryReader { proxy in
            let cards = hand
            let count = CGFloat(max(9, cards.count))
            let width = max(38, min(150, (proxy.size.width + 6) / count - 6, (proxy.size.height - 110) / 2.9))
            let spacing = min(6, (proxy.size.width - CGFloat(cards.count) * width) / CGFloat(max(1, cards.count - 1)))
            VStack(spacing: 10) {
                FairCounter(state: state, selection: selected, counting: counting, width: width * 0.78)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                HStack(alignment: .bottom, spacing: spacing) {
                    ForEach(cards, id: \.card) { card in
                        let place = selected.firstIndex(of: card.card)
                        Button { toggle(card.card) } label: {
                            FairCardView(card: card, width: width)
                        }
                        .buttonStyle(.plain)
                        .overlay(alignment: .top) {
                            if let place {
                                Text("\(place + 1)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Theme.onBlock)
                                    .frame(width: 20, height: 20)
                                    .background(Theme.block, in: .circle)
                                    .offset(y: -21)
                                    .allowsHitTesting(false)
                            }
                        }
                        .offset(y: place == nil ? 0 : -16)
                        .accessibilityAddTraits(place == nil ? [] : .isSelected)
                        .accessibilityValue(place.map { "\($0 + 1)º da fila" } ?? "")
                    }
                }
                .padding(.top, 36)
                .animation(reduceMotion ? nil : Theme.motion, value: selected)
                .animation(reduceMotion ? nil : Theme.motion, value: state.hand)
                actions
            }
        }
    }

    private var actions: some View {
        // Sem largura para os nomes, ficam só os símbolos.
        ViewThatFits(in: .horizontal) {
            actionRow.labelStyle(.titleAndIcon)
            actionRow.labelStyle(.iconOnly)
        }
    }

    private var actionRow: some View {
        GlassEffectContainer {
            HStack(spacing: isNarrow ? 8 : 12) {
                Button("Jogar mão", systemImage: "play.fill") { play() }
                    .buttonStyle(.mainAction)
                    .disabled(counting != nil || !FairRules.canPlay(selected, in: state))
                    .help("Jogar mão (Return)")
                Button("Descartar", systemImage: "trash") { discard() }
                    .buttonStyle(.action)
                    .disabled(counting != nil || selected.isEmpty || state.discardsLeft == 0 || state.isShopping)
                    .help("Descartar (D)")
                Picker("Ordem", selection: $order) {
                    Text("Valor").tag(Order.rank)
                    Text("Naipe").tag(Order.suit)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .fixedSize()
            .controlSize(.large)
        }
    }

    // MARK: Ações

    private func toggle(_ card: Card) {
        isFocused = true
        if let index = selected.firstIndex(of: card) {
            selected.remove(at: index)
        } else if selected.count < FairState.cardsPerHand {
            selected.append(card)
        }
    }

    private func play() {
        guard session.acceptsInput, counting == nil else { return }
        if session.play(.play(selected)) { selected = [] }
    }

    private func discard() {
        guard session.acceptsInput, counting == nil, !selected.isEmpty else { return }
        if session.play(.discard(selected)) { selected = [] }
    }

    /// Mostra a conta parcela a parcela.
    private func count() {
        stopCounting()
        guard let tally = state.lastTally, !reduceMotion else { return }
        counting = 0
        // Contas longas andam mais depressa, para não passar de uns três segundos.
        let pause = min(0.3, 3 / Double(tally.steps.count + 1))
        countTask = Task {
            for step in 1...(tally.steps.count + 2) {
                try? await Task.sleep(for: .seconds(pause))
                if Task.isCancelled { return }
                withAnimation(.snappy(duration: 0.15)) { counting = min(step, tally.steps.count) }
            }
            counting = nil
        }
    }

    private func stopCounting() {
        countTask?.cancel()
        countTask = nil
        counting = nil
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]), !session.status.isFinished,
              state.pending == nil
        else { return .ignored }
        // Qualquer tecla apressa a conta.
        if counting != nil {
            stopCounting()
            return .handled
        }
        if state.isShopping {
            switch press.characters.lowercased() {
            case "r": session.play(.reroll)
            default:
                guard press.key == .return else { return .ignored }
                session.play(.leaveShop)
            }
            return .handled
        }
        if press.key == .return {
            play()
        } else if let place = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "="].firstIndex(of: press.characters),
                  hand.indices.contains(place) {
            toggle(hand[place].card)
        } else {
            switch press.characters.lowercased() {
            case "d": discard()
            case "s": order = order == .rank ? .suit : .rank
            default: return .ignored
            }
        }
        return .handled
    }
}
