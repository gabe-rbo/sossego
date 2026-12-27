import SuiteCore
import SuiteUI
import SwiftUI
import TropeadaRules

/// A mesa: o mapa, os painéis e tudo o que a pessoa faz com mouse e teclado.
struct TropeadaBoard: View {
    let state: TropeadaState
    let session: GameSession<TropeadaRules>
    let layout: TropeadaLayout

    private enum Zone { case map, cards, orders }

    private struct Stamp: Equatable {
        var cursor: Int
        var state: TropeadaState
    }

    /// Trilha escolhida e o jeito de pagar marcado.
    @State private var selected: Int?
    @State private var payment = 0
    /// Encomendas marcadas na escolha, a apontada e a do teclado.
    @State private var picked: Set<Int> = []
    @State private var offerHover: Int?
    @State private var offerCursor: Int?
    @State private var isAsking = false
    @State private var hoverTrail: Int?
    @State private var hoverTown: Int?
    @State private var hoverOrder: Int?
    @State private var hoverCard: Int?
    @State private var zone = Zone.map
    @State private var usesKeys = false
    @State private var mapCursor: Int?
    @State private var cardCursor = 0
    /// 0 é pedir encomendas; o resto são as suas.
    @State private var orderCursor = 0
    @State private var warning: String?
    /// O que a pessoa acabou de tirar.
    @State private var note: String?
    @State private var hidesScore = false
    /// A trilha que brilha, e em qual jogada foi aberta.
    @State private var flash: (trail: Int, move: Int)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool

    private var table: TropeadaTable { state.seen(by: 0) }
    private var me: TropeadaPlayer { table.players[0] }
    private var myOrders: [Int] { me.orders ?? [] }
    private var canAct: Bool { !table.isOver && table.turn == 0 && session.acceptsInput }
    private var frame: TropeadaFrame { TropeadaFrame(size: layout.map.size) }

    private var offer: (orders: [Int], keep: Int)? {
        if canAct, case let .choosing(offer?, _, keep) = table.phase { (offer, keep) } else { nil }
    }

    private var openable: [Int] {
        guard canAct, table.phase == .turn else { return [] }
        return TropeadaMap.trails.indices.filter { !table.payments(for: $0).isEmpty }
    }

    private var recent: Set<Int> {
        Set(state.lastPlayed.indices.dropFirst().compactMap { seat in
            if case .opened(let trail, _) = state.lastPlayed[seat]?.deed { trail } else { nil }
        })
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            map
            TropeadaPlayers(table: table, played: state.lastPlayed, totals: state.scores?.map(\.total), isWide: layout.isWide,
                             width: layout.players.width / layout.scale)
                .modifier(TropeadaPlaced(rect: layout.players, scale: layout.scale))
            TropeadaMarket(table: table, canAct: canAct, cursor: usesKeys && zone == .cards ? cardCursor : nil,
                           draw: { draw($0) }, hover: { hoverCard = $0 })
                .modifier(TropeadaPlaced(rect: layout.market, scale: layout.scale))
            TropeadaHand(hand: me.hand ?? Load())
                .modifier(TropeadaPlaced(rect: layout.hand, scale: layout.scale))
            panel.modifier(TropeadaPlaced(rect: layout.panel, scale: layout.scale))
            if table.isOver && !hidesScore { score }
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: key)
        .onAppear { isFocused = true }
        .onChange(of: Stamp(cursor: session.match?.cursor ?? 0, state: state)) { old, new in advance(old, new) }
    }

    // MARK: Mapa

    private var map: some View {
        ZStack(alignment: .topLeading) {
            TropeadaRelief(frame: frame).equatable()
            TropeadaTrails(frame: frame, owners: table.owners, players: table.players.count,
                           openable: Set(openable), recent: recent).equatable()
            if let flash { TropeadaFlash(frame: frame, trail: flash.trail).id(flash.move) }
            TropeadaMarks(
                frame: frame, hover: hoverTrail, selected: selected,
                cursor: usesKeys && zone == .map && offer == nil ? mapCursor : nil,
                town: hoverTown,
                order: offer.flatMap { _ in offerHover ?? offerCursor.map { offer!.orders[$0] } } ?? markedOrder,
                offers: offer.map { offer in
                    offer.orders.enumerated().map { ($0.element, $0.offset + 1, picked.contains($0.element)) }
                } ?? [])
            TropeadaPointer(handler: handle)
            TropeadaVoice(frame: frame, labels: voice, choose: { choose($0) }).equatable()
        }
        .frame(width: layout.map.width, height: layout.map.height)
        .clipShape(.rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(TropeadaArt.edge, lineWidth: 1).allowsHitTesting(false))
        .position(x: layout.map.midX, y: layout.map.midY)
    }

    private var voice: [String] {
        let table = table
        return TropeadaMap.trails.indices.map {
            "Trilha \(TropeadaWords.trail($0)): \(TropeadaWords.facts($0)). \(TropeadaWords.status($0, table))"
        }
    }

    private var markedOrder: Int? {
        if let hoverOrder { return hoverOrder }
        guard usesKeys, zone == .orders, myOrders.indices.contains(orderCursor - 1) else { return nil }
        return myOrders[orderCursor - 1]
    }

    private func handle(_ event: TropeadaPointer.Event) {
        switch event {
        case .down(let location):
            isFocused = true
            usesKeys = false
            let p = frame.design(location)
            if let trail = TropeadaGeometry.trail(at: p) {
                choose(trail)
            } else {
                selected = nil
                warning = nil
            }
        case .moved(let location):
            let p = frame.design(location)
            let trail = TropeadaGeometry.trail(at: p)
            let town = trail == nil ? TropeadaGeometry.town(at: p) : nil
            if trail != hoverTrail {
                hoverTrail = trail
                if trail != nil { warning = nil }
            }
            if town != hoverTown { hoverTown = town }
        case .exited:
            hoverTrail = nil
            hoverTown = nil
        }
    }

    // MARK: Mudança na partida

    private func advance(_ old: Stamp, _ new: Stamp) {
        selected = nil
        warning = nil
        isAsking = false
        picked = []
        offerHover = nil
        offerCursor = nil
        hidesScore = false
        flash = nil
        guard new.cursor == old.cursor + 1 else {
            note = nil
            return
        }
        let before = old.state.seen(by: 0), after = new.state.seen(by: 0), seat = before.turn
        if !reduceMotion, let trail = after.owners.indices.first(where: { after.owners[$0] != before.owners[$0] }) {
            flash = (trail, new.cursor)
        }
        if seat == 0 {
            note = nil
            if after.players[0].handCount > before.players[0].handCount,
               let now = after.players[0].hand, let was = before.players[0].hand,
               let kind = (0...Load.lead).first(where: { now[$0] > was[$0] }) {
                let blind = session.match?.entries[new.cursor - 1].move == .drawDeck
                note = blind ? "Você tirou \(TropeadaArt.name(kind)) do monte."
                    : "Você pegou \(TropeadaArt.name(kind))."
                announce(note!)
            }
        } else if let last = new.state.lastPlayed[seat] {
            announce("\(tropeadaSeats[seat]) \(TropeadaWords.deed(last))")
        }
        if after.turnsLeft != nil, before.turnsLeft == nil { announce("Última volta!") }
    }

    private func announce(_ text: String) { AccessibilityNotification.Announcement(text).post() }

    // MARK: Jogadas

    private func warn(_ text: String) {
        warning = text
        announce(text)
    }

    private func commit(_ move: TropeadaRules.Move) {
        guard canAct, state.canPlay(move), session.play(move) else { return warn("Essa jogada não vale agora.") }
        selected = nil
        isAsking = false
    }

    /// `nil` é o monte.
    private func draw(_ slot: Int?) {
        usesKeys = usesKeys && zone == .cards
        guard !table.isOver else { return }
        guard canAct else { return warn("Espere a sua vez.") }
        guard offer == nil else { return warn("Primeiro escolha as encomendas.") }
        selected = nil
        isAsking = false
        warning = nil
        guard let slot else {
            return table.canDrawDeck ? commit(.drawDeck) : warn("Não há cartas no monte.")
        }
        if table.canDraw(open: slot) { return commit(.drawOpen(slot)) }
        warn(table.market[slot] == nil ? "Não há carta nesse lugar."
             : "A madrinha aberta vale a vez inteira: não pode ser a segunda carta.")
    }

    /// Escolhe uma trilha para abrir, ou diz por que não dá.
    private func choose(_ trail: Int) {
        guard offer == nil else { return }
        isAsking = false
        if canAct, !table.payments(for: trail).isEmpty {
            selected = trail
            payment = 0
            warning = nil
        } else {
            selected = nil
            warn("\(TropeadaWords.trail(trail)). \(TropeadaWords.status(trail, table))")
        }
    }

    private func confirmOpen() {
        guard let selected else { return }
        let options = table.payments(for: selected)
        guard options.indices.contains(payment) else { return }
        commit(.open(selected, options[payment]))
    }

    private func ask() {
        guard !table.isOver else { return }
        guard canAct else { return warn("Espere a sua vez.") }
        guard offer == nil else { return }
        guard table.canAskOrders else {
            return warn(table.phase == .secondDraw ? "Você já pegou uma carta: falta a segunda."
                        : "Não há mais encomendas para pedir.")
        }
        selected = nil
        warning = nil
        isAsking = true
    }

    private func toggle(_ order: Int) {
        warning = nil
        picked.formSymmetricDifference([order])
    }

    private func keep() {
        guard let offer else { return }
        guard picked.count >= offer.keep else {
            return warn("Fique com pelo menos \(offer.keep): marque mais \(offer.keep - picked.count).")
        }
        commit(.keep(picked.sorted()))
    }

    // MARK: Teclado

    private func key(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        if press.key == .escape {
            if table.isOver, !hidesScore {
                hidesScore = true
                return .handled
            }
            guard selected != nil || isAsking || warning != nil || !picked.isEmpty || usesKeys else { return .ignored }
            if selected == nil, !isAsking, warning == nil, picked.isEmpty { usesKeys = false }
            selected = nil
            isAsking = false
            warning = nil
            picked = []
            return .handled
        }
        if table.isOver { return .ignored }
        hoverTrail = nil
        let step: (CGFloat, CGFloat)? = switch press.key {
        case .leftArrow: (-1, 0)
        case .rightArrow: (1, 0)
        case .upArrow: (0, -1)
        case .downArrow: (0, 1)
        default: nil
        }
        let isConfirm = press.key == .return || press.key == .space
        let isTab = press.key == .tab || press.key == KeyEquivalent("\u{19}")
        let text = press.characters.lowercased()
        if let offer {
            usesKeys = true
            if let step {
                let d = step.0 + step.1 > 0 ? 1 : offer.orders.count - 1
                offerCursor = offerCursor.map { ($0 + d) % offer.orders.count } ?? 0
            } else if isTab {
                offerCursor = offerCursor.map { ($0 + 1) % offer.orders.count } ?? 0
            } else if let digit = Int(text), offer.orders.indices.contains(digit - 1) {
                toggle(offer.orders[digit - 1])
            } else if press.key == .space, let offerCursor {
                toggle(offer.orders[offerCursor])
            } else if isConfirm {
                keep()
            } else {
                return .ignored
            }
            return .handled
        }
        if let selected {
            let count = table.payments(for: selected).count
            if let step, count > 0 {
                payment = (payment + (step.0 + step.1 > 0 ? 1 : count - 1)) % count
                return .handled
            }
            if isConfirm {
                confirmOpen()
                return .handled
            }
            // Os números não compram carta por engano com uma trilha na mão.
            return isTab || Int(text) != nil ? .handled : .ignored
        }
        if isAsking, isConfirm {
            commit(.askOrders)
            return .handled
        }
        if isTab {
            isAsking = false
            let back = press.key != .tab || press.modifiers.contains(.shift)
            let zones: [Zone] = [.map, .cards, .orders]
            zone = usesKeys ? zones[(zones.firstIndex(of: zone)! + (back ? 2 : 1)) % 3] : zone
            usesKeys = true
        } else if let step {
            usesKeys = true
            warning = nil
            move(step.0, step.1)
        } else if isConfirm {
            guard canAct else { return .handled }
            if table.mustPass {
                commit(.pass)
            } else if !usesKeys {
                usesKeys = true
                move(0, 0)
            } else {
                switch zone {
                case .map: if let mapCursor { choose(mapCursor) } else { move(0, 0) }
                case .cards: draw(cardCursor == 5 ? nil : cardCursor)
                case .orders: if orderCursor == 0 { ask() }
                }
            }
        } else if let digit = Int(text), (0...5).contains(digit) {
            draw(digit == 0 ? nil : digit - 1)
        } else if text == "m" {
            draw(nil)
        } else if text == "e" {
            ask()
        } else {
            return .ignored
        }
        return .handled
    }

    private func move(_ dx: CGFloat, _ dy: CGFloat) {
        switch zone {
        case .map:
            let open = openable
            let list = open.isEmpty ? Array(TropeadaMap.trails.indices) : open
            guard let current = mapCursor, list.contains(current) else {
                mapCursor = list.first
                return
            }
            // No fim do mapa, volta para a outra ponta da lista.
            mapCursor = TropeadaGeometry.step(from: current, dx, dy, among: list)
                ?? list[(list.firstIndex(of: current)! + (dx + dy > 0 ? 1 : list.count - 1)) % list.count]
        case .cards:
            cardCursor = (cardCursor + (dx + dy > 0 ? 1 : dx + dy < 0 ? 5 : 0)) % 6
        case .orders:
            let count = myOrders.count + 1
            orderCursor = (orderCursor + (dx + dy > 0 ? 1 : dx + dy < 0 ? count - 1 : 0)) % count
        }
    }

    // MARK: Painel

    private var message: String {
        if let warning { return warning }
        if table.isOver { return "Fim de jogo." }
        if canAct, table.mustPass { return "Não há o que pegar, abrir nem pedir: só resta passar." }
        // Depois da primeira carta, o aviso fica, mesmo com o mouse ou o teclado sobre as cartas.
        if canAct, table.phase == .secondDraw, hoverTrail == nil, !(usesKeys && zone == .map) {
            return "\(note ?? "Você pegou uma carta.") Falta a segunda: uma aberta (madrinha não) ou o monte."
        }
        if let trail = hoverTrail ?? (usesKeys && zone == .map ? mapCursor : nil) {
            return "\(TropeadaWords.trail(trail)) · \(TropeadaWords.facts(trail)). \(TropeadaWords.status(trail, table))"
        }
        if let hoverTown { return TropeadaMap.towns[hoverTown].name }
        if let order = markedOrder {
            let done = table.isDone(order, by: 0)
            return "\(TropeadaWords.order(order)): vale \(TropeadaMap.orders[order].points). "
                + (done ? "Cumprida." : "Se não ligar as duas, perde os pontos.")
        }
        let slot = hoverCard ?? (usesKeys && zone == .cards ? cardCursor : nil)
        if let slot, canAct {
            if slot == 5 { return "Tirar do monte, sem ver (0 ou M)." }
            if let card = table.market[slot] {
                return card == Load.lead ? "Madrinha: vale qualquer carga; aberta, vale a vez inteira (\(slot + 1))."
                    : "Pegar \(TropeadaArt.name(card)) (\(slot + 1))."
            }
        }
        if usesKeys, zone == .orders, orderCursor == 0 { return "Return pede três encomendas novas." }
        if canAct {
            let others = state.lastPlayed.indices.dropFirst().compactMap { seat in
                state.lastPlayed[seat].map { "\(tropeadaSeats[seat]) \(TropeadaWords.deed($0))" }
            }
            return others.isEmpty ? "Sua vez: pegue cartas, abra uma trilha ou peça encomendas."
                : "Sua vez. " + others.joined(separator: " · ")
        }
        return "\(note.map { $0 + " " } ?? "")Vez de \(tropeadaSeats[table.turn])…"
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let offer {
                choice(offer.orders, keep: offer.keep)
            } else if let selected, canAct {
                payRow(selected)
            } else {
                status
                orders
            }
            if layout.isWide { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(TropeadaArt.ink)
        .controlSize(.small)
    }

    private func line(_ text: String, color: Color = TropeadaArt.ink) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(color)
            .lineLimit(layout.isWide ? 6 : 2)
            .minimumScaleFactor(0.8)
    }

    @ViewBuilder private var lastRound: some View {
        if let text = TropeadaWords.lastRound(table) {
            VStack(spacing: 0) {
                Text("ÚLTIMA VOLTA").font(.system(size: 10.5, weight: .heavy))
                if layout.isWide { Text(text).font(.system(size: 9.5, weight: .semibold)) }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(TropeadaArt.alert, in: .rect(cornerRadius: 6))
            .help(text)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Última volta. \(text)")
        }
    }

    private var status: some View {
        let stack = layout.isWide ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 6))
        return stack {
            lastRound
            if isAsking {
                line("Pedir três encomendas? Terá de ficar com pelo menos uma.")
            } else {
                line(message, color: warning == nil ? TropeadaArt.ink : Theme.error)
            }
            if !layout.isWide { Spacer(minLength: 0) }
            if isAsking {
                HStack {
                    Button("Não") { isAsking = false }.focusable(false)
                    Button("Pedir") { commit(.askOrders) }.buttonStyle(.borderedProminent).focusable(false)
                }
            } else if canAct, table.mustPass {
                Button("Passar") { commit(.pass) }.buttonStyle(.borderedProminent).focusable(false)
            } else if table.isOver, hidesScore {
                Button("Placar") { hidesScore = false }.focusable(false)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 30, maxHeight: layout.isWide ? nil : 30, alignment: .leading)
    }

    @ViewBuilder private var orders: some View {
        let askButton = Button { ask() } label: {
            Label("Pedir encomendas", systemImage: "envelope.badge").font(.system(size: 10, weight: .semibold))
                .labelStyle(AskStyle(showsTitle: layout.isWide))
        }
        .disabled(!canAct || !table.canAskOrders)
        .focusable(false)
        .help("Pedir encomendas (E)")
        .overlay(RoundedRectangle(cornerRadius: 6)
            .strokeBorder(Theme.selection, lineWidth: usesKeys && zone == .orders && orderCursor == 0 ? 2.5 : 0))
        if layout.isWide {
            askButton
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 3) { orderChips }
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: orderCursor) { follow(proxy) }
            }
        } else {
            HStack(spacing: 5) {
                askButton
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        HStack(spacing: 4) { orderChips }
                    }
                    .scrollIndicators(.never)
                    .onChange(of: orderCursor) { follow(proxy) }
                }
            }
            .frame(height: 28)
        }
    }

    private func follow(_ proxy: ScrollViewProxy) {
        if myOrders.indices.contains(orderCursor - 1) { proxy.scrollTo(myOrders[orderCursor - 1]) }
    }

    private var orderChips: some View {
        ForEach(myOrders, id: \.self) { order in
            TropeadaOrderChip(order: order, isDone: table.isDone(order, by: 0), isOver: table.isOver,
                           isMarked: markedOrder == order, isWide: layout.isWide)
                .onHover { inside in
                    if inside { hoverOrder = order } else if hoverOrder == order { hoverOrder = nil }
                }
        }
    }

    @ViewBuilder private func choice(_ offer: [Int], keep minimum: Int) -> some View {
        let header = layout.isWide ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 6))
        header {
            lastRound
            line(warning ?? "Escolha as encomendas: fique com pelo menos \(minimum) (teclas 1 a \(offer.count)). "
                 + "Não cumprida, ela tira pontos.", color: warning == nil ? TropeadaArt.ink : Theme.error)
            if !layout.isWide { Spacer(minLength: 0) }
            Button("Ficar com \(picked.count)") { keep() }
                .buttonStyle(.borderedProminent)
                .disabled(picked.count < minimum)
                .focusable(false)
        }
        .frame(maxWidth: .infinity, minHeight: 28, maxHeight: layout.isWide ? nil : 28, alignment: .leading)
        let tiles = layout.isWide ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        tiles {
            ForEach(Array(offer.enumerated()), id: \.element) { index, order in
                tile(order, number: index + 1, isCursor: usesKeys && offerCursor == index)
            }
        }
    }

    private func tile(_ order: Int, number: Int, isCursor: Bool) -> some View {
        let goal = TropeadaMap.orders[order], isPicked = picked.contains(order)
        return Button { toggle(order) } label: {
            HStack(spacing: 4) {
                Text("\(number)")
                    .font(.system(size: 9.5, weight: .heavy))
                    .foregroundStyle(isPicked ? .white : TropeadaArt.ink)
                    .frame(width: 14, height: 14)
                    .background(isPicked ? TropeadaArt.owner[0] : TropeadaArt.paper, in: .circle)
                VStack(alignment: .leading, spacing: 0) {
                    Text(TropeadaMap.towns[goal.from].name)
                    Text(TropeadaMap.towns[goal.to].name)
                }
                .font(.system(size: 9.5, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Text("\(goal.points)").font(.system(size: 13, weight: .heavy, design: .serif))
            }
            .foregroundStyle(TropeadaArt.ink)
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .background(isPicked ? TropeadaArt.owner[0].opacity(0.17) : TropeadaArt.panel, in: .rect(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(
                isCursor ? Theme.selection : isPicked ? TropeadaArt.owner[0] : TropeadaArt.edge,
                lineWidth: isCursor ? 3 : isPicked ? 2 : 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { inside in
            if inside { offerHover = order } else if offerHover == order { offerHover = nil }
        }
        .accessibilityLabel("Encomenda \(TropeadaWords.order(order)), \(goal.points) pontos")
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }

    @ViewBuilder private func payRow(_ trail: Int) -> some View {
        let options = table.payments(for: trail)
        let header = layout.isWide ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 6))
        header {
            lastRound
            line("\(TropeadaWords.trail(trail)): \(TropeadaWords.facts(trail)). "
                 + (options.count > 1 ? "Escolha como pagar." : "Confirme."))
            if !layout.isWide { Spacer(minLength: 0) }
            HStack(spacing: 6) {
                Button("Desistir") { selected = nil }.focusable(false)
                Button("Abrir") { confirmOpen() }.buttonStyle(.borderedProminent).focusable(false)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 30, maxHeight: layout.isWide ? nil : 30, alignment: .leading)
        if layout.isWide {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: 4)], spacing: 4) { chips(options) }
            }
            .scrollBounceBehavior(.basedOnSize)
        } else {
            HStack(spacing: 4) {
                // Muitos jeitos de pagar não cabem de uma vez: as setas rolam a fileira.
                if options.count > 8 { arrow("chevron.left", "Forma anterior", by: options.count - 1, of: options.count) }
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        HStack(spacing: 4) { chips(options) }
                    }
                    .scrollIndicators(.never)
                    .onChange(of: payment) { proxy.scrollTo(payment) }
                }
                if options.count > 8 { arrow("chevron.right", "Próxima forma", by: 1, of: options.count) }
            }
            .frame(height: 28)
        }
    }

    private func arrow(_ symbol: String, _ label: String, by step: Int, of count: Int) -> some View {
        Button(label, systemImage: symbol) { payment = (payment + step) % count }
            .labelStyle(.iconOnly)
            .focusable(false)
    }

    private func chips(_ options: [Load]) -> some View {
        ForEach(options.indices, id: \.self) { index in
            let load = options[index]
            Button { payment = index } label: {
                HStack(spacing: 5) {
                    ForEach((0...Load.lead).filter { load[$0] > 0 }, id: \.self) { kind in
                        HStack(spacing: 2) {
                            Text("\(load[kind])").font(.system(size: 11, weight: .bold).monospacedDigit())
                            Canvas { context, size in
                                context.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 4),
                                             with: .color(TropeadaArt.cargo[kind]))
                                TropeadaArt.glyph(&context, kind, in: CGRect(x: 3, y: 3, width: 11, height: 11),
                                                  color: TropeadaArt.onCargo(kind))
                            }
                            .frame(width: 17, height: 17)
                        }
                    }
                }
                .foregroundStyle(TropeadaArt.ink)
                .padding(.horizontal, 7)
                .frame(height: 27)
                .background(TropeadaArt.panel, in: .rect(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(
                    payment == index ? Theme.selection : TropeadaArt.edge, lineWidth: payment == index ? 2.5 : 1))
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .focusable(false)
            .id(index)
            .help(TropeadaArt.describe(load))
            .accessibilityLabel("Pagar com \(TropeadaArt.describe(load))")
            .accessibilityAddTraits(payment == index ? .isSelected : [])
        }
    }

    // MARK: Placar

    /// Na janela estreita cobre também os painéis de baixo, que no fim já não servem.
    private var score: some View {
        var rect = layout.map
        if !layout.isWide { rect.size.height = layout.size.height - rect.minY }
        rect = rect.insetBy(dx: 8, dy: 6)
        let width = min(520 * layout.scale, rect.width)
        return TropeadaScoreView(state: state) { hidesScore = true }
            .modifier(TropeadaPlaced(
                rect: CGRect(x: rect.midX - width / 2, y: rect.minY, width: width, height: rect.height),
                scale: layout.scale))
    }
}

private struct AskStyle: LabelStyle {
    let showsTitle: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon
            if showsTitle { configuration.title }
        }
    }
}
