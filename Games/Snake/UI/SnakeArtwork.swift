import SuiteUI
import SwiftUI

/// Uma cobra indo atrás de uma fruta.
struct SnakeArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.felt))
            let unit = min(size.width / 9, size.height / 6)
            let origin = CGPoint(x: size.width / 2 - unit * 3.5, y: size.height / 2)
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: origin.x + x * unit, y: origin.y + y * unit)
            }
            var path = Path()
            path.move(to: at(0, 1.5))
            for point in [at(2, 1.5), at(2, -1), at(4.5, -1), at(4.5, 0.5)] { path.addLine(to: point) }
            context.stroke(path, with: .color(SnakeDrawing.body),
                           style: StrokeStyle(lineWidth: unit * 0.8, lineCap: .round, lineJoin: .round))
            for offset in [-0.2, 0.2] {
                let eye = at(4.5 + offset, 0.6)
                context.fill(Path(ellipseIn: CGRect(x: eye.x - unit * 0.1, y: eye.y - unit * 0.1,
                                                    width: unit * 0.2, height: unit * 0.2)),
                             with: .color(Theme.cell))
            }
            let fruit = at(7, 0.5)
            context.fill(Path(ellipseIn: CGRect(x: fruit.x - unit * 0.42, y: fruit.y - unit * 0.42,
                                                width: unit * 0.84, height: unit * 0.84)),
                         with: .color(SnakeDrawing.fruit))
        }
    }
}
