import CardCore
import CardUI
import PoquerRules
import SwiftUI

/// Geometria da mesa: os outros em cima, na ordem em que jogam, as cartas comuns no meio e as suas embaixo.
struct PoquerLayout {
    private(set) var metrics = CardMetrics(width: 40)
    private(set) var placements: [CardPlacement] = []
    /// As duas cartas de cada lugar.
    private(set) var hands: [CGRect] = []
    private(set) var badges: [CGRect] = []
    /// Os cinco lugares das cartas comuns.
    private(set) var board: [CGRect] = []
    private(set) var pot = CGRect.zero
    private(set) var status = CGRect.zero
    private(set) var controls = CGRect.zero

    static let badgeHeight: CGFloat = 38
    private static let statusHeight: CGFloat = 20, controlsHeight: CGFloat = 62, potHeight: CGFloat = 24

    init(state: PoquerRules.State, size: CGSize) {
        let others = state.seatCount - 1, column = size.width / CGFloat(others)
        let fixed = Self.badgeHeight + Self.statusHeight + Self.controlsHeight + Self.potHeight + 66
        metrics = CardMetrics(width: max(34, min(108, (size.height - fixed) / (3 * 1.4), size.width / 5.6, column / 1.62)))
        let (width, height) = (metrics.width, metrics.height)

        controls = CGRect(x: 0, y: size.height - Self.controlsHeight, width: size.width, height: Self.controlsHeight)
        status = CGRect(x: 0, y: controls.minY - Self.statusHeight - 6, width: size.width, height: Self.statusHeight)
        let handY = status.minY - 14 - height

        hands = [CGRect(x: size.width / 2 - width * 1.04, y: handY, width: width * 2.08, height: height)]
        badges = [CGRect(x: 0, y: handY + (height - Self.badgeHeight) / 2, width: max(90, hands[0].minX - 8), height: Self.badgeHeight)]
        for seat in 1..<state.seatCount {
            let middle = column * (CGFloat(seat) - 0.5)
            hands.append(CGRect(x: middle - width * 0.75, y: 0, width: width * 1.5, height: height))
            badges.append(CGRect(x: middle - column / 2 + 2, y: height + 14, width: column - 4, height: Self.badgeHeight))
        }

        // O meio, entre os outros e você.
        let top = height + 14 + Self.badgeHeight, gap = max(0, handY - top - height - Self.potHeight)
        pot = CGRect(x: 0, y: top + gap * 0.35, width: size.width, height: Self.potHeight)
        let step = min(width * 1.08, (size.width - width) / 4), left = (size.width - width - 4 * step) / 2
        board = (0..<5).map { CGRect(x: left + CGFloat($0) * step, y: pot.maxY + gap * 0.2, width: width, height: height) }

        for (index, card) in state.board.enumerated() { placements.append(CardPlacement(card, at: board[index].origin, isFaceUp: true)) }
        for seat in 0..<state.seatCount {
            let player = state.players[seat]
            // Quem desistiu devolve as cartas; as suas continuam à vista, apagadas.
            if player.hasFolded, seat != 0 { continue }
            for (index, card) in player.cards.enumerated() {
                let x = hands[seat].minX + CGFloat(index) * (hands[seat].width - width)
                placements.append(CardPlacement(card, at: CGPoint(x: x, y: hands[seat].minY), isFaceUp: seat == 0 || player.isShown))
            }
        }
    }
}
