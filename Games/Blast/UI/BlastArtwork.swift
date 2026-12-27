import BlastRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Dois tatus, um caixote e um pote aceso.
struct BlastArtwork: View {
    var body: some View {
        Canvas { context, size in
            MainActor.assumeIsolated {
                let unit = min(size.width / 4.4, size.height / 2.8)
                let drawing = BlastDrawing(unit: unit)
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(BlastPalette.ground))
                context.translateBy(x: (size.width - unit * 4) / 2, y: (size.height - unit * 2) / 2)
                var tiles = [BlastTile](repeating: .floor, count: BlastRules.size.count)
                tiles[1] = .crate
                tiles[BlastRules.size.columns + 2] = .crate
                drawing.drawBlocks(tiles, Array(repeating: nil, count: tiles.count), &context)
                var first = BlastTatu(cell: 0)
                first.x = BlastRules.unit / 2
                first.y = BlastRules.unit * 3 / 2
                first.facing = .right
                drawing.drawTatu(0, first, isPerson: false, BlastInks(context), &context)
                var second = BlastTatu(cell: 0)
                second.x = BlastRules.unit * 7 / 2
                second.y = BlastRules.unit / 2
                drawing.drawTatu(1, second, isPerson: false, BlastInks(context), &context)
                var state = BlastRules.newGame(options: BlastOptions(), seed: 1)
                state.tatus = []
                state.bombs = [BlastBomb(owner: 0, cell: BlastRules.size.columns + 1, timer: 90)]
                drawing.drawMoving(state, &context)
            }
        }
        .accessibilityHidden(true)
    }
}
