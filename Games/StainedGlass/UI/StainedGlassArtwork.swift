import StainedGlassRules
import SuiteUI
import SwiftUI

/// Um canto de vitral.
struct StainedGlassArtwork: View {
    private let colors = [0, 3, 2, 4, 1, 1, 1, 5, 3, 2, 5, 0]

    var body: some View {
        GeometryReader { proxy in
            let cell = floor(min(proxy.size.width / 4.6, proxy.size.height / 3.6))
            VStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<4, id: \.self) { column in
                            StainedGlassPane(color: colors[row * 4 + column], special: .plain, size: cell)
                        }
                    }
                }
            }
            .background(Theme.block, in: .rect(cornerRadius: cell * 0.2))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.felt)
    }
}
