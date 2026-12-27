import SwiftUI
import XepaRules

/// Os bichados, de frente, com o centro do corpo na origem. Olham para a direita; o outro lado é espelhado.
enum MobArt {
    static func draw(_ kind: MobKind, step: Int, with pen: Pen) {
        let size = kind.stats.radius
        shadow(0, size * 0.98, size * 1.7, pen)
        feet(kind, step: step, size: size, pen)
        switch kind {
        case .onion:
            body([(0, -0.62), (0.16, -0.4), (0.42, -0.12), (0.4, 0.22), (0.2, 0.4), (-0.2, 0.4), (-0.4, 0.22), (-0.42, -0.12), (-0.16, -0.4)],
                 Ink.hex(0xC98BB4), Ink.hex(0x8E4F7C), pen)
            pen.curve((-0.16, -0.32), (-0.34, 0), (-0.18, 0.34), 0.03, Ink.hex(0xA0628E))
            pen.curve((0.18, -0.32), (0.38, 0), (0.2, 0.34), 0.03, Ink.hex(0xA0628E))
            pen.line([(0, -0.55), (-0.06, -0.72)], 0.05, Ink.paleLeaf)
            pen.line([(0, -0.55), (0.08, -0.74)], 0.05, Ink.leaf)
            face(0.06, 0.02, 0.13, pen)
        case .potato:
            pen.oval(0, 0, 0.98, 0.9, Ink.hex(0x7D5A33))
            pen.oval(-0.02, -0.03, 0.88, 0.8, Ink.hex(0xBE9358))
            for (x, y) in [(-0.3, -0.18), (-0.24, 0.2), (0.3, 0.24), (0.05, -0.3)] { pen.oval(x, y, 0.08, 0.05, Ink.hex(0x8A6538)) }
            pen.line([(-0.28, -0.32), (-0.36, -0.52)], 0.05, Ink.paleLeaf)
            face(0.1, -0.02, 0.14, pen)
        case .pepper:
            body([(-0.22, -0.2), (0.0, -0.28), (0.22, -0.2), (0.22, 0.06), (0.06, 0.3), (-0.16, 0.42), (-0.1, 0.22), (-0.24, 0.02)],
                 Ink.red, Ink.darkRed, pen)
            pen.line([(0, -0.26), (0.04, -0.42)], 0.06, Ink.darkLeaf)
            face(0.04, -0.04, 0.09, pen)
        case .banana:
            pen.curve((-0.24, -0.46), (0.56, -0.02), (-0.24, 0.42), 0.38, Ink.hex(0x8F6E1E))
            pen.curve((-0.22, -0.42), (0.52, -0.02), (-0.22, 0.38), 0.29, Ink.yellow)
            pen.oval(-0.12, -0.28, 0.1, 0.06, Ink.hex(0x6B4A1E))
            pen.oval(-0.02, 0.24, 0.14, 0.07, Ink.hex(0x6B4A1E))
            pen.oval(-0.28, -0.48, 0.12, 0.1, Ink.hex(0x4F3A18))
            face(0.1, -0.03, 0.1, pen)
        case .cabbage:
            pen.oval(0, 0, 1.3, 1.2, Ink.darkLeaf)
            pen.oval(-0.03, -0.03, 1.16, 1.06, Ink.hex(0x86BE62))
            pen.curve((-0.5, 0.1), (-0.3, -0.5), (0.1, -0.5), 0.05, Ink.paleLeaf)
            pen.curve((0.5, 0.16), (0.44, -0.4), (0.05, -0.36), 0.05, Ink.paleLeaf)
            pen.curve((-0.3, 0.44), (0, 0.3), (0.36, 0.42), 0.05, Ink.darkLeaf)
            pen.curve((-0.5, 0.2), (-0.2, 0.2), (-0.1, 0.46), 0.04, Ink.darkLeaf)
            face(0.08, -0.02, 0.16, pen)
        case .eggplant:
            body([(-0.2, -0.4), (0.2, -0.4), (0.38, 0.02), (0.36, 0.3), (0.14, 0.46), (-0.14, 0.46), (-0.36, 0.3), (-0.38, 0.02)],
                 Ink.purple, Ink.darkPurple, pen)
            pen.oval(-0.2, 0.02, 0.08, 0.3, Ink.hex(0x9A6BB0))
            pen.shape([(-0.28, -0.32), (0, -0.52), (0.28, -0.32), (0.12, -0.26), (0, -0.36), (-0.12, -0.26)], Ink.leaf)
            pen.line([(0, -0.46), (0.04, -0.62)], 0.07, Ink.darkLeaf)
            face(0.08, 0.02, 0.13, pen)
        case .corn:
            pen.oval(0, -0.02, 0.62, 0.98, Ink.darkStraw)
            pen.oval(0, -0.04, 0.54, 0.88, Ink.yellow)
            for row in 0..<5 { for column in 0..<3 {
                pen.oval(-0.15 + Double(column) * 0.15, -0.34 + Double(row) * 0.15, 0.1, 0.1, Ink.hex(0xFFE07A))
            } }
            pen.shape([(-0.36, 0.42), (-0.44, -0.1), (-0.2, 0.2), (-0.02, 0.46)], Ink.leaf)
            pen.shape([(0.36, 0.42), (0.44, -0.1), (0.2, 0.2), (0.02, 0.46)], Ink.darkLeaf)
            face(0.05, -0.08, 0.12, pen)
        case .pumpkin:
            pen.oval(0, 0.04, 2.5, 2.1, Ink.darkOrange)
            for (x, width) in [(-0.74, 0.8), (0.74, 0.8), (-0.4, 0.9), (0.4, 0.9), (0, 0.9)] {
                pen.oval(x, 0.02, width, x == 0 ? 2.02 : 1.88 - abs(x) * 0.2, x == 0 ? Ink.hex(0xF79B45) : Ink.orange)
            }
            pen.line([(0, -0.9), (0.08, -1.2), (0.26, -1.26)], 0.2, Ink.darkLeaf)
            // Rosto recortado, como lanterna.
            pen.shape([(-0.5, -0.1), (-0.16, -0.1), (-0.3, -0.46)], Ink.dark)
            pen.shape([(0.3, -0.1), (0.64, -0.1), (0.46, -0.46)], Ink.dark)
            pen.shape([(-0.6, 0.2), (-0.3, 0.34), (-0.1, 0.24), (0.1, 0.36), (0.32, 0.24), (0.72, 0.2), (0.44, 0.62), (0.08, 0.7), (-0.3, 0.62)], Ink.dark)
            pen.oval(-0.32, -0.2, 0.1, 0.12, Ink.yellow)
            pen.oval(0.47, -0.2, 0.1, 0.12, Ink.yellow)
        case .jackfruit:
            pen.oval(0, 0, 2.9, 3.2, Ink.darkJack)
            pen.oval(-0.04, -0.05, 2.7, 3.0, Ink.jack)
            for row in 0..<9 { for column in 0..<9 {
                let x = -1.2 + Double(column) * 0.3 + (row.isMultiple(of: 2) ? 0.15 : 0), y = -1.3 + Double(row) * 0.32
                guard x * x / 1.5 + y * y / 1.9 < 1 else { continue }
                pen.shape([(x - 0.09, y + 0.07), (x, y - 0.1), (x + 0.09, y + 0.07)], Ink.darkJack)
            } }
            pen.line([(0, -1.5), (0.1, -1.85)], 0.24, Ink.darkWood)
            pen.shape([(0.1, -1.7), (0.6, -2.0), (0.7, -1.6)], Ink.leaf)
            // Coroa de feira.
            pen.shape([(-0.5, -1.36), (-0.6, -1.82), (-0.3, -1.6), (0, -1.9), (0.3, -1.6), (0.6, -1.82), (0.5, -1.36)], Ink.yellow)
            face(0.16, -0.1, 0.36, pen)
            pen.shape([(-0.4, 0.5), (0.8, 0.44), (0.66, 0.86), (0.2, 1.0), (-0.24, 0.86)], Ink.dark)
            for x in stride(from: -0.26, through: 0.6, by: 0.22) { pen.shape([(x, 0.5), (x + 0.16, 0.5), (x + 0.08, 0.68)], Ink.white) }
        }
    }

    /// Cor do que respinga quando cai.
    static func juice(_ kind: MobKind) -> Color {
        switch kind {
        case .onion: Ink.hex(0xD9A6C8)
        case .potato: Ink.hex(0xD8B47C)
        case .pepper: Ink.red
        case .banana, .corn: Ink.yellow
        case .cabbage: Ink.paleLeaf
        case .eggplant: Ink.hex(0x9A6BB0)
        case .pumpkin: Ink.orange
        case .jackfruit: Ink.jack
        }
    }

    private static func body(_ points: [(Double, Double)], _ color: Color, _ edge: Color, _ pen: Pen) {
        var path = Path()
        // Cantos arredondados: passa pelo meio de cada lado.
        func middle(_ a: (Double, Double), _ b: (Double, Double)) -> CGPoint { pen.point((a.0 + b.0) / 2, (a.1 + b.1) / 2) }
        path.move(to: middle(points[points.count - 1], points[0]))
        for index in points.indices {
            path.addQuadCurve(to: middle(points[index], points[(index + 1) % points.count]), control: pen.point(points[index].0, points[index].1))
        }
        path.closeSubpath()
        pen.context.fill(path, with: .color(color))
        pen.context.stroke(path, with: .color(edge), lineWidth: 0.05 * pen.unit)
    }

    private static func shadow(_ x: Double, _ y: Double, _ width: Double, _ pen: Pen) { pen.oval(x, y, width, width * 0.3, .black.opacity(0.2)) }

    private static func feet(_ kind: MobKind, step: Int, size: Double, _ pen: Pen) {
        let lift = step == 0 ? 0.0 : size * 0.16
        pen.oval(-size * 0.36, size * 0.92 - lift, size * 0.44, size * 0.26, Ink.dark)
        pen.oval(size * 0.36, size * 0.92 - (size * 0.16 - lift), size * 0.44, size * 0.26, Ink.dark)
    }

    /// Olhos zangados, com o meio do rosto em `x`, `y`.
    private static func face(_ x: Double, _ y: Double, _ size: Double, _ pen: Pen) {
        for side in [-1.0, 1.0] {
            pen.oval(x + side * size * 0.8, y, size * 1.1, size * 1.3, Ink.white)
            pen.oval(x + side * size * 0.8 + size * 0.16, y + size * 0.1, size * 0.5, size * 0.6, Ink.dark)
            pen.line([(x + side * size * 1.4, y - size * 0.95), (x + side * size * 0.3, y - size * 0.5)], size * 0.3, Ink.dark)
        }
        pen.curve((x - size * 0.7, y + size * 1.45), (x, y + size * 0.95), (x + size * 0.7, y + size * 1.45), size * 0.26, Ink.dark)
    }
}
