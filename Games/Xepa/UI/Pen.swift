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

    func scaled(_ factor: Double) -> Pen { Pen(context: context, unit: unit * factor) }

    /// O mesmo desenho girado e deslocado.
    func turned(_ degrees: Double, at x: Double = 0, _ y: Double = 0) -> Pen {
        var local = context
        local.translateBy(x: x * unit, y: y * unit)
        local.rotate(by: .degrees(degrees))
        return Pen(context: local, unit: unit)
    }
}

/// Cores das figuras. Iguais no claro e no escuro: quem muda é o chão.
enum Ink {
    static func hex(_ value: UInt32) -> Color {
        Color(.sRGB, red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255,
              blue: Double(value & 0xFF) / 255)
    }

    static let dark = hex(0x2B2530)
    static let white = hex(0xFBF7EC)
    static let skin = [hex(0x8A5A3C), hex(0x5E3B28), hex(0xD9A77C), hex(0xB47A50)]
    static let red = hex(0xDE4B3B)
    static let darkRed = hex(0xA62F2B)
    static let leaf = hex(0x5DA34E)
    static let darkLeaf = hex(0x3B7440)
    static let paleLeaf = hex(0xA9D27A)
    static let wood = hex(0xB98656)
    static let darkWood = hex(0x7A5232)
    static let straw = hex(0xE9C46A)
    static let darkStraw = hex(0xB98F3B)
    static let coconut = hex(0x7B4E31)
    static let greenCoconut = hex(0x6DAE4F)
    static let purple = hex(0x6B3F7F)
    static let darkPurple = hex(0x47285A)
    static let yellow = hex(0xF6CB45)
    static let orange = hex(0xEE8A34)
    static let darkOrange = hex(0xB95E1E)
    static let jack = hex(0xB9AE48)
    static let darkJack = hex(0x80792B)
    static let steel = hex(0xB8C6CF)
    static let darkSteel = hex(0x6D7F8A)
    static let blue = hex(0x4C93C9)
    static let oil = hex(0xE8A92E)
}
