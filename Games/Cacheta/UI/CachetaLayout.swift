import CachetaRules
import CardCore
import CardUI
import SwiftUI

/// Geometria da mesa: a mão embaixo, os outros em volta e, no meio, o monte, o lixo e a vira. No fim da rodada
/// os jogos de quem bateu tomam o lugar deles.
struct CachetaLayout {
    enum Zone: Hashable { case stock, pile, hand }

    private(set) var metrics = CardMetrics(width: 40)
    private(set) var placements: [CardPlacement] = []
    private(set) var zones: [CardZone<Zone>] = []
    private(set) var hand: [(card: Card, frame: CGRect)] = []
    private(set) var handStep: CGFloat = 0
    /// Nome e pontos de cada lugar.
    private(set) var badges: [CGRect] = []
    private(set) var vira = CGRect.zero
    private(set) var stock = CGRect.zero
    private(set) var spare: CGRect?
    /// Os curingas nos jogos de quem bateu, só a parte à vista.
    private(set) var wilds: [CGRect] = []
    private(set) var status = CGRect.zero
    private(set) var controls = CGRect.zero

    static let badgeSize = CGSize(width: 128, height: 40)
    private static let statusHeight: CGFloat = 20
    private static let controlsHeight: CGFloat = 32
    private static let labelHeight: CGFloat = 20

    init(state: CachetaRules.State, order: HandOrder, size: CGSize) {
        let fixed = Self.badgeSize.height + Self.statusHeight + Self.controlsHeight + Self.labelHeight + 40
        // A mão, a carta do meio e meia altura da mão da frente.
        let byHeight = (size.height - fixed) / (2.65 * 1.4)
        var cardWidth = min(112, byHeight, size.width / 7.8)
        if state.phase == .over, let win = state.result?.win {
            cardWidth = min(cardWidth, (size.width - Self.sideRoom(state).margin) / (Self.winWidth(win) + Self.sideRoom(state).cards))
        }
        metrics = CardMetrics(width: max(40, cardWidth))
        let (width, height) = (metrics.width, metrics.height)

        let handY = size.height - height
        controls = CGRect(x: 0, y: handY - height * 0.08 - 6 - Self.controlsHeight, width: size.width, height: Self.controlsHeight)
        status = CGRect(x: 0, y: controls.minY - Self.statusHeight - 2, width: size.width, height: Self.statusHeight)

        // Em volta: as mãos fechadas saem pela borda.
        let tableTop = height * 0.55 + Self.badgeSize.height + 6
        let tableBottom = status.minY - 6
        let middleY = tableTop + (tableBottom - tableTop - height - Self.labelHeight) / 2
        badges = [CGRect(x: 0, y: controls.midY - Self.badgeSize.height / 2, width: Self.badgeSize.width, height: Self.badgeSize.height)]
        for seat in 1..<state.seatCount { addOpponent(seat, state: state, size: size, tableTop: tableTop, tableBottom: tableBottom) }

        if state.phase == .over, let win = state.result?.win {
            addWin(win, state: state, width: size.width, y: middleY)
        } else {
            addPiles(state, middle: size.width / 2, y: middleY)
        }

        let shown = state.phase == .over && state.result?.winner == 0 && state.result?.win != nil ? [] : state.hand(in: order)
        handStep = min(width + 6, (size.width - width) / 9)
        let left = (size.width - width - handStep * CGFloat(max(0, shown.count - 1))) / 2
        for (index, card) in shown.enumerated() {
            let origin = CGPoint(x: left + CGFloat(index) * handStep, y: handY)
            placements.append(CardPlacement(card, at: origin))
            hand.append((card, CGRect(origin: origin, size: metrics.size)))
        }
        zones.append(CardZone(.hand, frame: CGRect(x: 0, y: controls.maxY, width: size.width, height: size.height - controls.maxY),
                              isOutlined: false, label: "Sua mão"))
    }

    private mutating func addOpponent(_ seat: Int, state: CachetaRules.State, size: CGSize, tableTop: CGFloat, tableBottom: CGFloat) {
        let (width, height) = (metrics.width, metrics.height), badge = Self.badgeSize
        let cards = state.ran[seat] || state.phase == .over && state.result?.winner == seat && state.result?.win != nil ? [] : state.hands[seat]
        let side = CachetaNames.side(seat, players: state.seatCount)
        if side == 2 {
            let step = metrics.closedStep * 1.2
            let left = (size.width - width - 9 * step) / 2
            for (index, card) in cards.enumerated() {
                placements.append(CardPlacement(card, at: CGPoint(x: left + CGFloat(index) * step, y: -height * 0.45), isFaceUp: false))
            }
            badges.append(CGRect(x: (size.width - badge.width) / 2, y: height * 0.55 + 4, width: badge.width, height: badge.height))
            return
        }
        let room = tableBottom - tableTop
        let step = max(2, min(metrics.closedStep * 0.8, (room - height - badge.height) / 9))
        // No fim da rodada a etiqueta sobe, para não ficar sob os jogos de quem bateu.
        let top = state.phase == .over ? tableTop + 6 : max(tableTop + 6, tableTop + (room - height - 9 * step + badge.height) / 2)
        let x = side == 1 ? -width * 0.35 : size.width - width * 0.65
        for (index, card) in cards.enumerated() {
            placements.append(CardPlacement(card, at: CGPoint(x: x, y: top + CGFloat(index) * step), isFaceUp: false))
        }
        badges.append(CGRect(x: side == 1 ? 0 : size.width - badge.width, y: top - badge.height - 6, width: badge.width, height: badge.height))
    }

    private mutating func addPiles(_ state: CachetaRules.State, middle: CGFloat, y: CGFloat) {
        let gap = metrics.width * 0.3
        let left = middle - metrics.width * 1.5 - gap
        func frame(_ index: CGFloat) -> CGRect {
            CGRect(origin: CGPoint(x: left + index * (metrics.width + gap), y: y), size: metrics.size)
        }
        (vira, stock) = (frame(0), frame(1))
        placements.append(CardPlacement(state.vira, at: vira.origin))
        // As de baixo ficam escondidas; bastam as duas de cima para a próxima já estar lá quando uma sai.
        for card in state.stock.suffix(2) { placements.append(CardPlacement(card, at: stock.origin, isFaceUp: false)) }
        for card in state.pile.suffix(2) { placements.append(CardPlacement(card, at: frame(2).origin)) }
        zones.append(CardZone(.stock, frame: stock, label: "Monte"))
        zones.append(CardZone(.pile, frame: frame(2), symbol: "tray", label: "Lixo"))
    }

    /// Quanto de uma carta coberta aparece, em larguras de carta: o valor e o naipe, que no dez vão mais longe.
    private static func corner(_ card: Card) -> CGFloat {
        switch card.rank {
        case .ten: 0.59
        case .queen: 0.5
        default: 0.48
        }
    }
    private static let narrowGap: CGFloat = 0.1, wideGap: CGFloat = 0.25

    /// O que as mãos dos lados ocupam na mesa.
    private static func sideRoom(_ state: CachetaRules.State) -> (cards: CGFloat, margin: CGFloat) {
        state.seatCount > 2 ? (1.3, 16) : (0, 0)
    }

    private static func winGroups(_ win: CachetaWin) -> [[Card]] { win.melds + (win.spare.map { [[$0]] } ?? []) }

    /// A largura dos jogos de quem bateu, em larguras de carta, com o menor intervalo entre eles.
    private static func winWidth(_ win: CachetaWin) -> CGFloat {
        let groups = winGroups(win)
        return groups.joined().reduce(CGFloat(groups.count - 1) * narrowGap) { $0 + corner($1) }
            + groups.reduce(0) { $0 + 1 - corner($1.last!) }
    }

    private mutating func addWin(_ win: CachetaWin, state: CachetaRules.State, width: CGFloat, y: CGFloat) {
        let groups = Self.winGroups(win), gaps = CGFloat(groups.count - 1), side = Self.sideRoom(state)
        // Cabe entre as mãos dos lados; o que sobra alarga os intervalos.
        let tight = Self.winWidth(win) * metrics.width, free = width - side.cards * metrics.width - side.margin - tight
        let extra = gaps > 0 ? max(0, min(metrics.width * (Self.wideGap - Self.narrowGap), free / gaps)) : 0
        var x = (width - tight - extra * gaps) / 2
        for group in groups {
            for card in group {
                let step = Self.corner(card) * metrics.width
                placements.append(CardPlacement(card, at: CGPoint(x: x, y: y)))
                if state.isWild(card) { wilds.append(CGRect(x: x, y: y, width: step, height: metrics.height)) }
                x += card == group.last ? metrics.width : step
            }
            if group == groups.last, win.spare != nil {
                spare = CGRect(x: x - metrics.width, y: y, width: metrics.width, height: metrics.height)
            }
            x += Self.narrowGap * metrics.width + extra
        }
    }
}
