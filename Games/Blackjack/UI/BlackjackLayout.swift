import BlackjackRules
import CardCore
import CardUI
import SwiftUI

/// Geometria da mesa: a banca em cima, os outros no meio, na ordem em que jogam, e as suas mãos embaixo.
struct BlackjackLayout {
    /// Onde está uma mão.
    struct Spot {
        let seat: Int
        let index: Int
        let frame: CGRect
        /// A largura livre em volta dela.
        let room: CGFloat
    }

    private(set) var metrics = CardMetrics(width: 40)
    private(set) var placements: [CardPlacement] = []
    private(set) var spots: [Spot] = []
    private(set) var dealer = CGRect.zero
    private(set) var shoe = CGRect.zero
    private(set) var badges: [CGRect] = []
    private(set) var status = CGRect.zero
    private(set) var controls = CGRect.zero

    static let badgeHeight: CGFloat = 38
    /// A etiqueta do total, abaixo das cartas.
    static let tagHeight: CGFloat = 19, tagGap: CGFloat = 6
    private static let tagSpace = tagHeight + tagGap
    private static let statusHeight: CGFloat = 20, controlsHeight: CGFloat = 32
    /// Quanto cada metade de um par desce em relação à anterior, na mão dos outros.
    private static let splitStep: CGFloat = 0.3
    /// Quanto de cada carta fica à vista sob a seguinte.
    private static let cardStep: CGFloat = 0.56

    init(state: BlackjackRules.State, size: CGSize) {
        let others = state.seatCount - 1
        let column = size.width / CGFloat(max(1, others))
        let rows = CGFloat((1..<max(2, state.seatCount)).map { others > 0 ? max(1, state.players[$0].hands.count) : 1 }.max()!)
        let fixed = Self.badgeHeight * (others > 0 ? 2 : 1) + Self.statusHeight + Self.controlsHeight + 3 * Self.tagSpace + 28
        let heights = others > 0 ? 3 + (max(2, rows) - 1) * Self.splitStep : 2.2
        metrics = CardMetrics(width: max(36, min(200, (size.height - fixed) / (heights * 1.4), others > 0 ? column / 1.75 : 200)))
        let (width, height) = (metrics.width, metrics.height)

        controls = CGRect(x: 0, y: size.height - Self.controlsHeight, width: size.width, height: Self.controlsHeight)
        status = CGRect(x: 0, y: controls.minY - Self.statusHeight - 6, width: size.width, height: Self.statusHeight)

        // A banca e o sapato, de onde saem as cartas.
        shoe = CGRect(origin: CGPoint(x: size.width - width, y: 0), size: metrics.size)
        for card in state.shoe.suffix(16) { placements.append(CardPlacement(card, at: shoe.origin, isFaceUp: false)) }
        let room = size.width - 2 * (width + 16)
        dealer = place(state.dealer, middle: size.width / 2, y: 0, room: room) { index in !(state.isHoleHidden && index == 1) }

        badges = [.zero]
        let othersTop = height + Self.tagSpace + 8
        for seat in 1..<max(1, state.seatCount) {
            let hands = state.players[seat].hands, middle = column * (CGFloat(seat) - 0.5)
            for (index, hand) in hands.enumerated() {
                let frame = place(hand.cards, middle: middle, y: othersTop + CGFloat(index) * height * Self.splitStep, room: column - 8)
                spots.append(Spot(seat: seat, index: index, frame: frame, room: column - 4))
            }
            badges.append(CGRect(x: middle - column / 2 + 2, y: othersTop + height * (1 + (max(2, rows) - 1) * Self.splitStep) + Self.tagSpace + 4,
                                 width: column - 4, height: Self.badgeHeight))
        }

        // As suas mãos lado a lado, quantas forem, com o seu nome junto delas. Uma mão só cresce para a direita, e assim
        // nem o nome nem as cartas que já estão na mesa mudam de lugar a cada carta pedida.
        let handsY = status.minY - Self.tagSpace - 4 - height
        let hands = state.players[0].hands, badgeY = handsY + (height - Self.badgeHeight) / 2
        if hands.count > 1 {
            let count = CGFloat(hands.count), share = min((size.width - 122) / count, width * 3.2)
            let left = (size.width - 122 - share * count) / 2
            badges[0] = CGRect(x: left, y: badgeY, width: 118, height: Self.badgeHeight)
            for (index, hand) in hands.enumerated() {
                let frame = place(hand.cards, middle: left + 122 + share * (CGFloat(index) + 0.5), y: handsY, room: share - 8)
                spots.append(Spot(seat: 0, index: index, frame: frame, room: share - 4))
            }
        } else {
            let left = (size.width - width * (1 + Self.cardStep)) / 2, room = size.width - left
            badges[0] = CGRect(x: 0, y: badgeY, width: left - 12, height: Self.badgeHeight)
            if let hand = hands.first {
                let total = min(room, width * (1 + Self.cardStep * CGFloat(hand.cards.count - 1)))
                let frame = place(hand.cards, middle: left + total / 2, y: handsY, room: room)
                spots.append(Spot(seat: 0, index: 0, frame: frame, room: 200))
            }
        }
    }

    private mutating func place(
        _ cards: [Card], middle: CGFloat, y: CGFloat, room: CGFloat, isFaceUp: (Int) -> Bool = { _ in true }
    ) -> CGRect {
        let gaps = CGFloat(max(0, cards.count - 1))
        let step = min(metrics.width * Self.cardStep, max(0, room - metrics.width) / max(1, gaps))
        let total = metrics.width + step * gaps, left = middle - total / 2
        for (index, card) in cards.enumerated() {
            placements.append(CardPlacement(card, at: CGPoint(x: left + CGFloat(index) * step, y: y), isFaceUp: isFaceUp(index)))
        }
        return CGRect(x: left, y: y, width: total, height: metrics.height)
    }
}
