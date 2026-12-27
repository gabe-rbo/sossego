import RincaoRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O que a pessoa está montando com os botões, antes de virar uma jogada.
enum Mode: Equatable {
    case none
    /// Mostra no mapa só os lugares de um tipo.
    case build(Tool)
    /// Escolhe bens: dar é negativo, pedir é positivo.
    case trade(Draft)
    case plenty(Draft)
    case broker
    /// Este terreno tem mais de um vizinho: falta dizer de quem tirar.
    case rob(tile: Int)
}

enum Tool: Int, CaseIterable { case road, ranch, town }

/// Quantos de cada bem entram ou saem, e em qual o teclado está.
struct Draft: Equatable {
    var changes = [0, 0, 0, 0, 0]
    var column = 0

    init() {}

    /// Uma proposta vista por quem dá `give`.
    init(give: Goods, take: Goods) { changes = Good.allCases.map { take[$0] - give[$0] } }

    var give: Goods { goods { max(0, -$0) } }
    var take: Goods { goods { max(0, $0) } }
    var offer: Offer { Offer(give: give, take: take) }

    private func goods(_ part: (Int) -> Int) -> Goods {
        var goods = Goods()
        for good in Good.allCases { goods[good] = part(changes[good.rawValue]) }
        return goods
    }
}

/// Mapa, vizinhos, mão e teclado.
struct RincaoTableView: View {
    let view: RincaoRules.Observation
    let finalPoints: [Int]?
    /// É a pessoa quem decide agora.
    let canPlay: Bool
    let play: (RincaoMove) -> Bool
    /// Responde sozinho, quando não há o que decidir.
    let answer: (RincaoMove) -> Void

    @State private var mode = Mode.none
    @State private var discard = Draft()
    @State private var cursor: Spot?
    /// A última proposta da pessoa, enquanto os vizinhos respondem.
    @State private var proposed: Draft?
    /// A vez em que a pessoa pediu para não ouvir mais propostas.
    @State private var quietTurn: Int?
    @FocusState private var isFocused: Bool

    private var table: RincaoTable { view.table }

    var body: some View {
        GeometryReader { space in
            let isNarrow = space.size.width <= 860
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    board
                    RincaoPanel(view: view, finalPoints: finalPoints).frame(width: isNarrow ? 206 : 250)
                }
                bar(isNarrow)
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(phases: .down, action: handleKey)
        .onChange(of: table.phase) {
            mode = .none
            discard = Draft()
            cursor = nil
        }
        .onChange(of: canPlay) {
            // Depois de uma recusa, a troca volta aberta para a pessoa ajustar os termos.
            if canPlay, table.phase == .main, nobodyAgreed, let proposed { mode = .trade(proposed) } else if !canPlay { mode = .none }
            proposed = canPlay ? nil : proposed
        }
        .onChange(of: view.hand) {
            // Continua construindo o mesmo enquanto der.
            if case .build(let tool) = mode, !canBuild(tool) { mode = .none }
        }
        .onChange(of: table.newsCount) { old, new in
            guard new > old else { return }
            let lines = table.news.suffix(new - old).compactMap { RincaoText.line($0, theft: view.lastTheft) }
            AccessibilityNotification.Announcement(lines.joined(separator: " ")).post()
        }
        .task(id: refusal) { if refusal != nil { answer(.reply(.no)) } }
    }

    // MARK: Mapa

    private var board: some View {
        RincaoBoard(table: table, spots: canPlay ? spots : [], cursor: canPlay ? cursor : nil, marked: marked, act: act)
            .overlay(alignment: .topLeading) {
                if !table.dice.isEmpty { DiceView(dice: table.dice).equatable().opacity(table.hasRolled ? 1 : 0.45) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var marked: Int? { if case .rob(let tile) = mode { tile } else { nil } }

    private var spots: Set<Spot> {
        let me = view.seat
        switch table.phase {
        case .foundRanch: return Set(table.terrain.corners.indices.filter(table.isOpen).map { .corner($0) })
        case .foundRoad(let corner):
            let edges = table.terrain.edgesOfCorner[corner]
            return Set((0..<3).map { edges[$0] }.filter { $0 >= 0 && table.owner(ofEdge: $0) == nil }.map { .edge($0) })
        case .freeRoads: return Set(table.roadSpots(me).map { .edge($0) })
        case .haunt:
            if case .rob = mode { return [] }
            return Set(table.hauntable.map { .tile($0) })
        case .main:
            let tools: [Tool]
            switch mode {
            case .none: tools = Tool.allCases
            case .build(let tool): tools = [tool]
            default: return []
            }
            return Set(tools.filter { view.hand.contains($0.price) }.flatMap(places))
        default: return []
        }
    }

    private func places(_ tool: Tool) -> [Spot] {
        switch tool {
        case .road: table.roadSpots(view.seat).map { .edge($0) }
        case .ranch: table.ranchSpots(view.seat).map { .corner($0) }
        case .town: table.townSpots(view.seat).map { .corner($0) }
        }
    }

    private func act(_ spot: Spot) {
        isFocused = true
        guard canPlay, spots.contains(spot) else { return }
        switch spot {
        case .edge(let edge): _ = play(.pave(edge))
        case .corner(let corner): _ = play(table.owner(ofCorner: corner) == nil ? .found(corner) : .upgrade(corner))
        case .tile(let tile):
            let victims = table.victims(at: tile)
            if victims.count > 1 { mode = .rob(tile: tile) } else { _ = play(.haunt(tile: tile, victim: victims.first)) }
        }
    }

    // MARK: Parte de baixo

    /// Na janela estreita, as cartas sobem para a linha da frase, e a resposta a uma proposta desce para o lugar das
    /// construções: assim os termos da troca aparecem inteiros.
    private func bar(_ isNarrow: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(sentence)
                    .font(.headline)
                    .lineLimit(isNarrow ? 3 : 2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if isNarrow, isIdle { cards(rows: 1) }
                if !(isNarrow && isAnswering) { buttons(isNarrow) }
            }
            .frame(minHeight: 34)
            HStack(alignment: .center, spacing: isNarrow ? 6 : 10) {
                if !(isNarrow && isChoosing) {
                    GoodsPicker(view: view, draft: picking, change: change)
                    Divider().frame(height: 52)
                }
                // Quem encolhe primeiro são os bens.
                Group {
                    if isNarrow, isAnswering { answers } else { shelf(isNarrow) }
                }
                .layoutPriority(1)
                Spacer(minLength: 0)
            }
            .frame(height: 66)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(RincaoStyle.panel, in: .rect(cornerRadius: 14, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.line.opacity(0.6)) }
    }

    private var sentence: String {
        let who = RincaoText.name(table.turn)
        guard canPlay else {
            if case .over(let winner) = table.phase { return winner == view.seat ? "Você venceu!" : "\(RincaoText.name(winner)) venceu." }
            return table.news.last.flatMap { RincaoText.line($0, theft: view.lastTheft) } ?? "Vez de \(who)."
        }
        switch table.phase {
        case .foundRanch: return table.ranchCount[view.seat] == 0 ? "Funde o primeiro rancho." : "Funde o segundo rancho: ele já rende um bem de cada terreno."
        case .foundRoad: return "Agora, uma estrada que sai dele."
        case .roll: return "Sua vez."
        case .discard: return "Saiu 7: entregue \(owed) \(owed == 1 ? "bem" : "bens"). Escolheu \(discard.give.total)."
        case .haunt:
            if case .rob = mode { return "Tirar um bem de quem?" }
            return "Leve o Saci para outro terreno."
        case .freeRoads(let left): return left == 1 ? "Mais uma estrada de graça." : "Abra \(left) estradas de graça."
        case .answer(let offer, _):
            if case .trade = mode { return "Sua proposta para \(who)" }
            let terms = "\(who) dá \(RincaoText.list(offer.give)) e quer \(RincaoText.list(offer.take))."
            return view.hand.contains(offer.take) ? terms : terms + " Você não tem."
        case .choose: return "Com quem você fecha?"
        case .main:
            switch mode {
            case .trade(let draft) where nobodyAgreed && table.offers.last == draft.offer:
                return table.offers.count < Supply.offers ? "Ninguém topou. Mude os termos ou volte." : "Ninguém topou, e as propostas desta vez acabaram."
            case .trade(let draft): return draft.offer.isSensible
                ? "Dar \(RincaoText.list(draft.give)) por \(RincaoText.list(draft.take))" : "O que você dá (−) e o que você quer (+)?"
            case .plenty(let draft): return "Fartura: escolha dois bens. Escolheu \(draft.take.total)."
            case .broker: return "Atravessador: qual bem todos vão entregar?"
            case .build(let tool): return places(tool).isEmpty ? tool.noPlace : "\(tool.name): escolha o lugar no mapa."
            case .none, .rob: return nobodyAgreed ? "Ninguém topou." : "Construa, troque ou passe a vez."
            }
        case .over: return ""
        }
    }

    /// Há uma proposta de um vizinho esperando a resposta da pessoa.
    private var isAnswering: Bool {
        guard canPlay, mode == .none, case .answer(let offer, _) = table.phase else { return false }
        return view.hand.contains(offer.take) && quietTurn != table.turns
    }

    private var isChoosing: Bool { if canPlay, case .choose = table.phase { true } else { false } }

    /// As construções e as cartas estão à mostra.
    private var isIdle: Bool { !isChoosing && !isAnswering && picking == .idle }

    private var nobodyAgreed: Bool { if case .replied = table.news.last { true } else { false } }

    /// As respostas a uma proposta, em duas linhas.
    private var answers: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                choice("Topar", "S", isMain: true) { _ = play(.reply(.yes)) }
                choice("Recusar", "N") { _ = play(.reply(.no)) }
            }
            .controlSize(.large)
            HStack(spacing: 8) {
                choice("Outra proposta", "C", counter)
                Button { quietTurn = table.turns } label: { Text("Recusar todas").lineLimit(1).fixedSize() }
                    .buttonStyle(.borderless)
                    .help("Recusar todas as propostas desta vez")
            }
            .controlSize(.regular)
        }
    }

    @ViewBuilder private func buttons(_ isNarrow: Bool) -> some View {
        Group {
            if canPlay {
                switch (table.phase, mode) {
                case (.answer, .none):
                    if isAnswering {
                        Button { quietTurn = table.turns } label: { Text("Recusar todas nesta vez").lineLimit(1) }.buttonStyle(.borderless)
                        choice("Outra proposta", "C", counter)
                        choice("Recusar", "N") { _ = play(.reply(.no)) }
                        choice("Topar", "S", isMain: true) { _ = play(.reply(.yes)) }
                    }
                case (.answer, .trade(let draft)):
                    choice("Voltar", "esc") { mode = .none }
                    choice("Propor", "↩", isMain: true, confirm).disabled(!canCounter(draft))
                case (.main, .trade(let draft)):
                    choice("Voltar", "esc") { mode = .none }
                    if view.exchanges(for: draft.offer) != nil {
                        choice(isNarrow ? "Armazém" : "Trocar no armazém", canOffer(draft) ? "A" : "↩", isMain: !canOffer(draft), exchange)
                    }
                    if table.options.tradesWithPeople { choice(isNarrow ? "Propor" : "Propor aos vizinhos", "↩", isMain: true, confirm).disabled(!canOffer(draft)) }
                case (.roll, .plenty), (.main, .plenty), (.roll, .broker), (.main, .broker):
                    choice("Voltar", "esc") { mode = .none }
                    if case .plenty(let draft) = mode { choice("Pegar", "↩", isMain: true, confirm).disabled(draft.take.total != 2) }
                case (.main, .build): choice("Voltar", "esc") { mode = .none }
                case (.main, _): choice("Passar a vez", "P", isMain: true) { _ = play(.endTurn) }
                case (.roll, _): choice("Lançar os dados", "espaço", isMain: true) { _ = play(.roll) }
                case (.discard, _): choice("Entregar", "↩", isMain: true, confirm).disabled(discard.give.total != owed)
                case (.haunt, .rob(let tile)):
                    ForEach(Array(table.victims(at: tile).enumerated()), id: \.element) { index, victim in
                        choice(RincaoText.name(victim), "\(index + 1)", isMain: true) { _ = play(.haunt(tile: tile, victim: victim)) }
                    }
                    choice("Voltar", "esc") { mode = .none }
                case (.freeRoads, _): choice("Parar por aqui", "esc") { _ = play(.withdraw) }
                case (.choose, _): choice("Desistir", "esc") { _ = play(.withdraw) }
                default: EmptyView()
                }
            }
        }
        .controlSize(.large)
    }

    @ViewBuilder private func choice(_ title: String, _ key: String, isMain: Bool = false, _ action: @escaping () -> Void) -> some View {
        let button = Button {
            isFocused = true
            action()
        } label: {
            HStack(spacing: 6) {
                Text(title)
                Text(key).font(.caption).opacity(0.85).accessibilityHidden(true)
            }
            .lineLimit(1)
            .fixedSize()
        }
        if isMain { button.buttonStyle(.glassProminent) } else { button.buttonStyle(.glass) }
    }

    /// À direita da mão: respostas a uma proposta, ou o que dá para construir e as cartas.
    @ViewBuilder private func shelf(_ isNarrow: Bool) -> some View {
        if canPlay, case .choose(let offer, let replies) = table.phase {
            HStack(spacing: 8) {
                ForEach(Array(partners(replies).enumerated()), id: \.element) { index, seat in
                    PartnerButton(number: index + 1, seat: seat, terms: terms(offer, replies[seat]), isSame: replies[seat] == .yes) { _ = play(.settle(with: seat)) }
                }
            }
        } else if picking != .idle {
            Text(advice)
                .font(.callout)
                .foregroundStyle(Theme.quietInk)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: 4) {
                ForEach(Tool.allCases, id: \.self) { tool in
                    ShelfButton(number: tool.rawValue + 1, title: tool.name, price: tool.price, left: tool.left(table, view.seat),
                                isOn: mode == .build(tool), isEnabled: canBuild(tool)) { toggle(tool) }
                }
                ShelfButton(number: 4, title: "Carta", price: Price.card, left: table.deckCount, isOn: false, isEnabled: canBuyCard) { _ = play(.buyCard) }
                ShelfButton(number: 5, title: "Trocar", price: nil, left: nil, isOn: isTrading, isEnabled: canTrade) {
                    mode = isTrading ? .none : .trade(Draft())
                }
                if !isNarrow { cards(rows: 2) }
            }
        }
    }

    @ViewBuilder private func cards(rows: Int) -> some View {
        if view.cards.total > 0 { CardGrid(view: view, isLive: canPlay && mode == .none, rows: rows, use: use) }
    }

    /// Uma ajuda curta enquanto se escolhem bens.
    private var advice: String {
        switch picking {
        case .discard: return "Fique com o que falta para a próxima construção."
        case .plenty: return Card.plenty.note
        case .broker: return Card.broker.note
        case .idle, .trade:
            let rates = Good.allCases.map { "\(table.rate(view.seat, $0)) de \($0.name)" }
            return "O armazém dá 1 bem por " + rates.formatted(.list(type: .or).locale(.init(identifier: "pt_BR"))) + "."
        }
    }

    // MARK: Decisões

    private var isTrading: Bool { if case .trade = mode { true } else { false } }
    private var isMain: Bool { canPlay && table.phase == .main }
    private var canBuyCard: Bool { isMain && view.hand.contains(Price.card) && table.deckCount > 0 }
    private var canTrade: Bool { isMain && !view.hand.isEmpty }
    private func canBuild(_ tool: Tool) -> Bool { isMain && view.hand.contains(tool.price) && !places(tool).isEmpty }

    private var owed: Int { if case .discard(let owed) = table.phase { owed[view.seat] } else { 0 } }

    private func toggle(_ tool: Tool) {
        guard canBuild(tool) else { return }
        cursor = nil
        mode = mode == .build(tool) ? .none : .build(tool)
    }

    private func use(_ card: Card) {
        guard canPlay, view.canPlay(card) else { return }
        switch card {
        case .sieve: _ = play(.playSieve)
        case .roadwork: _ = play(.playRoadwork)
        case .plenty: mode = .plenty(Draft())
        case .broker: mode = .broker
        case .feast: break
        }
    }

    private func counter() {
        guard case .answer(let offer, _) = table.phase else { return }
        // Do lado da pessoa: ela dá o que o outro pediu.
        mode = .trade(Draft(give: offer.take, take: offer.give))
    }

    private func canOffer(_ draft: Draft) -> Bool {
        table.options.tradesWithPeople && draft.offer.isSensible && view.hand.contains(draft.give)
            && table.offers.count < Supply.offers && !table.offers.contains(draft.offer)
    }

    private func canCounter(_ draft: Draft) -> Bool {
        guard case .answer(let offer, _) = table.phase else { return false }
        let terms = Offer(give: draft.take, take: draft.give)
        return terms.isSensible && terms != offer && view.hand.contains(draft.give)
    }

    private func exchange() {
        guard case .trade(let draft) = mode, let moves = view.exchanges(for: draft.offer) else { return }
        mode = .none
        for move in moves { _ = play(move) }
    }

    private func confirm() {
        switch (table.phase, mode) {
        case (.discard, _): if discard.give.total == owed { _ = play(.discard(discard.give)) }
        case (.answer, .trade(let draft)):
            if canCounter(draft) { _ = play(.reply(.counter(Offer(give: draft.take, take: draft.give)))) }
        case (.main, .trade(let draft)):
            guard canOffer(draft) else { return exchange() }
            proposed = draft
            _ = play(.offer(draft.offer))
        case (_, .plenty(let draft)):
            let goods = Good.allCases.flatMap { Array(repeating: $0, count: draft.take[$0]) }
            if goods.count == 2 { _ = play(.playPlenty(goods[0], goods[1])) }
        case (_, .broker): break
        default: if let cursor { act(cursor) }
        }
    }

    private func partners(_ replies: [Reply?]) -> [Int] {
        table.seats.filter { seat in
            switch replies[seat] {
            case .yes: true
            case .counter(let terms): view.hand.contains(terms.give)
            case .no, nil: false
            }
        }
    }

    private func terms(_ offer: Offer, _ reply: Reply?) -> Offer { if case .counter(let better) = reply { better } else { offer } }

    /// Recusa sozinho o que a pessoa não pode pagar ou pediu para não ouvir.
    private var refusal: Int? {
        guard canPlay, case .answer(let offer, _) = table.phase,
              !view.hand.contains(offer.take) || quietTurn == table.turns else { return nil }
        return table.newsCount
    }

    // MARK: Escolha de bens

    private var picking: GoodsPicker.Kind {
        guard canPlay else { return .idle }
        if case .discard = table.phase { return .discard(discard) }
        return switch mode {
        case .trade(let draft): .trade(draft)
        case .plenty(let draft): .plenty(draft)
        case .broker: .broker
        default: .idle
        }
    }

    private func change(_ good: Good, _ step: Int) {
        isFocused = true
        let index = good.rawValue
        func moved(_ draft: Draft, _ range: ClosedRange<Int>) -> Draft {
            var next = draft
            next.column = index
            next.changes[index] = min(max(draft.changes[index] + step, range.lowerBound), range.upperBound)
            return next
        }
        if case .discard = table.phase {
            let next = moved(discard, -view.hand[good]...0)
            if next.give.total <= owed { discard = next }
            return
        }
        switch mode {
        case .trade(let draft): mode = .trade(moved(draft, -view.hand[good]...9))
        case .plenty(let draft):
            let next = moved(draft, 0...min(2, table.bank[good]))
            if next.take.total <= 2 { mode = .plenty(next) }
        case .broker: if step > 0 { _ = play(.playBroker(good)) }
        default: break
        }
    }

    // MARK: Teclado

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]), canPlay else { return .ignored }
        if picking != .idle, handlePicking(press.key) { return .handled }
        switch press.key {
        case .upArrow: step(0, -1)
        case .downArrow: step(0, 1)
        case .leftArrow: step(-1, 0)
        case .rightArrow: step(1, 0)
        case .return: confirm()
        case .space:
            guard table.phase == .roll, mode == .none else { return .ignored }
            _ = play(.roll)
        case .escape:
            if mode != .none { mode = .none } else if case .freeRoads = table.phase { _ = play(.withdraw) }
            else if case .choose = table.phase { _ = play(.withdraw) } else { cursor = nil }
        default: return handleLetter(press.characters.lowercased())
        }
        return .handled
    }

    /// As setas mudam o bem e a quantidade enquanto se escolhe.
    private func handlePicking(_ key: KeyEquivalent) -> Bool {
        let column: Int
        switch picking {
        case .discard(let draft), .trade(let draft), .plenty(let draft): column = draft.column
        case .broker, .idle: return false
        }
        func select(_ next: Int) {
            let next = (next + 5) % 5
            if case .discard = table.phase { discard.column = next } else if case .trade(var draft) = mode {
                draft.column = next
                mode = .trade(draft)
            } else if case .plenty(var draft) = mode {
                draft.column = next
                mode = .plenty(draft)
            }
        }
        switch key {
        case .leftArrow: select(column - 1)
        case .rightArrow: select(column + 1)
        case .upArrow: change(Good(rawValue: column)!, 1)
        case .downArrow: change(Good(rawValue: column)!, -1)
        default: return false
        }
        return true
    }

    private func handleLetter(_ text: String) -> KeyPress.Result {
        if let number = Int(text) {
            switch (table.phase, mode) {
            case (.haunt, .rob(let tile)):
                let victims = table.victims(at: tile)
                if victims.indices.contains(number - 1) { _ = play(.haunt(tile: tile, victim: victims[number - 1])) }
            case (.choose(_, let replies), _):
                let seats = partners(replies)
                if seats.indices.contains(number - 1) { _ = play(.settle(with: seats[number - 1])) }
            case (_, .broker): if let good = Good(rawValue: number - 1) { _ = play(.playBroker(good)) }
            case (_, .plenty): if let good = Good(rawValue: number - 1) { change(good, 1) }
            case (.main, _), (.roll, _):
                switch number {
                case 1...3: toggle(Tool(rawValue: number - 1)!)
                case 4: if canBuyCard { _ = play(.buyCard) }
                case 5: if canTrade { mode = isTrading ? .none : .trade(Draft()) }
                case 6...9: use([.sieve, .roadwork, .plenty, .broker][number - 6])
                default: return .ignored
                }
            default: return .ignored
            }
            return .handled
        }
        switch (text, table.phase) {
        case ("p", .main): if mode == .none { _ = play(.endTurn) }
        case ("a", .main): exchange()
        case ("s", .answer): if mode == .none { _ = play(.reply(.yes)) }
        case ("n", .answer): if mode == .none { _ = play(.reply(.no)) }
        case ("c", .answer): if mode == .none { counter() }
        default: return .ignored
        }
        return .handled
    }

    /// Leva o cursor ao lugar permitido mais próximo naquela direção.
    private func step(_ dx: CGFloat, _ dy: CGFloat) {
        let spots = spots, frame = BoardFrame(table.terrain, in: CGSize(width: 1000, height: 1000))
        guard !spots.isEmpty else { return }
        let places = spots.map { ($0, frame.place($0)) }.sorted { ($0.1.y, $0.1.x) < ($1.1.y, $1.1.x) }
        guard let cursor, spots.contains(cursor) else {
            // O primeiro toque mostra o lugar mais central.
            cursor = places.min { hypot($0.1.x - 500, $0.1.y - 500) < hypot($1.1.x - 500, $1.1.y - 500) }?.0
            return
        }
        let start = frame.place(cursor)
        func cost(_ place: CGPoint) -> CGFloat? {
            let (x, y) = (place.x - start.x, place.y - start.y)
            let along = x * dx + y * dy, aside = abs(x * dy) + abs(y * dx)
            return along > 1 ? along + aside * 2 : nil
        }
        let ahead = places.compactMap { spot, place in cost(place).map { (spot, $0) } }.min { $0.1 < $1.1 }
        guard let next = ahead?.0 else { return }
        self.cursor = next
        AccessibilityNotification.Announcement(RincaoBoard.describe(next, table)).post()
    }
}

extension Tool {
    var name: String {
        switch self {
        case .road: "Estrada"
        case .ranch: "Rancho"
        case .town: "Vila"
        }
    }

    var price: Goods {
        switch self {
        case .road: Price.road
        case .ranch: Price.ranch
        case .town: Price.town
        }
    }

    var noPlace: String {
        switch self {
        case .road: "Não há onde abrir mais estradas."
        case .ranch: "Não há lugar livre junto das suas estradas."
        case .town: "Uma vila toma o lugar de um rancho seu."
        }
    }

    /// Peças que ainda restam.
    func left(_ table: RincaoTable, _ seat: Int) -> Int {
        switch self {
        case .road: Supply.roads - table.roadCount[seat]
        case .ranch: Supply.ranches - table.ranchCount[seat]
        case .town: Supply.towns - table.townCount[seat]
        }
    }
}
