import GomokuRules
import SuiteCore
import SuiteUI
import SwiftUI

enum GomokuStyle {
    static let wood = Color(light: 0xDDB777, dark: 0x745A38)
    static let woodEdge = Color(light: 0xAF8A52, dark: 0x4F3D26)
    static let line = Color(light: 0x6B5128, dark: 0x2A1F10)
    static let onWood = Color(light: 0x4E3A19, dark: 0xF3E7D0)
    static let blackStone = Color(light: 0x17191C, dark: 0x0C0D0F)
    static let blackShine = Color(light: 0x5B6067, dark: 0x4E535A)
    static let whiteStone = Color(light: 0xE4E0D4, dark: 0xD2CDC0)
    static let whiteShine = Color(light: 0xFFFFFF, dark: 0xF6F3EA)
    static let whiteEdge = Color(light: 0x6E6A5E, dark: 0x2F2B23)
    /// Última pedra e linha vencedora: aparece nas duas cores.
    static let mark = Color(light: 0xD9482B, dark: 0xE8583A)
    /// Casas proibidas na abertura.
    static let blocked = Color(light: 0x8A3A22, dark: 0x1B120A)

    static func draw(_ context: inout GraphicsContext, _ color: GomokuColor, in rect: CGRect) {
        let isWhite = color == .white
        let side = rect.width
        let stone = rect.insetBy(dx: side * 0.05, dy: side * 0.05)
        let disc = Path(ellipseIn: stone)
        context.fill(disc.offsetBy(dx: side * 0.02, dy: side * 0.05), with: .color(.black.opacity(0.28)))
        context.fill(disc, with: .radialGradient(
            Gradient(colors: isWhite ? [whiteShine, whiteStone] : [blackShine, blackStone]),
            center: CGPoint(x: stone.minX + stone.width * 0.35, y: stone.minY + stone.height * 0.3),
            startRadius: 0, endRadius: stone.width * 0.62))
        context.stroke(disc, with: .color(isWhite ? whiteEdge : .black), lineWidth: max(0.75, side * 0.025))
    }

    static func column(_ column: Int) -> String { String(UnicodeScalar(UInt8(65 + column))) }
    static func name(_ point: GridPoint) -> String { "\(column(point.column))\(GomokuBoard.side - point.row)" }
}

struct GomokuStoneView: View {
    let color: GomokuColor

    var body: some View {
        Canvas { context, size in GomokuStyle.draw(&context, color, in: CGRect(origin: .zero, size: size)) }
    }
}

struct GomokuArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(GomokuStyle.wood))
            let cell = size.height / 5.4
            // Cruzamentos contados a partir do centro do cartão.
            func center(_ row: Int, _ column: Int) -> CGPoint {
                CGPoint(x: size.width / 2 + CGFloat(column) * cell, y: size.height / 2 + CGFloat(row) * cell)
            }
            let reach = Int((size.width / cell / 2).rounded(.up))
            var lines = Path()
            for index in -reach...reach {
                lines.move(to: CGPoint(x: center(0, index).x, y: 0))
                lines.addLine(to: CGPoint(x: center(0, index).x, y: size.height))
                lines.move(to: CGPoint(x: 0, y: center(index, 0).y))
                lines.addLine(to: CGPoint(x: size.width, y: center(index, 0).y))
            }
            context.stroke(lines, with: .color(GomokuStyle.line), lineWidth: 1.2)
            let stones: [(Int, Int, GomokuColor)] = [
                (2, -2, .black), (1, -1, .black), (0, 0, .black), (-1, 1, .black), (-2, 2, .black),
                (0, -1, .white), (0, 1, .white), (1, 0, .white), (-1, 0, .white), (1, 2, .black), (-1, -2, .white),
            ]
            for (row, column, color) in stones {
                let middle = center(row, column)
                GomokuStyle.draw(&context, color, in: CGRect(x: middle.x - cell / 2, y: middle.y - cell / 2,
                                                            width: cell, height: cell))
            }
            var line = Path()
            line.move(to: center(2, -2))
            line.addLine(to: center(-2, 2))
            context.stroke(line, with: .color(GomokuStyle.mark), style: StrokeStyle(lineWidth: cell * 0.12, lineCap: .round))
        }
    }
}
