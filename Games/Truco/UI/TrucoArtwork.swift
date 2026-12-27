import CardCore
import CardUI
import SuiteUI
import SwiftUI

/// As quatro manilhas do truco mineiro, com o zap na frente.
struct TrucoArtwork: View {
    private static let cards = [
        Card(.seven, .diamonds), Card(.ace, .spades), Card(.seven, .hearts), Card(.four, .clubs),
    ]

    var body: some View {
        GeometryReader { proxy in
            let metrics = CardMetrics(width: min(proxy.size.width * 0.25, proxy.size.height * 0.42))
            ZStack {
                Theme.felt
                ForEach(Array(Self.cards.enumerated()), id: \.element) { index, card in
                    CardView(card, isFaceUp: true, metrics: metrics)
                        .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                        .rotationEffect(.degrees(Double(index) * 14 - 21), anchor: .bottom)
                        .offset(x: (CGFloat(index) - 1.5) * metrics.width * 0.42)
                }
            }
        }
    }
}
