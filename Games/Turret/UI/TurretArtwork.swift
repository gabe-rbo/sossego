import SuiteUI
import SwiftUI
import TurretRules

/// Um pedaço de muralha com uma pedra descendo.
struct TurretArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.felt))
            let unit = floor(min(size.width / 9, size.height / 6))
            let drawing = TurretDrawing(width: 7, unit: unit)
            context.translateBy(x: (size.width - unit * 9) / 2, y: size.height - unit * CGFloat(TurretState.height) - unit * 0.4)
            var cells: [(column: Int, row: Int, cell: TurretCell)] = []
            let floor = TurretState.height - 1
            // Cada par: coluna inicial e largura de uma pedra na fiada.
            for (row, stones) in [(floor, [(0, 2), (2, 3), (5, 2)]), (floor - 1, [(0, 1), (1, 2), (5, 2)])] {
                for (index, stone) in stones.enumerated() {
                    for offset in 0..<stone.1 {
                        var links: TurretCell.Links = []
                        if offset > 0 { links.insert(.left) }
                        if offset < stone.1 - 1 { links.insert(.right) }
                        cells.append((stone.0 + offset, row, TurretCell(stone: index * 2 + row, links: links)))
                    }
                }
            }
            drawing.draw(cells, &context)
            drawing.draw(TurretDrawing.cells(of: TurretStone(shape: .corner, x: 3, y: floor - 4), number: 1, width: 7),
                         &context)
        }
        .clipped()
    }
}
