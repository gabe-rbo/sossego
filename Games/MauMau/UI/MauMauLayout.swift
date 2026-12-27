import CardCore
import CardUI
import MauMauRules
import SwiftUI

/// Geometria da mesa: os outros em cima, na ordem em que jogam no sentido do relógio; no meio o monte e a carta da vez;
/// a mão embaixo, em quantas fileiras precisar.
struct MauMauLayout {
    enum Zone: Hashable { case stock, pile }

    private(set) var metrics = CardMetrics(width: 40)
    private(set) var placements: [CardPlacement] = []
    private(set) var zones: [CardZone<Zone>] = []
    /// As cartas da mão e a parte à vista de cada uma.
    private(set) var hand: [(card: Card, frame: CGRect, visible: CGRect)] = []
    private(set) var badges: [CGRect] = []
    private(set) var stock = CGRect.zero
    private(set) var pile = CGRect.zero
    private(set) var news = CGRect.zero
    private(set) var status = CGRect.zero
    private(set) var controls = CGRect.zero

    static let badgeHeight: CGFloat = 38
    private static let statusHeight: CGFloat = 20, controlsHeight: CGFloat = 32, newsHeight: CGFloat = 18, labelHeight: CGFloat = 18
    /// Quanto da fileira de trás aparece acima da seguinte.
    private static let rowStep: CGFloat = 0.36

    init(state: MauMauRules.State, size: CGSize) {
        let cards = state.hands[0].sortedForHand()
        let fixed = Self.badgeHeight + Self.statusHeight + Self.controlsHeight + Self.newsHeight + Self.labelHeight + 48
        // Mais cartas, mais fileiras; e com mais fileiras a carta encolhe um pouco para tudo caber.
        var rows = 0
        repeat {
            rows += 1
            let heights = 2.6 + CGFloat(rows - 1) * Self.rowStep
            metrics = CardMetrics(width: max(36, min(112, (size.height - fixed) / (heights * 1.4), size.width / 7.8)))
        } while rows < 5 && rows * (Int((size.width - metrics.width) / metrics.openStep) + 1) < cards.count
        let perRow = max(1, Int((Double(cards.count) / Double(rows)).rounded(.up)))
        let (width, height) = (metrics.width, metrics.height)

        let handTop = size.height - height - CGFloat(rows - 1) * height * Self.rowStep
        controls = CGRect(x: 0, y: handTop - height * 0.08 - 6 - Self.controlsHeight, width: size.width, height: Self.controlsHeight)
        status = CGRect(x: 0, y: controls.minY - Self.statusHeight - 2, width: size.width, height: Self.statusHeight)

        // As mãos dos outros saem pela borda de cima.
        let fanBottom = height * 0.55
        badges = [CGRect(x: 0, y: controls.minY - 3, width: 120, height: Self.badgeHeight)]
        let others = state.seatCount - 1, column = size.width / CGFloat(others)
        for seat in 1...others {
            let middle = column * (CGFloat(seat) - 0.5), hand = state.hands[seat]
            let isOpen = state.phase == .over
            let step = min(isOpen ? metrics.openStep : metrics.closedStep, max(0, column - 10 - width) / CGFloat(max(1, hand.count - 1)))
            let left = middle - (width + step * CGFloat(max(0, hand.count - 1))) / 2
            for (index, card) in (isOpen ? hand.sortedForHand() : hand).enumerated() {
                placements.append(CardPlacement(
                    card, at: CGPoint(x: left + CGFloat(index) * step, y: isOpen ? 0 : -height * 0.45), isFaceUp: isOpen))
            }
            badges.append(CGRect(x: middle - column / 2 + 2, y: (isOpen ? height : fanBottom) + 4, width: column - 4, height: Self.badgeHeight))
        }

        let tableTop = badges[1].maxY + 6, tableBottom = status.minY - 4
        news = CGRect(x: 0, y: tableBottom - Self.newsHeight, width: size.width, height: Self.newsHeight)
        let gap = width * 0.5
        let y = tableTop + max(0, (news.minY - tableTop - height - Self.labelHeight) / 2)
        stock = CGRect(origin: CGPoint(x: size.width / 2 - gap / 2 - width, y: y), size: metrics.size)
        pile = CGRect(origin: CGPoint(x: size.width / 2 + gap / 2, y: y), size: metrics.size)
        // As de cima já estão lá para voar até a mão quando alguém compra.
        for card in state.stock.suffix(8) { placements.append(CardPlacement(card, at: stock.origin, isFaceUp: false)) }
        for card in state.pile.suffix(2) { placements.append(CardPlacement(card, at: pile.origin)) }
        zones = [CardZone(.stock, frame: stock, label: "Monte"),
                 CardZone(.pile, frame: pile.insetBy(dx: -width * 0.4, dy: -20), isOutlined: false, label: "Mesa")]

        for row in 0..<rows {
            let line = cards[min(cards.count, row * perRow)..<min(cards.count, (row + 1) * perRow)]
            let step = min(width + 6, line.count > 1 ? (size.width - width) / CGFloat(line.count - 1) : 0)
            let left = (size.width - width - step * CGFloat(max(0, line.count - 1))) / 2
            let y = handTop + CGFloat(row) * height * Self.rowStep
            for (index, card) in line.enumerated() {
                let origin = CGPoint(x: left + CGFloat(index) * step, y: y)
                placements.append(CardPlacement(card, at: origin))
                let visible = CGRect(x: origin.x, y: y, width: index == line.count - 1 ? width : min(width, step),
                                     height: row == rows - 1 ? height : height * Self.rowStep)
                hand.append((card, CGRect(origin: origin, size: metrics.size), visible))
            }
        }
    }
}
