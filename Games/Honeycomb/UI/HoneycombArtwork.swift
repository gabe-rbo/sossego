import HoneycombRules
import SuiteUI
import SwiftUI

/// Um pedaço de paisagem.
struct HoneycombArtwork: View {
    private static let tiles: [(HexCell, HexTile)] = [
        (HexCell(0, 0), HexTile(sides: [.village, .village, .forest, .forest, .meadow, .meadow])),
        (HexCell(1, 0), HexTile(sides: [.field, .field, .field, .village, .lake, .lake])),
        (HexCell(-1, 0), HexTile(sides: [.meadow, .forest, .forest, .forest, .forest, .forest])),
        (HexCell(0, -1), HexTile(sides: [.field, .field, .forest, .forest, .forest, .forest])),
        (HexCell(1, -1), HexTile(sides: [.field, .field, .field, .field, .field, .field])),
        (HexCell(-1, 1), HexTile(sides: [.meadow, .meadow, .lake, .lake, .lake, .meadow])),
        (HexCell(0, 1), HexTile(sides: [.lake, .lake, .meadow, .meadow, .lake, .lake])),
    ]

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.felt))
            let radius = min(size.width / 6, size.height / 5.4)
            let layout = HexLayout(radius: radius, origin: CGPoint(x: size.width / 2, y: size.height / 2))
            HoneycombDrawing.draw(Self.tiles, in: layout, &context)
        }
    }
}
