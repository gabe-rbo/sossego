import SwiftUI

/// Desenha em casas, com a origem no meio da figura e `y` para baixo.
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
    func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ color: Color, round: Double = 0) {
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

    /// O mesmo desenho deslocado, em casas, com outro tamanho e, se for o caso, espelhado.
    func moved(_ x: Double, _ y: Double, scale: Double = 1, isMirrored: Bool = false) -> Pen {
        var local = context
        local.translateBy(x: x * unit, y: y * unit)
        if isMirrored { local.scaleBy(x: -1, y: 1) }
        return Pen(context: local, unit: unit * scale)
    }
}

/// Cores das figuras. Iguais no claro e no escuro: são tinta, não interface.
enum Ink {
    static func hex(_ value: UInt32) -> Color {
        Color(.sRGB, red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255,
              blue: Double(value & 0xFF) / 255)
    }

    static let dark = hex(0x2A2632)
    static let white = hex(0xFBF7EC)
    static let bone = hex(0xEDE6D3)
    static let boneShade = hex(0xB9AF98)
    static let red = hex(0xD8483B)
    static let darkRed = hex(0x97302C)
    static let gold = hex(0xF2C14E)
    static let darkGold = hex(0xB5852B)
    static let steel = hex(0xC3CED6)
    static let darkSteel = hex(0x73828E)
    static let wood = hex(0xA9744A)
    static let darkWood = hex(0x6E482D)
    static let blue = hex(0x3F78B5)
    static let darkBlue = hex(0x294E7D)
    static let green = hex(0x5DA34E)
    static let darkGreen = hex(0x386C40)
    static let purple = hex(0x7A4E9E)
    static let darkPurple = hex(0x432B5E)
    static let ice = hex(0xA9DDF0)
    static let darkIce = hex(0x5BA0C4)
    static let orange = hex(0xEE8A34)
    static let stone = hex(0x9A958C)
    static let darkStone = hex(0x67625B)
    static let pink = hex(0xE79AAE)
    static let teal = hex(0x3E9C93)
    static let skin = hex(0xD9A77C)
    static let brown = hex(0x9A6643)
    static let paleSkin = hex(0xEFC9A4)
}
