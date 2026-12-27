import CardCore
import CardUI
import CopasRules
import SuiteUI
import SwiftUI

/// A dama de espadas entre as copas.
struct CopasArtwork: View {
    private static let cards = [Card(.ace, .hearts), .queenOfSpades, Card(.two, .hearts)]

    var body: some View {
        GeometryReader { proxy in
            let metrics = CardMetrics(width: min(proxy.size.width * 0.27, proxy.size.height * 0.45))
            ZStack {
                Theme.felt
                ForEach([0, 2, 1], id: \.self) { index in
                    CardView(Self.cards[index], isFaceUp: true, metrics: metrics)
                        .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                        .rotationEffect(.degrees(Double(index - 1) * 12))
                        .offset(x: CGFloat(index - 1) * metrics.width * 0.8, y: index == 1 ? -metrics.height * 0.06 : metrics.height * 0.06)
                }
            }
        }
    }
}
