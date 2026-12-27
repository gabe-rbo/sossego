import PantryRules
import SuiteUI
import SwiftUI

/// O camundongo entre um queijo e um gato.
struct PantryArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.felt))
            let unit = min(size.width / 5, size.height / 3)
            let drawing = PantryDrawing(unit: unit)
            let middle = CGPoint(x: size.width / 2, y: size.height / 2)
            for side in [-1.0, 1.0] {
                context.fill(
                    Path(roundedRect: CGRect(x: middle.x - unit * 2.2, y: middle.y + side * unit * 0.9 - unit * 0.18,
                                             width: unit * 4.4, height: unit * 0.36), cornerRadius: unit * 0.12),
                    with: .color(PantryDrawing.wood))
            }
            drawing.drawCat(kind: .mingau, at: CGPoint(x: middle.x - unit * 1.4, y: middle.y),
                            isScared: false, isNapping: false, &context)
            drawing.drawMouse(at: CGPoint(x: middle.x + unit * 0.2, y: middle.y), heading: .right, &context)
            for step in [1.0, 1.5] {
                context.fill(Path(ellipseIn: CGRect(x: middle.x + unit * step, y: middle.y - unit * 0.08,
                                                    width: unit * 0.16, height: unit * 0.16)),
                             with: .color(PantryDrawing.crumb))
            }
        }
    }
}
