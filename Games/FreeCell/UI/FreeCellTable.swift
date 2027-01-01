import CardCore
import CardUI
import FreeCellRules
import SuiteUI
import SwiftUI

/// A mesa: mouse, teclado e o destaque da dica.
struct FreeCellTable: View {
    let state: FreeCellRules.State
    let hint: FreeCellRules.Hint?
    let canAct: Bool
    let play: (FreeCellRules.Move) -> Bool
    let collect: () -> Void
    let askHint: () -> Void

    @State private var cursor = FreeCellCursor()
    /// A primeira carta da sequência pega com o teclado.
    @State private var held: Card?
    @State private var isCursorVisible = false
    @FocusState private var isFocused: Bool

    /// As cartas pegas, se ainda puderem ser.
    private var heldCards: [Card] { held.map { cards(liftedBy: $0) } ?? [] }

    var body: some View {
        GeometryReader { proxy in
            let layout = FreeCellLayout(state: state, available: proxy.size)
            ZStack(alignment: .topLeading) {
                CardTable(
                    metrics: layout.metrics, placements: layout.placements, zones: layout.zones,
                    selection: Set(heldCards + (hint?.cards ?? [])),
                    lift: { canAct ? cards(liftedBy: $0) : [] },
                    canDrop: { cards, pile in
                        cards.first.map { FreeCellRules.destinations(forRunAt: $0, in: state).contains(pile) } ?? false
                    },
                    onDrop: { cards, pile in cards.first.map { drop($0, on: pile) } },
                    onTapCard: tap,
                    onTapZone: tap(zone:))
                if let hint, !hint.cards.isEmpty {
                    outline(layout.landing(on: hint.move.to), layout, color: Theme.done)
                }
                if isCursorVisible, isFocused, canAct {
                    outline(layout.frame(at: cursor), layout, color: Theme.selection)
                }
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(phases: [.down, .repeat], action: handleKey)
        .onChange(of: state) {
            held = nil
            cursor.clamp(to: state)
        }
    }

    private func outline(_ frame: CGRect, _ layout: FreeCellLayout, color: Color) -> some View {
        RoundedRectangle(cornerRadius: layout.metrics.cornerRadius + 3, style: .continuous)
            .strokeBorder(color, lineWidth: 3)
            .frame(width: frame.width + 6, height: frame.height + 6)
            .offset(x: frame.minX - 3, y: frame.minY - 3)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: Jogadas

    private func cards(liftedBy card: Card) -> [Card] {
        guard let run = FreeCellRules.run(startingAt: card, in: state) else { return [] }
        return Array(state.cards(in: run.source).suffix(run.count))
    }

    private func drop(_ card: Card, on pile: FreeCellRules.Pile) {
        guard let run = FreeCellRules.run(startingAt: card, in: state) else { return }
        if play(.init(from: run.source, to: pile, count: run.count)) { held = nil }
    }

    private func tap(_ card: Card) {
        isFocused = true
        isCursorVisible = false
        guard canAct else { return }
        if let held, let pile = pile(of: card) {
            drop(card: held, orCancelOn: pile)
        } else if let move = FreeCellRules.bestMove(forRunAt: card, in: state) {
            _ = play(move)
        }
    }

    private func tap(zone: FreeCellRules.Pile) {
        isFocused = true
        guard canAct, let held else { return }
        drop(card: held, orCancelOn: zone)
    }

    private func drop(card: Card, orCancelOn pile: FreeCellRules.Pile) {
        if FreeCellRules.run(startingAt: card, in: state)?.source == pile {
            held = nil
        } else {
            drop(card, on: pile)
        }
    }

    private func pile(of card: Card) -> FreeCellRules.Pile? {
        if let index = state.cells.firstIndex(of: card) { return .cell(index) }
        if let index = state.columns.firstIndex(where: { $0.contains(card) }) { return .column(index) }
        return card.suit.map(FreeCellRules.Pile.foundation)
    }

    // MARK: Teclado

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        // Só as setas repetem: segurar uma tecla não joga várias vezes.
        if press.phase == .repeat, ![.leftArrow, .rightArrow, .upArrow, .downArrow].contains(press.key) {
            return .handled
        }
        switch press.key {
        case .leftArrow: move { $0.move(across: -1, in: state) }
        case .rightArrow: move { $0.move(across: 1, in: state) }
        case .upArrow: move { $0.moveUp(in: state, holding: held != nil) }
        case .downArrow: move { $0.moveDown(in: state) }
        case .space, .return: act()
        case .escape:
            guard held != nil else { return .ignored }
            held = nil
        default:
            switch press.characters.lowercased() {
            case "r": collect()
            case "h": askHint()
            default: return .ignored
            }
        }
        return .handled
    }

    /// O primeiro toque só mostra onde o cursor está.
    private func move(_ change: (inout FreeCellCursor) -> Void) {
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
        if let held {
            let destination = cursor.pile
            drop(card: held, orCancelOn: destination)
            if self.held != nil { announce("Aí não dá.") }
        } else if let card = cursor.card(in: state), !cursor.pile.isFoundation, !cards(liftedBy: card).isEmpty {
            held = card
            announce("\(card.name) na mão.")
        }
    }

    private func announce(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }
}

extension FreeCellRules.Pile {
    var isFoundation: Bool {
        if case .foundation = self { true } else { false }
    }
}

/// Onde o cursor do teclado está: uma pilha e, nas colunas, quantas cartas do topo.
struct FreeCellCursor: Equatable {
    var pile: FreeCellRules.Pile = .column(0)
    var depth = 1

    /// A linha de cima, da esquerda para a direita.
    private static func topRow(_ state: FreeCellRules.State) -> [FreeCellRules.Pile] {
        state.cells.indices.map(FreeCellRules.Pile.cell) + Suit.allCases.map(FreeCellRules.Pile.foundation)
    }

    mutating func move(across delta: Int, in state: FreeCellRules.State) {
        depth = 1
        if case let .column(index) = pile {
            pile = .column((index + delta + FreeCellRules.columnCount) % FreeCellRules.columnCount)
            return
        }
        let row = Self.topRow(state)
        let index = row.firstIndex(of: pile) ?? 0
        pile = row[(index + delta + row.count) % row.count]
    }

    mutating func moveUp(in state: FreeCellRules.State, holding: Bool) {
        guard case let .column(index) = pile else { return }
        if !holding, depth < FreeCellRules.runLength(inColumn: index, of: state) {
            depth += 1
            return
        }
        depth = 1
        let cells = state.cells.count
        pile = index >= 4 ? .foundation(Suit(rawValue: index - 4)!) : .cell(min(index, cells - 1))
    }

    mutating func moveDown(in state: FreeCellRules.State) {
        switch pile {
        case .column: depth = max(1, depth - 1)
        case let .cell(index): pile = .column(index)
        case let .foundation(suit): pile = .column(4 + suit.rawValue)
        }
    }

    /// Depois de uma jogada, a sequência sob o cursor pode ter diminuído.
    mutating func clamp(to state: FreeCellRules.State) {
        if case let .cell(index) = pile, index >= state.cells.count { pile = .cell(state.cells.count - 1) }
        depth = 1
    }

    func card(in state: FreeCellRules.State) -> Card? {
        let cards = state.cards(in: pile)
        return cards.indices.contains(cards.count - depth) ? cards[cards.count - depth] : nil
    }

    func description(in state: FreeCellRules.State) -> String {
        let place = switch pile {
        case let .cell(index): "célula \(index + 1)"
        case let .foundation(suit): "fundação de \(suit.name)"
        case let .column(index): "coluna \(index + 1)"
        }
        guard let card = card(in: state) else { return "\(place), vazia" }
        return depth > 1 ? "\(card.name) e mais \(depth - 1), \(place)" : "\(card.name), \(place)"
    }
}

/// Geometria da mesa: células e fundações em cima; oito colunas embaixo.
struct FreeCellLayout {
    private(set) var metrics: CardMetrics
    private(set) var placements: [CardPlacement] = []
    private(set) var zones: [CardZone<FreeCellRules.Pile>] = []
    private let state: FreeCellRules.State

    init(state: FreeCellRules.State, available: CGSize) {
        self.state = state
        let columns = CGFloat(FreeCellRules.columnCount)
        let gapRatio: CGFloat = 0.18
        // A altura reserva espaço para uma coluna de tamanho comum; as maiores se apertam.
        var width = min(available.width / (columns + (columns - 1) * gapRatio), available.height / 5.4)
        // Uma coluna muito comprida pede cartas menores, para o índice de cada uma continuar legível.
        let longest = state.columns.map(\.count).max() ?? 0
        func isCrowded(_ metrics: CardMetrics) -> Bool {
            let room = available.height - 2 * metrics.height - metrics.width * gapRatio * 1.6
            return longest > 1 && metrics.steps(faceDown: 0, faceUp: longest, room: room).open < 12
        }
        while width > 58, isCrowded(CardMetrics(width: width)) { width -= 2 }
        metrics = CardMetrics(width: width)
        let gap = metrics.width * gapRatio
        let left = (available.width - columns * metrics.width - (columns - 1) * gap) / 2
        func x(_ column: Int) -> CGFloat { left + CGFloat(column) * (metrics.width + gap) }
        func slot(_ x: CGFloat, _ y: CGFloat) -> CGRect { CGRect(origin: CGPoint(x: x, y: y), size: metrics.size) }

        for (index, card) in state.cells.enumerated() {
            zones.append(CardZone(.cell(index), frame: slot(x(index), 0), label: "Célula livre \(index + 1)"))
            if let card { placements.append(CardPlacement(card, at: CGPoint(x: x(index), y: 0))) }
        }
        for suit in Suit.allCases {
            let origin = CGPoint(x: x(4 + suit.rawValue), y: 0)
            zones.append(CardZone(
                .foundation(suit), frame: slot(origin.x, 0), symbol: suit.symbolName,
                label: "Fundação de \(suit.name)"))
            placements += state.foundation(suit).map { CardPlacement($0, at: origin) }
        }

        let top = metrics.height + gap * 1.6
        for (index, column) in state.columns.enumerated() {
            let step = metrics.steps(faceDown: 0, faceUp: column.count, room: available.height - top - metrics.height).open
            for (position, card) in column.enumerated() {
                let y = top + CGFloat(position) * step
                placements.append(CardPlacement(card, at: CGPoint(x: x(index), y: y)))
            }
            zones.append(CardZone(
                .column(index),
                frame: CGRect(x: x(index), y: top, width: metrics.width, height: max(metrics.height, available.height - top)),
                label: "Coluna \(index + 1)"))
        }
    }

    private func origin(of card: Card) -> CGPoint? { placements.first { $0.card == card }?.origin }

    private func slotOrigin(of pile: FreeCellRules.Pile) -> CGPoint {
        zones.first { $0.id == pile }?.frame.origin ?? .zero
    }

    /// Onde uma carta solta nesta pilha ficaria.
    func landing(on pile: FreeCellRules.Pile) -> CGRect {
        let origin = state.cards(in: pile).last.flatMap(origin(of:)) ?? slotOrigin(of: pile)
        return CGRect(origin: origin, size: metrics.size)
    }

    /// O contorno do cursor: da carta escolhida até o fim da coluna.
    func frame(at cursor: FreeCellCursor) -> CGRect {
        var frame = landing(on: cursor.pile)
        if let first = cursor.card(in: state).flatMap(origin(of:)) {
            frame = CGRect(x: first.x, y: first.y, width: metrics.width, height: frame.maxY - first.y)
        }
        return frame
    }
}
