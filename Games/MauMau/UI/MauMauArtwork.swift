import CardCore
import CardUI
import SuiteUI
import SwiftUI

/// Um valete no alto da pilha.
struct MauMauArtwork: View {
    private static let cards = [Card(.seven, .hearts), Card(.seven, .clubs), Card(.jack, .diamonds)]

    var body: some View {
        GeometryReader { proxy in
            let metrics = CardMetrics(width: min(proxy.size.width * 0.29, proxy.size.height * 0.48))
            ZStack {
                Theme.felt
                ForEach(0..<3, id: \.self) { index in
                    CardView(Self.cards[index], isFaceUp: true, metrics: metrics)
                        .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                        .rotationEffect(.degrees([-16, -3, 11][index]))
                        .offset(x: CGFloat(index - 1) * metrics.width * 0.42, y: CGFloat(index - 1) * metrics.height * 0.05)
                }
            }
        }
    }
}
