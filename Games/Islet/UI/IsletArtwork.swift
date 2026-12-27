import IsletRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Um canto de ilha com algumas obras.
struct IsletArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(IsletDrawing.color(.sea)))
            let unit = min(size.width / 6, size.height / 4)
            let origin = CGPoint(x: size.width / 2 - unit * 2.5, y: size.height / 2 - unit * 1.5)
            let drawing = IsletDrawing(unit: unit)
            func cell(_ column: Int, _ row: Int) -> CGRect {
                CGRect(x: origin.x + unit * CGFloat(column), y: origin.y + unit * CGFloat(row),
                       width: unit, height: unit)
            }
            var sand = Path(), grass = Path()
            for row in 0..<3 {
                for column in 0..<5 {
                    let isEdge = row == 2 || column == 4
                    let shape = cell(column, row).insetBy(dx: -unit * 0.06, dy: -unit * 0.06)
                    if isEdge { sand.addRoundedRect(in: shape, cornerSize: CGSize(width: unit * 0.3, height: unit * 0.3)) }
                    else { grass.addRoundedRect(in: shape, cornerSize: CGSize(width: unit * 0.3, height: unit * 0.3)) }
                }
            }
            context.fill(sand, with: .color(IsletDrawing.color(.sand)))
            context.fill(grass, with: .color(IsletDrawing.color(.grass)))
            for (building, column, row) in [
                (Building.mill, 0, 0), (.farm, 1, 0), (.house, 2, 0), (.house, 3, 1), (.market, 2, 1),
                (.farm, 0, 1), (.fishery, 4, 2), (.house, 1, 1),
            ] {
                drawing.draw(building, in: cell(column, row), &context)
            }
        }
    }
}
