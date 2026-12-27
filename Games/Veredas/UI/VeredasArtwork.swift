import SuiteCore
import SuiteUI
import SwiftUI
import VeredasRules

/// Uma paisagem pequena, com bordas que combinam.
struct VeredasArtwork: View {
    /// Tipo e giro de cada casa, tirados de uma partida.
    private static let tiles: [(point: GridPoint, kind: Int, rotation: Int)] = [
        (GridPoint(-1, -2), 1, 3), (GridPoint(-1, -1), 23, 1), (GridPoint(-1, 0), 24, 1), (GridPoint(-1, 1), 21, 1),
        (GridPoint(-1, 2), 29, 3), (GridPoint(0, -2), 15, 1), (GridPoint(0, -1), 18, 3), (GridPoint(0, 0), 18, 0),
        (GridPoint(0, 1), 20, 2), (GridPoint(0, 2), 27, 0), (GridPoint(1, -2), 10, 3), (GridPoint(1, -1), 5, 2),
        (GridPoint(1, 0), 12, 2), (GridPoint(1, 1), 17, 0), (GridPoint(1, 2), 19, 3),
    ]

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(VeredasStyle.backdrop))
            let side = max(size.height / 2.6, size.width / 4.6)
            func frame(_ point: GridPoint) -> CGRect {
                CGRect(x: size.width / 2 + (CGFloat(point.column) - 0.5) * side,
                       y: size.height / 2 + (CGFloat(point.row) - 0.5) * side, width: side, height: side)
            }
            for tile in Self.tiles { VeredasStyle.drawTile(context, tile.kind, rotation: tile.rotation, in: frame(tile.point)) }
            for (player, tile, segment) in [(0, 6, 1), (1, 7, 0), (0, 13, 0)] {
                let placed = Self.tiles[tile], frame = frame(placed.point)
                let spot = TileArt.all[placed.kind].spot(segment, rotation: placed.rotation)
                VeredasStyle.drawBanner(context, player: player, center: CGPoint(
                    x: frame.minX + spot.x * side, y: frame.minY + spot.y * side), height: side * 0.36)
            }
        }
    }
}
