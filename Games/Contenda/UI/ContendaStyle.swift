import ContendaRules
import SuiteUI
import SwiftUI

/// Cores e desenhos da mesa.
enum ContendaStyle {
    static let backdrop = Color(light: 0xE6E3D8, dark: 0x1B1D20)
    static let panel = Color(light: 0xFAF8F1, dark: 0x282B30)
    static let sea = Color(light: 0xBCD6DB, dark: 0x1D3038)
    static let wave = Color(light: 0xA6C6CD, dark: 0x274049)
    static let shore = Color(light: 0xD6E7E8, dark: 0x2B444E)
    static let route = Color(light: 0x5C7F88, dark: 0x7FA3AD)
    static let ink = Color(light: 0x2C2A24, dark: 0xF0EDE4)
    static let border = Color(light: 0x2C2A24, dark: 0x0B0C0E)
    /// Terra sem dono.
    static let nobody = Color(light: 0xE9E1CC, dark: 0x6B675C)

    /// A terra de cada lugar: clara, para o número da tropa aparecer.
    static let lands = [
        Color(light: 0x9DBDE6, dark: 0x3C639B), Color(light: 0xE8A58F, dark: 0x9A4633), Color(light: 0xA3CF9D, dark: 0x3F7A48),
        Color(light: 0xF0D27C, dark: 0x94782A), Color(light: 0xC9A9DE, dark: 0x71508C), Color(light: 0xB4B4B0, dark: 0x54575B),
    ]
    /// A peça de cada lugar. A forma repete a informação da cor.
    static let pieces = [
        Color(light: 0x20549B, dark: 0x1E4C8E), Color(light: 0xA8371F, dark: 0x8F2D18), Color(light: 0x2A6B36, dark: 0x215A2C),
        Color(light: 0x7D5F00, dark: 0x6B5200), Color(light: 0x693A8C, dark: 0x5A3079), Color(light: 0x3B3E42, dark: 0x2A2C30),
    ]

    static func land(_ owner: Int8) -> Color { owner < 0 ? nobody : lands[Int(owner)] }
    static func piece(_ owner: Int) -> Color { owner < 0 ? Color(light: 0x8A8069, dark: 0x3F3C35) : pieces[owner] }

    /// Círculo, quadrado, losango, hexágono, escudo e casa. Terra sem dono usa o círculo menor.
    static func token(_ owner: Int, _ center: CGPoint, _ radius: CGFloat) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: center.x + x * radius, y: center.y + y * radius) }
        func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
            var path = Path()
            path.addLines(points.map { at($0.0, $0.1) })
            path.closeSubpath()
            return path
        }
        switch owner {
        case 1: return Path(roundedRect: CGRect(x: center.x - radius * 0.9, y: center.y - radius * 0.9, width: radius * 1.8, height: radius * 1.8), cornerRadius: radius * 0.22)
        case 2: return polygon([(0, -1.25), (1.25, 0), (0, 1.25), (-1.25, 0)])
        case 3: return polygon([(-0.55, -0.98), (0.55, -0.98), (1.12, 0), (0.55, 0.98), (-0.55, 0.98), (-1.12, 0)])
        case 4:
            var path = Path()
            path.move(to: at(-0.95, -0.95))
            path.addLine(to: at(0.95, -0.95))
            path.addLine(to: at(0.95, 0.15))
            path.addQuadCurve(to: at(0, 1.2), control: at(0.9, 0.85))
            path.addQuadCurve(to: at(-0.95, 0.15), control: at(-0.9, 0.85))
            path.closeSubpath()
            return path
        case 5: return polygon([(0, -1.2), (1, -0.35), (1, 0.95), (-1, 0.95), (-1, -0.35)])
        default:
            let radius = owner < 0 ? radius * 0.9 : radius
            return Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
        }
    }

    static func drawToken(_ context: GraphicsContext, owner: Int, troops: Int, center: CGPoint, radius: CGFloat) {
        let shape = token(owner, center, radius)
        context.fill(shape, with: .color(piece(owner)))
        context.stroke(shape, with: .color(.white.opacity(0.85)), lineWidth: max(1, radius * 0.1))
        let digits = String(troops).count
        context.draw(Text("\(troops)").font(.system(size: radius * (digits > 2 ? 0.92 : digits > 1 ? 1 : 1.2), weight: .bold, design: .rounded)).foregroundStyle(.white),
                     at: CGPoint(x: center.x, y: center.y + (owner == 5 ? radius * 0.1 : 0)))
    }

    static func drawDie(_ context: GraphicsContext, _ value: Int, in rect: CGRect, color: Color, isLost: Bool) {
        var context = context
        if isLost { context.opacity = 0.38 }
        context.fill(Path(roundedRect: rect, cornerRadius: rect.width * 0.22), with: .color(color))
        context.stroke(Path(roundedRect: rect, cornerRadius: rect.width * 0.22), with: .color(.white.opacity(0.7)), lineWidth: 1)
        let pips: [(CGFloat, CGFloat)] = switch value {
        case 1: [(0, 0)]
        case 2: [(-1, -1), (1, 1)]
        case 3: [(-1, -1), (0, 0), (1, 1)]
        case 4: [(-1, -1), (1, -1), (-1, 1), (1, 1)]
        case 5: [(-1, -1), (1, -1), (0, 0), (-1, 1), (1, 1)]
        default: [(-1, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (1, 1)]
        }
        for (x, y) in pips {
            let size = rect.width * 0.19, center = CGPoint(x: rect.midX + x * rect.width * 0.26, y: rect.midY + y * rect.width * 0.26)
            context.fill(Path(ellipseIn: CGRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size)), with: .color(.white))
        }
    }
}

extension Figure {
    var symbol: String {
        switch self {
        case .sun: "sun.max.fill"
        case .moon: "moon.fill"
        case .star: "star.fill"
        }
    }

    var name: String {
        switch self {
        case .sun: "sol"
        case .moon: "lua"
        case .star: "estrela"
        }
    }
}
