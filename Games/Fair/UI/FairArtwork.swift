import CardCore
import CardUI
import SuiteUI
import SwiftUI

/// Três cartas sob uma fileira de bandeirinhas.
struct FairArtwork: View {
    var body: some View {
        GeometryReader { proxy in
            let width = min(proxy.size.width / 4.4, proxy.size.height / 2.1)
            ZStack {
                Theme.felt
                Canvas { context, size in
                    var string = Path()
                    string.move(to: CGPoint(x: 0, y: size.height * 0.1))
                    string.addQuadCurve(to: CGPoint(x: size.width, y: size.height * 0.1),
                                        control: CGPoint(x: size.width / 2, y: size.height * 0.26))
                    context.stroke(string, with: .color(Theme.ink.opacity(0.4)), lineWidth: 1)
                    let colors = [Theme.error, Theme.glow, Theme.selection, Theme.done]
                    for number in 0..<9 {
                        let t = (Double(number) + 0.5) / 9
                        let x = size.width * t
                        let y = size.height * (0.1 + 0.32 * t * (1 - t))
                        var flag = Path()
                        flag.addLines([CGPoint(x: x - size.width * 0.036, y: y),
                                       CGPoint(x: x + size.width * 0.036, y: y),
                                       CGPoint(x: x, y: y + size.height * 0.13)])
                        flag.closeSubpath()
                        context.fill(flag, with: .color(colors[number % 4]))
                    }
                }
                HStack(spacing: -width * 0.25) {
                    ForEach(Array([Card(.king, .hearts), Card(.ace, .spades), Card(.queen, .clubs)].enumerated()),
                            id: \.element) { number, card in
                        CardView(card, isFaceUp: true, metrics: CardMetrics(width: width))
                            .rotationEffect(.degrees(Double(number - 1) * 9))
                            .offset(y: number == 1 ? 0 : width * 0.12)
                            .shadow(radius: 2, y: 1)
                    }
                }
                .offset(y: proxy.size.height * 0.1)
            }
            .accessibilityHidden(true)
        }
    }
}
