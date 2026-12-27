import CardCore
import CardUI
import SuiteUI
import SwiftUI

/// Uma sequência e uma trinca.
struct CachetaArtwork: View {
    private static let run = [Card(.seven, .hearts), Card(.eight, .hearts), Card(.nine, .hearts)]
    private static let set = [Card(.king, .clubs), Card(.king, .diamonds), Card(.king, .spades)]

    var body: some View {
        GeometryReader { proxy in
            let metrics = CardMetrics(width: min(proxy.size.width * 0.21, proxy.size.height * 0.29))
            ZStack {
                Theme.felt
                VStack(spacing: metrics.height * 0.1) {
                    fan(Self.run, metrics).offset(x: -metrics.width * 0.75)
                    fan(Self.set, metrics).offset(x: metrics.width * 0.75)
                }
            }
        }
    }

    private func fan(_ cards: [Card], _ metrics: CardMetrics) -> some View {
        HStack(spacing: -metrics.width * 0.5) {
            ForEach(cards) { card in
                CardView(card, isFaceUp: true, metrics: metrics).shadow(color: .black.opacity(0.2), radius: 2, y: 1)
            }
        }
    }
}
