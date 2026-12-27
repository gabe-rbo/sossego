import SuiteUI
import SwiftUI

/// Um pedaço de muro, a bola e a raquete.
struct BricksArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.felt))
            let unit = min(size.width / 8, size.height / 5.4)
            let origin = CGPoint(x: size.width / 2 - unit * 3, y: size.height / 2 - unit * 2.2)
            func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
                CGRect(x: origin.x + x * unit, y: origin.y + y * unit, width: width * unit, height: height * unit)
            }
            for row in 0..<3 {
                for column in 0..<6 where !(row == 2 && (column == 2 || column == 3)) {
                    let brick = rect(CGFloat(column), CGFloat(row) * 0.6, 1, 0.6).insetBy(dx: unit * 0.05, dy: unit * 0.05)
                    context.fill(Path(roundedRect: brick, cornerRadius: unit * 0.1),
                                 with: .color(BricksDrawing.tough[row]))
                }
            }
            context.fill(Path(ellipseIn: rect(3.2, 2.6, 0.45, 0.45)), with: .color(Theme.ink))
            context.fill(Path(roundedRect: rect(1.8, 3.9, 2.4, 0.4), cornerRadius: unit * 0.2),
                         with: .color(Theme.selection))
        }
    }
}
