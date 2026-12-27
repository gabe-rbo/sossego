import SuiteUI
import SwiftUI

/// Um começo de jogo: a carroça de sena e duas peças encaixadas, sobre o pano.
struct DominoArtwork: View {
    var body: some View {
        GeometryReader { proxy in
            let short = min(proxy.size.width / 7.8, proxy.size.height / 4.6)
            ZStack {
                Theme.felt
                Group {
                    tile(4, 6, vertical: false, short: short).offset(x: -2.37 * short)
                    tile(6, 6, vertical: true, short: short).offset(x: -0.79 * short)
                    tile(6, 3, vertical: false, short: short).offset(x: 0.79 * short)
                    tile(3, 3, vertical: true, short: short).offset(x: 2.37 * short)
                }
                .offset(y: -0.6 * short)
                tile(5, 2, vertical: true, short: short)
                    .rotationEffect(.degrees(-62))
                    .offset(x: -1.2 * short, y: 1.25 * short)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityHidden(true)
    }

    private func tile(_ first: Int, _ second: Int, vertical: Bool, short: CGFloat) -> some View {
        DominoTileView(first: first, second: second, isVertical: vertical, short: short)
            .shadow(color: .black.opacity(0.22), radius: 2, y: 1)
    }
}
