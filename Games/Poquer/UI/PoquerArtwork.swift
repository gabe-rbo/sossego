import CardCore
import CardUI
import SuiteUI
import SwiftUI

/// As cinco cartas de um royal flush.
struct PoquerArtwork: View {
    var body: some View {
        GeometryReader { proxy in
            let metrics = CardMetrics(width: min(proxy.size.width * 0.24, proxy.size.height * 0.42))
            ZStack {
                Theme.felt
                ForEach(Array([Rank.ten, .jack, .queen, .king, .ace].enumerated()), id: \.offset) { index, rank in
                    let place = Double(index) - 2
                    CardView(Card(rank, .spades), isFaceUp: true, metrics: metrics)
                        .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                        .rotationEffect(.degrees(place * 9))
                        .offset(x: metrics.width * 0.5 * place, y: metrics.height * 0.05 * place * place)
                }
            }
        }
    }
}
