import CardCore
import CardUI
import SuiteUI
import SwiftUI

/// Uma canastra estendida na mesa, com o maço do morto atrás.
struct BuracoArtwork: View {
    private static let run: [Card] = [Rank.three, .four, .five, .six, .seven, .eight, .nine]
        .map { Card($0, .hearts) }

    var body: some View {
        GeometryReader { proxy in
            let metrics = CardMetrics(width: proxy.size.width * 0.19)
            let step = metrics.width * 0.52
            let total = metrics.width + step * CGFloat(Self.run.count - 1)
            let left = (proxy.size.width - total) / 2
            let top = proxy.size.height * 0.46
            ZStack(alignment: .topLeading) {
                Theme.felt
                ForEach(0..<3, id: \.self) { index in
                    CardView(Card(.ace, .spades, deck: 1), isFaceUp: false, metrics: metrics)
                        .rotationEffect(.degrees(Double(index) * 9 - 9))
                        .offset(x: proxy.size.width / 2 - metrics.width / 2 + CGFloat(index - 1) * 5,
                                y: proxy.size.height * 0.06)
                }
                ForEach(Array(Self.run.enumerated()), id: \.element) { index, card in
                    CardView(card, isFaceUp: true, metrics: metrics)
                        .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                        .offset(x: left + CGFloat(index) * step, y: top)
                }
                Label("Limpa", systemImage: "checkmark")
                    .font(.system(size: metrics.width * 0.26, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.onBlock)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Theme.block, in: .capsule)
                    .frame(width: proxy.size.width)
                    .offset(y: top + metrics.height * 0.72)
            }
        }
    }
}
