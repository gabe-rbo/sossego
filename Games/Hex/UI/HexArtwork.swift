import HexRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Um trecho do tabuleiro em que os dois caminhos disputam o meio.
struct HexArtwork: View {
    /// `(linha, coluna)` a partir do centro do cartão.
    private static let red = [(-2, 1), (-1, 1), (0, 0), (1, 0), (2, -1)].map { GridPoint($0.0, $0.1) }
    private static let blue = [[(0, -3), (0, -2), (0, -1), (-1, 0)], [(1, 1), (1, 2), (0, 3)]]
        .map { $0.map { GridPoint($0.0, $0.1) } }

    var body: some View {
        Canvas { context, size in
            let geometry = HexGeometry(
                side: 1, radius: size.height / 7.5, origin: CGPoint(x: size.width / 2, y: size.height / 2))
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.backdrop))
            let columns = Int((size.width / geometry.radius).rounded(.up))
            for row in -4...4 {
                for column in -columns...columns {
                    HexStyle.drawCell(&context, geometry.hexagon(at: GridPoint(row, column)))
                }
            }
            for (color, path) in [(HexColor.red, Self.red)] + Self.blue.map({ (HexColor.blue, $0) }) {
                var line = Path()
                line.addLines(path.map(geometry.center(of:)))
                context.stroke(line, with: .color(HexStyle.color(color).opacity(0.55)), style: StrokeStyle(
                    lineWidth: geometry.radius * 0.35, lineCap: .round, lineJoin: .round))
                for point in path {
                    HexStyle.drawStone(&context, color, at: geometry.center(of: point), radius: geometry.radius)
                }
            }
        }
    }
}
