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
        metrics = CardMetrics(width: max(40, min(112, byHeight, size.width / 7.8)))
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

        let shown = state.phase == .over && state.result?.winner == 0 ? [] : state.hand(in: order)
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
        let cards = state.phase == .over && state.result?.winner == seat ? [] : state.hands[seat]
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

    private mutating func addWin(_ win: CachetaWin, state: CachetaRules.State, width: CGFloat, y: CGFloat) {
        let groups = win.melds + (win.spare.map { [[$0]] } ?? [])
        // Cabe entre as mãos dos lados, que ocupam 0,65 de carta cada uma.
        let room = width - (state.seatCount > 2 ? 2 * (metrics.width * 0.65 + 8) : 0)
        let covered = groups.reduce(0) { $0 + $1.count - 1 }
        // O valor e o naipe das cartas cobertas valem mais que o intervalo entre os jogos, que se aperta primeiro.
        let free = room - metrics.width * CGFloat(groups.count), gaps = CGFloat(max(1, groups.count - 1)), narrow = metrics.width * 0.08
        let step = min(metrics.width * 0.38, (free - gaps * narrow) / CGFloat(max(1, covered)))
        let gap = min(step * 2 / 3, (free - step * CGFloat(covered)) / gaps), middle = width / 2
        let total = groups.reduce(CGFloat(groups.count - 1) * gap) { $0 + metrics.width + CGFloat($1.count - 1) * step }
        var x = middle - total / 2
        for group in groups {
            for card in group {
                placements.append(CardPlacement(card, at: CGPoint(x: x, y: y)))
                if state.isWild(card) { wilds.append(CGRect(x: x, y: y, width: step, height: metrics.height)) }
                x += step
            }
            x += metrics.width - step
            if group == groups.last, win.spare != nil {
                spare = CGRect(x: x - metrics.width, y: y, width: metrics.width, height: metrics.height)
            }
            x += gap
        }
    }
}
