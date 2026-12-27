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

    static let wood = hex(0xB98656)
    static let darkWood = hex(0x7A5232)
    static let paleWood = hex(0xDDB787)
    static let steel = hex(0xB9C2CA)
    static let darkSteel = hex(0x6E7982)
    static let clay = hex(0xC96F4A)
    static let darkClay = hex(0x9A4E32)
    static let soil = hex(0x5B4032)
    static let leaf = hex(0x5FA052)
    static let darkLeaf = hex(0x3E7A3F)
    static let paleLeaf = hex(0x9CCB6B)
    static let jack = hex(0xC9B64A)
    static let darkJack = hex(0x93832C)
    static let water = hex(0x6CC3EE)
    static let hose = hex(0x2F8F9E)
    static let ice = hex(0xD5F1FC)
    static let red = hex(0xD8493F)
    static let yellow = hex(0xF4C542)
    static let gold = hex(0xF2C14E)
    static let cream = hex(0xFAF4E6)
    static let dark = hex(0x2C2A33)
    static let spark = hex(0xFFF0A0)
}
