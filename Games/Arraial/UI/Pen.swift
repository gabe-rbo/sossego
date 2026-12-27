import SwiftUI

/// Desenha em casas, com a origem nos pés da figura e `y` para baixo.
struct Pen {
    var context: GraphicsContext
    let unit: CGFloat

    func rect(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect {
        CGRect(x: (x - width / 2) * unit, y: (y - height / 2) * unit, width: width * unit, height: height * unit)
    }

    func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * unit, y: y * unit) }

    /// Elipse com centro em `x`, `y`.
    func oval(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ color: Color) {
        context.fill(Path(ellipseIn: rect(x, y, width, height)), with: .color(color))
    }

    /// Retângulo com centro em `x`, `y`.
    func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ color: Color, round: Double = 0.05) {
        context.fill(Path(roundedRect: rect(x, y, width, height), cornerRadius: round * unit), with: .color(color))
    }

    func shape(_ points: [(Double, Double)], _ color: Color) {
        var path = Path()
        path.addLines(points.map { point($0.0, $0.1) })
        path.closeSubpath()
        context.fill(path, with: .color(color))
    }

    func line(_ points: [(Double, Double)], _ width: Double, _ color: Color) {
        var path = Path()
        path.addLines(points.map { point($0.0, $0.1) })
        context.stroke(path, with: .color(color),
                       style: StrokeStyle(lineWidth: width * unit, lineCap: .round, lineJoin: .round))
    }

    /// Curva por um ponto de controle.
    func curve(_ from: (Double, Double), _ control: (Double, Double), _ to: (Double, Double), _ width: Double,
               _ color: Color) {
        var path = Path()
        path.move(to: point(from.0, from.1))
        path.addQuadCurve(to: point(to.0, to.1), control: point(control.0, control.1))
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width * unit, lineCap: .round))
    }

    func glow(_ x: Double, _ y: Double, _ radius: Double, _ color: Color) {
        context.fill(
            Path(ellipseIn: rect(x, y, radius * 2, radius * 2)),
            with: .radialGradient(Gradient(colors: [color, color.opacity(0)]), center: point(x, y),
                                  startRadius: 0, endRadius: radius * unit))
    }

    func shadow(_ width: Double) { oval(0, 0, width, width * 0.38, .black.opacity(0.22)) }
}

/// Cores das figuras. Iguais no claro e no escuro: quem muda é o chão.
enum Ink {
    static func hex(_ value: UInt32) -> Color {
        Color(.sRGB, red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255,
              blue: Double(value & 0xFF) / 255)
    }

    static let wood = hex(0x9A6B3F)
    static let darkWood = hex(0x6E4A2B)
    static let paleWood = hex(0xC99B66)
    static let straw = hex(0xE3BE6B)
    static let darkStraw = hex(0xBF9643)
    static let lime = hex(0xF4EEDF)
    static let limeShade = hex(0xDCD2BC)
    static let tile = hex(0xC75B3C)
    static let darkTile = hex(0x9C4129)
    static let stone = hex(0x9AA0A6)
    static let darkStone = hex(0x6B7178)
    static let iron = hex(0x3C434B)
    static let blue = hex(0x3F74B5)
    static let skin = hex(0x9B6239)
    static let paleSkin = hex(0xC58A5C)
    static let dark = hex(0x2A2430)
    static let gold = hex(0xF2C14E)
    static let red = hex(0xC8413A)
    static let green = hex(0x4E8F4B)
    static let purple = hex(0x7A5AA8)
    static let fire = hex(0xF58B32)
    static let ember = hex(0xE4502B)
    static let spark = hex(0xFFE08A)
}
