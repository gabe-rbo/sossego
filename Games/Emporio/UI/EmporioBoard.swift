import EmporioRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Aparece e some uma vez.
private struct Glow: View {
    let radius: CGFloat
    @State private var isFaded = false

    var body: some View {
        RoundedRectangle(cornerRadius: radius)
            .fill(Theme.glow)
            .opacity(isFaded ? 0 : 0.7)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { withAnimation(.easeOut(duration: 0.9)) { isFaded = true } }
    }
}

/// A mesa com a escolha de quem joga: mouse, teclado, devolução e avisos.
struct EmporioBoard: View {
    let state: EmporioState
    let session: GameSession<EmporioRules>
    let layout: EmporioLayout

    /// Devolução em andamento: a jogada espera até completar.
    private struct Returning: Equatable {
        enum Kind: Equatable {
            case take([Int])
            case order(Int)
            case top(Int)
        }
        var kind: Kind
        var back: [Int] = []
    }

    private struct Stamp: Equatable {
        var cursor: Int
        var state: EmporioState
    }

    @State private var basket: [Int] = []
    /// Carta ou monte aberto, com os botões.
    @State private var opened: EmporioSpot?
    @State private var returning: Returning?
    @State private var hover: EmporioSpot?
    @State private var cursor: EmporioSpot?
    @State private var warning: String?
    /// Lugares do centro que ganharam carta na última jogada, e qual jogada foi.
    @State private var fresh: [Int] = []
    @State private var freshMove = 0
    @State private var hidesScore = false
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var table: EmporioTable { state.seen(by: 0) }
    private var shop: EmporioShop { table.shops[0] }
    private var canAct: Bool { !table.isOver && table.turn == 0 && session.acceptsInput }

    var body: some View {
        ZStack(alignment: .topLeading) {
            EmporioScene(table: table, played: state.lastPlayed, layout: layout, till: till, names: emporioSeats).equatable()
            marks
            flashes
            accessibility
            EmporioPointer(handler: handle)
            strip.modifier(Placed(rect: layout.strip, layout: layout))
            popup
            if table.isOver && !hidesScore { score.modifier(Placed(rect: scoreRect, layout: layout)) }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: key)
        .onAppear { isFocused = true }
        .onChange(of: Stamp(cursor: session.match?.cursor ?? 0, state: state)) { old, new in advance(old, new) }
    }

    private struct Placed: ViewModifier {
        let rect: CGRect
        let layout: EmporioLayout

        func body(content: Content) -> some View {
            let box = layout.screen(rect)
            content
                .frame(width: rect.width, height: rect.height)
                .scaleEffect(layout.scale)
                .frame(width: box.width, height: box.height)
                .position(x: box.midX, y: box.midY)
        }
    }

    // MARK: Mudança na partida

    private func advance(_ old: Stamp, _ new: Stamp) {
        clear()
        hidesScore = false
        fresh = []
        guard new.cursor == old.cursor + 1 else { return }
        let before = old.state.seen(by: 0), after = new.state.seen(by: 0), seat = before.turn
        if let last = new.state.lastPlayed[seat] {
            AccessibilityNotification.Announcement("\(emporioSeats[seat]) \(emporioAction(last, startsSentence: false))").post()
        }
        guard !reduceMotion else { return }
        fresh = (0..<12).filter { after.market[$0] != nil && after.market[$0] != before.market[$0] }
        freshMove = new.cursor
    }

    private func clear() {
        basket = []
        opened = nil
        returning = nil
        warning = nil
    }

    // MARK: Jogada

    private func gain(_ kind: Returning.Kind) -> Goods {
        switch kind {
        case .take(let goods): Goods(kinds: goods)
        case .order, .top: table.voucherGain
        }
    }

    private func excess(_ kind: Returning.Kind) -> Int {
        max(0, shop.goods.total + gain(kind).total - EmporioTable.limit)
    }

    /// O caixa como fica com a devolução em andamento.
    private var till: Goods {
        guard canAct, let returning else { return shop.goods }
        let gained = gain(returning.kind)
        var counts = (0...5).map { shop.goods[$0] + gained[$0] }
        for kind in returning.back { counts[kind] -= 1 }
        return Goods(counts)
    }

    private func move(_ kind: Returning.Kind, back: Goods) -> EmporioRules.Move {
        switch kind {
        case .take(let goods): .take(Goods(kinds: goods), returning: back)
        case .order(let card): .order(card, returning: back)
        case .top(let tier): .orderTop(tier, returning: back)
        }
    }

    private func commit(_ move: EmporioRules.Move) {
        guard canAct, state.canPlay(move), session.play(move) else { return warn("Essa jogada não vale agora.") }
        clear()
    }

    /// Joga já, ou abre a devolução se passar de dez.
    private func propose(_ kind: Returning.Kind) {
        opened = nil
        warning = nil
        if excess(kind) > 0 {
            returning = Returning(kind: kind)
        } else {
            commit(move(kind, back: Goods()))
        }
    }

    private func confirmReturn() {
        guard let returning else { return }
        let left = excess(returning.kind) - returning.back.count
        guard left == 0 else { return warn("Ainda \(left == 1 ? "falta 1" : "faltam \(left)") para devolver.") }
        commit(move(returning.kind, back: Goods(kinds: returning.back)))
    }

    private func giveBack(_ good: Int) {
        guard let current = returning else { return }
        warning = nil
        guard current.back.count < excess(current.kind) else { return warn("Já separou o bastante. Confirme.") }
        guard till[good] > 0 else { return warn("Não há \(EmporioArt.words(good)) para devolver.") }
        returning?.back.append(good)
    }

    private func warn(_ text: String) {
        warning = text
        AccessibilityNotification.Announcement(text).post()
    }

    private func pick(_ good: Int) {
        guard !table.isOver else { return }
        guard canAct else { return warn("Espere a sua vez.") }
        if returning != nil { return giveBack(good) }
        opened = nil
        warning = nil
        guard good < Goods.kinds else {
            return warn("O vale não se leva: ele vem com uma encomenda.")
        }
        if table.canTake(Goods(kinds: basket + [good])) {
            basket.append(good)
        } else if table.stock[good] == 0 {
            warn("Acabou o \(EmporioArt.words(good)) na mesa.")
        } else if basket == [good] {
            warn("Duas iguais, só com \(EmporioTable.pairStock) ou mais na pilha.")
        } else if basket.count == 2 && basket[0] == basket[1] {
            warn("Duas iguais já é a escolha inteira.")
        } else if basket.contains(good) {
            warn("Duas iguais, só sem mais nada na escolha.")
        } else {
            warn("No máximo três mercadorias diferentes.")
        }
    }

    private func open(_ spot: EmporioSpot) {
        guard canAct else { return }
        guard returning == nil else { return warn("Termine a devolução ou desista com Esc.") }
        warning = nil
        basket = []
        opened = opened == spot ? nil : spot
    }

    private func buy(_ card: Int) {
        guard canAct else { return }
        guard table.canBuy(card) else { return warn(table.quote(card)) }
        commit(.buy(card))
    }

    private func order(_ spot: EmporioSpot) {
        guard canAct, returning == nil else { return }
        guard table.canOrder else { return warn("Já há \(EmporioTable.maxOrders) encomendas guardadas.") }
        switch spot {
        case .card(let id):
            guard table.market.contains(id) else { return warn("Essa já é uma encomenda sua.") }
            propose(.order(id))
        case .deck(let tier):
            guard table.deckCounts[tier] > 0 else { return warn("Esse monte acabou.") }
            propose(.top(tier))
        case .pile:
            warn("Escolha um produto ou um monte para encomendar.")
        }
    }

    // MARK: Lugares

    private var myOrders: [Int] { shop.orders.compactMap(\.card) }

    /// Tudo o que dá para apontar, na ordem do Tab.
    private var spots: [EmporioSpot] {
        var spots: [EmporioSpot] = (0..<Goods.kinds).map { .pile($0) }
        for tier in 0..<3 {
            if table.deckCounts[tier] > 0 { spots.append(.deck(tier)) }
            spots += (tier * 4..<tier * 4 + 4).compactMap { table.market[$0].map { .card($0) } }
        }
        return spots + myOrders.map { .card($0) }
    }

    private func rect(_ spot: EmporioSpot) -> CGRect? {
        switch spot {
        case .pile(let good): return layout.pile(good)
        case .deck(let tier): return layout.deck(tier)
        case .card(let id):
            if let slot = table.market.firstIndex(of: id) { return layout.card(slot) }
            return shop.orders.firstIndex { $0.card == id }.map(layout.order)
        }
    }

    private func spot(at p: CGPoint) -> EmporioSpot? {
        if layout.pile(5).contains(p) { return .pile(5) }
        if canAct, returning != nil, let good = (0...5).first(where: { layout.mineGood($0).contains(p) }) {
            return .pile(good)
        }
        return spots.first { rect($0)?.contains(p) == true }
    }

    // MARK: Mouse

    private func handle(_ event: EmporioPointer.Event) {
        switch event {
        case .down(let location):
            isFocused = true
            let p = layout.designPoint(location)
            cursor = nil
            switch spot(at: p) {
            case .pile(let good): pick(good)
            case let spot?: open(spot)
            case nil:
                // No caixa fora da devolução não há o que fazer.
                opened = nil
                warning = nil
            }
        case .moved(let location):
            let over = spot(at: layout.designPoint(location))
            if over != hover {
                hover = over
                if over != nil { warning = nil }
            }
        case .exited:
            hover = nil
        case .dragged, .up:
            break
        }
    }

    // MARK: Teclado

    /// O vizinho mais próximo na direção da seta.
    private func step(_ dx: CGFloat, _ dy: CGFloat) {
        guard let current = cursor, let from = rect(current) else { cursor = spots.first; return }
        let next = spots.compactMap { spot -> (EmporioSpot, CGFloat)? in
            guard spot != current, let to = rect(spot) else { return nil }
            let x = to.midX - from.midX, y = to.midY - from.midY
            let along = x * dx + y * dy, across = abs(x * dy) + abs(y * dx)
            return along > 4 ? (spot, along + across * 2.5) : nil
        }.min { $0.1 < $1.1 }
        if let next { cursor = next.0 }
    }

    private func primary() -> KeyPress.Result {
        if table.isOver { return .ignored }
        guard canAct else { return .handled }
        if returning != nil {
            confirmReturn()
        } else if table.mustPass {
            commit(.pass)
        } else if let opened {
            switch opened {
            case .card(let id): buy(id)
            case .deck: order(opened)
            case .pile: break
            }
        } else if case .pile(let good) = cursor, !basket.contains(good), table.canTake(Goods(kinds: basket + [good])) {
            // Na pilha ainda fora da escolha, junta; no resto, confirma.
            basket.append(good)
            warning = nil
        } else if !basket.isEmpty {
            propose(.take(basket))
        } else if let cursor {
            if case .pile(let good) = cursor { pick(good) } else { open(cursor) }
        } else {
            cursor = spots.first
        }
        return .handled
    }

    private func key(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        if press.key == .escape {
            guard opened != nil || returning != nil || !basket.isEmpty || warning != nil || cursor != nil else {
                return .ignored
            }
            if opened == nil, returning == nil, basket.isEmpty, warning == nil { cursor = nil }
            clear()
            return .handled
        }
        if table.isOver { return .ignored }
        hover = nil
        switch press.key {
        case .leftArrow: opened = nil; step(-1, 0)
        case .rightArrow: opened = nil; step(1, 0)
        case .upArrow: opened = nil; step(0, -1)
        case .downArrow: opened = nil; step(0, 1)
        case .tab, KeyEquivalent("\u{19}"):
            opened = nil
            let all = spots, back = press.key != .tab || press.modifiers.contains(.shift)
            if let cursor, let i = all.firstIndex(of: cursor) {
                self.cursor = all[(i + (back ? all.count - 1 : 1)) % all.count]
            } else {
                cursor = back ? all.last : all.first
            }
        case .space:
            // Espaço de novo na mesma pilha leva duas, se puder.
            if canAct, returning == nil, opened == nil, case .pile(let good) = cursor, basket == [good],
               table.canTake(Goods(kinds: [good, good])) {
                pick(good)
            } else {
                return primary()
            }
        case .return: return primary()
        default:
            if press.characters.lowercased() == "e" {
                if let spot = opened ?? cursor { order(spot) } else { warn("Escolha um produto ou um monte.") }
            } else if let digit = Int(press.characters), (1...6).contains(digit) {
                if digit < 6 || returning != nil { cursor = nil; pick(digit - 1) } else { return .ignored }
            } else {
                return .ignored
            }
        }
        return .handled
    }

    // MARK: Por cima da mesa

    private var marks: some View {
        Canvas { context, _ in
            layout.apply(to: &context)
            func ring(_ r: CGRect, _ color: Color, width: CGFloat = 2.5, dash: [CGFloat] = []) {
                context.stroke(Path(roundedRect: r.insetBy(dx: -1.5, dy: -1.5), cornerRadius: 8), with: .color(color),
                               style: StrokeStyle(lineWidth: width, dash: dash))
            }
            for good in Set(basket) {
                let r = layout.pile(good), count = basket.filter { $0 == good }.count
                ring(r, Theme.selection, width: 3)
                let badge = CGRect(x: r.maxX - 17, y: r.minY - 5, width: 20, height: 15)
                context.fill(Path(roundedRect: badge, cornerRadius: 7), with: .color(Theme.selection))
                EmporioArt.text(&context, "+\(count)", size: 10, weight: .bold, color: EmporioArt.shelf,
                                at: CGPoint(x: badge.midX, y: badge.midY))
            }
            if canAct, returning != nil {
                for good in 0...5 where till[good] > 0 { ring(layout.mineGood(good), Theme.error, dash: [4, 3]) }
            }
            if let opened, let r = rect(opened) { ring(r, Theme.selection, width: 3) }
            if let hover, let r = rect(hover), returning == nil { ring(r, Theme.selection, width: 1.5) }
            if let cursor, let r = rect(cursor) { ring(r, EmporioArt.ink, width: 2, dash: [5, 3]) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Um brilho curto nas cartas que acabaram de entrar.
    private var flashes: some View {
        ForEach(fresh.map { freshMove * 12 + $0 }, id: \.self) { key in
            let box = layout.screen(layout.card(key % 12))
            Glow(radius: 6 * layout.scale)
                .frame(width: box.width, height: box.height)
                .position(x: box.midX, y: box.midY)
        }
    }

    // MARK: Faixa de ação

    private var message: String {
        if let warning { return warning }
        if table.isOver { return "Fim de jogo." }
        if let returning {
            let left = excess(returning.kind) - returning.back.count
            return left > 0 ? "Passa de \(EmporioTable.limit): devolva \(left) do seu caixa." : "Confirme a jogada."
        }
        if canAct, table.mustPass { return "Não há nada para levar, comprar ou encomendar." }
        let over = hover ?? opened ?? cursor
        if case .card(let id) = over { return table.quote(id) }
        if case .deck(let tier) = over {
            return "Monte \(ofTier(tier)): \(quantity(table.deckCounts[tier], "produto", "produtos")). Dá para encomendar sem ver."
        }
        if !basket.isEmpty { return "" }
        if let guest = state.lastPlayed[0]?.guest {
            return "\(EmporioGuest.all[guest].name) veio ao seu empório: +\(EmporioGuest.fame) de fama!"
                + (canAct ? " Sua vez." : "")
        }
        if canAct {
            if table.shops.count > 1, let last = state.lastPlayed[table.shops.count - 1] {
                return "Sua vez. \(emporioSeats[last.seat]) \(emporioAction(last, startsSentence: false))"
            }
            return "Sua vez: clique nas mercadorias ou num produto."
        }
        return "Vez de \(emporioSeats[table.turn])…"
    }

    private func chips(_ kinds: [Int], label: String, remove: @escaping (Int) -> Void) -> some View {
        ForEach(Array(kinds.enumerated()), id: \.offset) { index, good in
            Button { remove(index) } label: {
                Canvas { context, size in
                    EmporioArt.good(&context, good, center: CGPoint(x: size.width / 2, y: size.height / 2), size: 18)
                }
                .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(label) \(EmporioArt.words(good)). Tirar")
            .help("Tirar")
        }
    }

    private var strip: some View {
        HStack(spacing: 6) {
            if let returning, canAct {
                Text(message).lineLimit(2)
                Spacer(minLength: 0)
                chips(returning.back, label: "Devolver") { self.returning?.back.remove(at: $0); warning = nil }
                Button("Desistir") { clear() }
                Button("Confirmar") { confirmReturn() }
                    .buttonStyle(.borderedProminent)
                    .disabled(returning.back.count != excess(returning.kind))
            } else if !basket.isEmpty, canAct {
                chips(basket, label: "Escolhido:") { basket.remove(at: $0); warning = nil }
                Text(warning ?? "Vai levar").lineLimit(2).foregroundStyle(warning == nil ? EmporioArt.soft : Theme.error)
                Spacer(minLength: 0)
                Button("Desistir") { clear() }
                Button("Levar") { propose(.take(basket)) }.buttonStyle(.borderedProminent)
            } else {
                Text(message)
                    .foregroundStyle(warning == nil ? EmporioArt.ink : Theme.error)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                if canAct, table.mustPass {
                    Button("Passar") { commit(.pass) }.buttonStyle(.borderedProminent)
                }
                if table.isOver, hidesScore { Button("Placar") { hidesScore = false } }
            }
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(EmporioArt.ink)
        .controlSize(.small)
        .focusable(false)
    }

    @ViewBuilder private var popup: some View {
        if canAct, let opened, let r = rect(opened) {
            let isDeck: Bool = if case .deck = opened { true } else { false }
            let width: CGFloat = isDeck ? 128 : 100
            let isMine = if case .card(let id) = opened { !table.market.contains(id) } else { false }
            let height: CGFloat = isDeck || isMine ? 30 : 56
            let x = min(max(0, r.midX - width / 2), layout.width - width)
            let y = min(r.midY - height / 2 + 6, EmporioLayout.height - height)
            VStack(spacing: 4) {
                switch opened {
                case .card(let id):
                    Button { buy(id) } label: { Text("Comprar").frame(width: 76) }
                        .buttonStyle(.borderedProminent)
                        .disabled(!table.canBuy(id))
                    if table.market.contains(id) {
                        Button { order(opened) } label: { Text("Encomendar").frame(width: 76) }
                            .disabled(!table.canOrder)
                    }
                case .deck:
                    Button("Encomendar sem ver") { order(opened) }
                        .buttonStyle(.borderedProminent)
                        .disabled(!table.canOrder)
                case .pile:
                    EmptyView()
                }
            }
            .controlSize(.small)
            .frame(width: width, height: height)
            .background(EmporioArt.shelf, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.selection, lineWidth: 1.5))
            .shadow(radius: 4)
            .modifier(Placed(rect: CGRect(x: x, y: y, width: width, height: height), layout: layout))
        }
    }

    // MARK: Placar

    private var scoreRect: CGRect {
        CGRect(x: 8, y: 50, width: layout.width - 16, height: 270)
    }

    private var score: some View {
        let winners = state.winners ?? []
        return VStack(alignment: .leading, spacing: 8) {
            Text("Placar" + tieNote(state)).font(.system(size: 17, weight: .bold, design: .serif))
            ForEach(0..<table.shops.count, id: \.self) { seat in
                let shop = table.shops[seat]
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "crown.fill").opacity(winners.contains(seat) ? 1 : 0)
                        .accessibilityLabel(winners.contains(seat) ? "venceu" : "")
                    Text(emporioSeats[seat]).fontWeight(.bold).lineLimit(1)
                        .frame(width: RoomCenter.shared.isActive ? 118 : 74, alignment: .leading)
                    Text("\(shop.fame) de fama").fontWeight(.bold).frame(width: 74, alignment: .leading)
                    Text(quantity(shop.cards.count, "produto", "produtos")).frame(width: 70, alignment: .leading)
                    Text(shop.guests.isEmpty ? "sem fregueses"
                         : shop.guests.map { EmporioGuest.all[$0].name }.joined(separator: ", "))
                        .lineLimit(2)
                        .foregroundStyle(EmporioArt.soft)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
            Button("Ver a mesa") { hidesScore = true }.controlSize(.small)
        }
        .font(.system(size: 12))
        .foregroundStyle(EmporioArt.ink)
        .padding(14)
        .background(EmporioArt.paper, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(EmporioArt.woodDark, lineWidth: 2))
        .shadow(radius: 8)
        .frame(maxHeight: .infinity)
    }

    // MARK: VoiceOver

    private func element(_ rect: CGRect, _ label: String) -> some View {
        let box = layout.screen(rect)
        return Color.clear
            .frame(width: box.width, height: box.height)
            .accessibilityElement()
            .accessibilityLabel(label)
            .position(x: box.midX, y: box.midY)
    }

    private func spoken(_ id: Int) -> String {
        let card = EmporioCard.all[id]
        return "\(card.name), \(EmporioCard.tierNames[card.tier].lowercased()), rende \(EmporioArt.words(card.good)), "
            + "\(card.fame) de fama, custa \(EmporioArt.list(card.cost)). "
            + (table.affordable(id) ? "Dá para comprar." : "Falta \(EmporioArt.list(table.missing(id))).")
    }

    private func shopText(_ seat: Int) -> String {
        let shop = table.shops[seat]
        let orders = shop.orders.map { order in
            order.card.map { EmporioCard.all[$0].name }
                ?? "encomenda secreta \(ofTier(order.tier))"
        }
        return "\(emporioSeats[seat]): \(shop.fame) de fama. Caixa: \(shop.goods.total == 0 ? "vazio" : EmporioArt.list(shop.goods)). "
            + "Prateleira rende: \(shop.yield.total == 0 ? "nada" : EmporioArt.list(shop.yield)). "
            + "Encomendas: \(orders.isEmpty ? "nenhuma" : orders.joined(separator: ", ")). "
            + (state.lastPlayed[seat].map { emporioAction($0) } ?? "")
    }

    @ViewBuilder private var accessibility: some View {
        ForEach(Array(table.guests.enumerated()), id: \.element) { index, id in
            element(layout.guest(index, of: table.guests.count),
                    "\(EmporioGuest.all[id].name), \(EmporioGuest.fame) de fama, procura \(EmporioArt.list(EmporioGuest.all[id].wants)) na prateleira")
        }
        ForEach(0...5, id: \.self) { good in
            element(layout.pile(good), "Pilha de \(EmporioArt.words(good)): \(table.stock[good])")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { pick(good) }
        }
        ForEach(spots.filter { if case .pile = $0 { false } else { true } }, id: \.self) { spot in
            if case .card(let id) = spot, let r = rect(spot) {
                element(r, (myOrders.contains(id) ? "Sua encomenda: " : "") + spoken(id))
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { open(spot) }
                    .accessibilityActions {
                        Button("Comprar") { buy(id) }
                        Button("Encomendar") { order(spot) }
                    }
            }
            if case .deck(let tier) = spot {
                element(layout.deck(tier), "Monte \(ofTier(tier)): \(quantity(table.deckCounts[tier], "produto", "produtos"))")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(named: "Encomendar sem ver") { order(spot) }
            }
        }
        element(layout.mineGood(0).union(layout.mineGood(5)), shopText(0))
        if returning != nil {
            ForEach(0...5, id: \.self) { good in
                element(layout.mineGood(good), "Devolver \(EmporioArt.words(good)), você tem \(till[good])")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { giveBack(good) }
            }
        }
        ForEach(1..<table.shops.count, id: \.self) { seat in
            element(layout.opponent(seat), shopText(seat))
        }
    }
}
