import CardCore
import CardUI
import SuiteUI
import SwiftUI

/// Um ás e um valete: blackjack.
struct BlackjackArtwork: View {
    var body: some View {
        GeometryReader { proxy in
            let metrics = CardMetrics(width: min(proxy.size.width * 0.3, proxy.size.height * 0.5))
            ZStack {
                Theme.felt
                card(Card(.ace, .spades), metrics).rotationEffect(.degrees(-9)).offset(x: -metrics.width * 0.34)
                card(Card(.jack, .hearts), metrics).rotationEffect(.degrees(8)).offset(x: metrics.width * 0.34)
            }
        }
    }

    private func card(_ card: Card, _ metrics: CardMetrics) -> some View {
        CardView(card, isFaceUp: true, metrics: metrics).shadow(color: .black.opacity(0.2), radius: 3, y: 1)
    }
}
