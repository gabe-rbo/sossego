import CardCore
import CardUI
import SpiderRules
import SuiteUI
import SwiftUI

/// A mesa, com mouse e teclado.
struct SpiderTable: View {
    let state: SpiderRules.State
    let canAct: Bool
    let play: (SpiderRules.Move) -> Bool

    @State private var cursor = SpiderCursor()
    /// A primeira carta da sequência pega com o teclado.
    @State private var held: Card?
    @State private var isCursorVisible = false
    /// Aviso de que o monte não pode distribuir agora.
    @State private var isDealBlocked = false
    @FocusState private var isFocused: Bool

    private var heldCards: [Card] { held.map { cards(liftedBy: $0) } ?? [] }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { proxy in
                let layout = SpiderLayout(state: state, available: proxy.size)
                ZStack(alignment: .topLeading) {
                    CardTable(
                        metrics: layout.metrics, placements: layout.placements, zones: layout.zones,
                        selection: Set(heldCards),
                        lift: { canAct ? cards(liftedBy: $0) : [] },
                        canDrop: { cards, zone in
                            guard case let .column(index) = zone, let lead = cards.first else { return false }
                            return SpiderRules.destinations(forRunAt: lead, in: state).contains(index)
                        },
                        onDrop: { cards, zone in
                            if case let .column(index) = zone, let lead = cards.first { drop(lead, on: index) }
                        },
                        onTapCard: tap,
                        onTapZone: tap(zone:))
                    if isCursorVisible, isFocused, canAct {
                        outline(layout.frame(at: cursor), layout)
                    }
                }
            }
            // Espaço fixo, para o aviso não mudar o tamanho das cartas.
            Text(isDealBlocked ? "Preencha as colunas vazias antes de distribuir." : " ")
                .font(.callout)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(phases: [.down, .repeat], action: handleKey)
        .onChange(of: state) {
            held = nil
            isDealBlocked = false
            cursor.clamp()
        }
    }

    private func outline(_ frame: CGRect, _ layout: SpiderLayout) -> some View {
        RoundedRectangle(cornerRadius: layout.metrics.cornerRadius + 3, style: .continuous)
            .strokeBorder(Theme.selection, lineWidth: 3)
            .frame(width: frame.width + 6, height: frame.height + 6)
            .offset(x: frame.minX - 3, y: frame.minY - 3)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: Jogadas

    private func cards(liftedBy card: Card) -> [Card] {
        guard let run = SpiderRules.run(startingAt: card, in: state) else { return [] }
        return Array(state.columns[run.column].faceUp.suffix(run.count))
    }

    private func drop(_ card: Card, on column: Int) {
        guard let run = SpiderRules.run(startingAt: card, in: state) else { return }
        if play(.move(from: run.column, to: column, count: run.count)) { held = nil }
    }

    private func drop(card: Card, orCancelOn column: Int) {
        if SpiderRules.run(startingAt: card, in: state)?.column == column {
            held = nil
        } else {
            drop(card, on: column)
        }
    }

    private func deal() {
        guard canAct, !state.stock.isEmpty, !play(.deal) else { return }
        isDealBlocked = true
        announce("Preencha as colunas vazias antes de distribuir.")
    }

    private func tap(_ card: Card) {
        isFocused = true
        isCursorVisible = false
        guard canAct else { return }
        if state.stock.contains(card) { return deal() }
        if let held, let column = column(of: card) {
            drop(card: held, orCancelOn: column)
        } else if let move = SpiderRules.bestMove(forRunAt: card, in: state) {
            _ = play(move)
        }
    }

    private func tap(zone: SpiderLayout.Zone) {
        isFocused = true
        switch zone {
        case .stock: deal()
        case let .column(index): if canAct, let held { drop(card: held, orCancelOn: index) }
        case .completed: break
        }
    }

    private func column(of card: Card) -> Int? {
        state.columns.firstIndex { $0.faceUp.contains(card) || $0.faceDown.contains(card) }
    }

    // MARK: Teclado

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        // Só as setas repetem: segurar uma tecla não distribui várias vezes.
        if press.phase == .repeat, ![.leftArrow, .rightArrow, .upArrow, .downArrow].contains(press.key) {
            return .handled
        }
        switch press.key {
        case .leftArrow: move { $0.move(across: -1) }
        case .rightArrow: move { $0.move(across: 1) }
        case .upArrow: move { $0.moveUp(in: state, holding: held != nil) }
        case .downArrow: move { $0.moveDown() }
        case .space, .return: act()
        case .escape:
            guard held != nil else { return .ignored }
            held = nil
        default:
            guard press.characters.lowercased() == "d" else { return .ignored }
            deal()
        }
        return .handled
    }

    /// O primeiro toque só mostra onde o cursor está.
    private func move(_ change: (inout SpiderCursor) -> Void) {
        if isCursorVisible { change(&cursor) }
        isCursorVisible = true
        announce(cursor.description(in: state))
    }

    private func act() {
        guard canAct else { return }
        guard isCursorVisible else {
            isCursorVisible = true
            announce(cursor.description(in: state))
            return
        }
        if cursor.isOnStock {
            deal()
        } else if let held {
            drop(card: held, orCancelOn: cursor.column)
            if self.held != nil { announce("Aí não dá.") }
        } else if let card = cursor.card(in: state), !cards(liftedBy: card).isEmpty {
            held = card
            announce("\(card.name) na mão.")
        }
    }

    private func announce(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }
}

/// Onde o cursor do teclado está: o monte, ou uma coluna e quantas cartas do topo.
struct SpiderCursor: Equatable {
    var isOnStock = false
    var column = 0
    var depth = 1

    mutating func move(across delta: Int) {
        guard !isOnStock else { return }
        depth = 1
        column = (column + delta + SpiderRules.columnCount) % SpiderRules.columnCount
    }

    mutating func moveUp(in state: SpiderRules.State, holding: Bool) {
        guard !isOnStock else { return }
        if !holding, depth < SpiderRules.runLength(inColumn: column, of: state) {
            depth += 1
        } else {
            depth = 1
            // Com a sequência na mão o monte não serve de destino.
            if !holding { isOnStock = true }
        }
    }

    mutating func moveDown() {
        if isOnStock {
            isOnStock = false
            column = 0
        } else {
            depth = max(1, depth - 1)
        }
    }

    /// Depois de uma jogada, a sequência sob o cursor pode ter mudado.
    mutating func clamp() { depth = 1 }

    func card(in state: SpiderRules.State) -> Card? {
        let cards = state.columns[column].faceUp
        return !isOnStock && cards.indices.contains(cards.count - depth) ? cards[cards.count - depth] : nil
    }

    func description(in state: SpiderRules.State) -> String {
        if isOnStock { return "monte, \(state.stock.count) cartas" }
        guard let card = card(in: state) else { return "coluna \(column + 1), vazia" }
        let hidden = state.columns[column].faceDown.count
        let under = hidden == 0 ? "" : ", \(hidden) \(hidden == 1 ? "fechada" : "fechadas")"
        let more = depth > 1 ? " e mais \(depth - 1)" : ""
        return "\(card.name)\(more), coluna \(column + 1)\(under)"
    }
}

/// Geometria da mesa: monte e sequências retiradas em cima; dez colunas embaixo.
struct SpiderLayout {
    enum Zone: Hashable {
        case stock
        case completed(Int)
        case column(Int)
    }

    private(set) var metrics: CardMetrics
    private(set) var placements: [CardPlacement] = []
    private(set) var zones: [CardZone<Zone>] = []
    private let state: SpiderRules.State

    init(state: SpiderRules.State, available: CGSize) {
        self.state = state
        let columns = CGFloat(SpiderRules.columnCount)
        let gapRatio: CGFloat = 0.12
        var width = min(available.width / (columns + (columns - 1) * gapRatio), available.height / 5.6)
        // Uma coluna muito comprida pede cartas menores, para o índice de cada uma continuar legível.
        func isCrowded(_ metrics: CardMetrics) -> Bool {
            let room = available.height - 2 * metrics.height - metrics.width * gapRatio * 2.4
            return state.columns.contains {
                $0.faceUp.count > 1
                    && metrics.steps(faceDown: $0.faceDown.count, faceUp: $0.faceUp.count, room: room).open < 12
            }
        }
        while width > 58, isCrowded(CardMetrics(width: width)) { width -= 2 }
        metrics = CardMetrics(width: width)
        let gap = metrics.width * gapRatio
        let left = (available.width - columns * metrics.width - (columns - 1) * gap) / 2
        func x(_ column: Int) -> CGFloat { left + CGFloat(column) * (metrics.width + gap) }
        func slot(_ x: CGFloat, _ y: CGFloat) -> CGRect { CGRect(origin: CGPoint(x: x, y: y), size: metrics.size) }

        // Cada distribuição que falta aparece como um degrau do monte.
        let deals = (state.stock.count + SpiderRules.columnCount - 1) / SpiderRules.columnCount
        zones.append(CardZone(
            .stock, frame: slot(x(0), 0), symbol: state.stock.isEmpty ? "xmark" : nil,
            label: state.stock.isEmpty ? "Monte vazio" : "Monte, distribuir mais uma carta por coluna"))
        for (index, card) in state.stock.enumerated() {
            let step = max(0, deals - 1 - (state.stock.count - 1 - index) / SpiderRules.columnCount)
            placements.append(CardPlacement(
                card, at: CGPoint(x: x(0) + CGFloat(step) * metrics.closedStep, y: 0), isFaceUp: false))
        }

        for index in 0..<SpiderRules.runCount {
            let origin = CGPoint(x: x(index + 2), y: 0)
            zones.append(CardZone(
                .completed(index), frame: slot(origin.x, 0), label: "Sequência completa \(index + 1)"))
            // O ás primeiro, para o rei ficar em cima.
            if index < state.completed.count {
                placements += state.completed[index].reversed().map { CardPlacement($0, at: origin) }
            }
        }

        let top = metrics.height + gap * 2.4
        for (index, column) in state.columns.enumerated() {
            let steps = metrics.steps(
                faceDown: column.faceDown.count, faceUp: column.faceUp.count, room: available.height - top - metrics.height)
            var y = top
            for card in column.faceDown {
                placements.append(CardPlacement(card, at: CGPoint(x: x(index), y: y), isFaceUp: false))
                y += steps.closed
            }
            for card in column.faceUp {
                placements.append(CardPlacement(card, at: CGPoint(x: x(index), y: y)))
                y += steps.open
            }
            zones.append(CardZone(
                .column(index),
                frame: CGRect(x: x(index), y: top, width: metrics.width, height: max(metrics.height, available.height - top)),
                label: "Coluna \(index + 1)"))
        }
    }

    /// O contorno do cursor: da carta escolhida até o fim da coluna.
    func frame(at cursor: SpiderCursor) -> CGRect {
        if cursor.isOnStock {
            let last = placements.last { state.stock.last == $0.card }?.origin ?? zones[0].frame.origin
            return CGRect(origin: last, size: metrics.size)
        }
        let cards = state.columns[cursor.column].faceUp
        let zone = zones.first { $0.id == .column(cursor.column) }?.frame.origin ?? .zero
        func origin(_ card: Card?) -> CGPoint? { card.flatMap { card in placements.first { $0.card == card }?.origin } }
        let first = origin(cursor.card(in: state)) ?? zone
        let last = origin(cards.last) ?? zone
        return CGRect(x: first.x, y: first.y, width: metrics.width, height: last.y + metrics.height - first.y)
    }
}
