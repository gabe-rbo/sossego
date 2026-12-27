import SuiteUI
import SwiftUI

/// As 36 figuras das peças, desenhadas em um quadrado. Cada uma se distingue pela forma; a cor só ajuda.
struct MahjongFace {
    let index: Int
    let rect: CGRect
    /// A cor da peça, para os recortes por dentro da figura.
    let paper: Color

    /// Tons escuros, para sobrar contraste na peça clara e na peça presa.
    private static let red = Color(light: 0xA52A1E, dark: 0x9E271C)
    private static let blue = Color(light: 0x14548A, dark: 0x125080)
    private static let green = Color(light: 0x1F6236, dark: 0x1D5C33)
    private static let orange = Color(light: 0x8F4800, dark: 0x8A4500)
    private static let purple = Color(light: 0x56358A, dark: 0x523284)
    private static let graphite = Color(light: 0x22282F, dark: 0x1D2228)
    private static let teal = Color(light: 0x095F66, dark: 0x085A61)
    private static let pink = Color(light: 0x951D5A, dark: 0x8E1B55)
    private static let brown = Color(light: 0x5F3912, dark: 0x5A3611)

    private static let colors: [Color] = [
        orange, purple, red, blue, orange, blue, red, teal, brown,
        green, green, pink, green, teal, red, red, pink, orange,
        blue, purple, red, orange, teal, brown, graphite, blue, brown,
        brown, graphite, purple, graphite, graphite, teal, pink, pink, orange,
    ]

    func draw(in context: inout GraphicsContext) {
        let color = Self.colors[index]
        switch index {
        case 0:  // sol
            disc(0.5, 0.5, 0.22, color, &context)
            for step in 0..<8 {
                let angle = Double(step) * .pi / 4
                line([(0.5 + cos(angle) * 0.32, 0.5 + sin(angle) * 0.32), (0.5 + cos(angle) * 0.46, 0.5 + sin(angle) * 0.46)],
                     0.1, color, &context)
            }
        case 1:  // lua
            var moon = Path()
            moon.move(to: at(0.68, 0.06))
            moon.addCurve(to: at(0.68, 0.94), control1: at(-0.02, 0.06), control2: at(-0.02, 0.94))
            moon.addCurve(to: at(0.68, 0.06), control1: at(0.36, 0.76), control2: at(0.36, 0.24))
            context.fill(moon, with: .color(color))
        case 2:  // estrela
            let points = (0..<10).map { step -> (Double, Double) in
                let angle = Double(step) * .pi / 5 - .pi / 2
                let radius = step % 2 == 0 ? 0.52 : 0.22
                return (0.5 + cos(angle) * radius, 0.54 + sin(angle) * radius)
            }
            polygon(points, color, &context)
        case 3:  // nuvem
            disc(0.28, 0.58, 0.2, color, &context)
            disc(0.52, 0.44, 0.26, color, &context)
            disc(0.75, 0.6, 0.18, color, &context)
            box(0.28, 0.56, 0.47, 0.22, 0.02, color, &context)
        case 4:  // raio
            polygon([(0.6, 0.02), (0.18, 0.56), (0.45, 0.56), (0.34, 0.98), (0.82, 0.4), (0.54, 0.4), (0.76, 0.02)], color, &context)
        case 5:  // gota
            var drop = Path()
            drop.move(to: at(0.5, 0.02))
            drop.addCurve(to: at(0.5, 0.98), control1: at(1.05, 0.56), control2: at(0.96, 0.98))
            drop.addCurve(to: at(0.5, 0.02), control1: at(0.04, 0.98), control2: at(-0.05, 0.56))
            context.fill(drop, with: .color(color))
        case 6:  // chama
            var flame = Path()
            flame.move(to: at(0.42, 0.01))
            flame.addCurve(to: at(0.72, 0.36), control1: at(0.5, 0.2), control2: at(0.62, 0.24))
            flame.addCurve(to: at(0.82, 0.22), control1: at(0.78, 0.34), control2: at(0.82, 0.3))
            flame.addCurve(to: at(0.5, 0.98), control1: at(1.02, 0.62), control2: at(0.9, 0.98))
            flame.addCurve(to: at(0.14, 0.64), control1: at(0.26, 0.98), control2: at(0.14, 0.82))
            flame.addCurve(to: at(0.42, 0.01), control1: at(0.14, 0.38), control2: at(0.46, 0.3))
            context.fill(flame, with: .color(color))
            var heart = Path()
            heart.move(to: at(0.52, 0.5))
            heart.addCurve(to: at(0.5, 0.88), control1: at(0.76, 0.72), control2: at(0.68, 0.88))
            heart.addCurve(to: at(0.52, 0.5), control1: at(0.3, 0.88), control2: at(0.3, 0.68))
            context.fill(heart, with: .color(paper))
        case 7:  // floco de neve
            for step in 0..<6 {
                let angle = Double(step) * .pi / 3 - .pi / 2
                func arm(_ radius: Double, _ turn: Double = 0) -> (Double, Double) {
                    (0.5 + cos(angle + turn) * radius, 0.5 + sin(angle + turn) * radius)
                }
                line([(0.5, 0.5), arm(0.48)], 0.09, color, &context)
                line([arm(0.42, 0.32), arm(0.27), arm(0.42, -0.32)], 0.07, color, &context)
            }
        case 8:  // montanha
            polygon([(0.0, 0.88), (0.38, 0.14), (0.76, 0.88)], color, &context)
            polygon([(0.42, 0.88), (0.72, 0.36), (1.0, 0.88)], color, &context)
            // A neve é um risco em zigue-zague, para o pico continuar com contorno.
            line([(0.23, 0.44), (0.31, 0.37), (0.38, 0.46), (0.45, 0.37), (0.53, 0.44)], 0.07, paper, &context)
        case 9:  // folha
            var leaf = Path()
            leaf.move(to: at(0.9, 0.08))
            leaf.addCurve(to: at(0.14, 0.84), control1: at(1.0, 0.68), control2: at(0.62, 1.04))
            leaf.addCurve(to: at(0.9, 0.08), control1: at(-0.06, 0.36), control2: at(0.34, -0.02))
            context.fill(leaf, with: .color(color))
            line([(0.04, 0.96), (0.14, 0.84)], 0.1, color, &context)
            line([(0.14, 0.84), (0.68, 0.3)], 0.07, paper, &context)
        case 10:  // trevo de quatro folhas
            for (dx, dy) in [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)] {
                var petal = Path()
                petal.move(to: at(0.5, 0.46))
                petal.addCurve(to: at(0.5 + 0.22 * dx, 0.46 + 0.44 * dy), control1: at(0.5 + 0.04 * dx, 0.46 + 0.22 * dy),
                               control2: at(0.5 + 0.04 * dx, 0.46 + 0.46 * dy))
                petal.addCurve(to: at(0.5 + 0.44 * dx, 0.46 + 0.22 * dy), control1: at(0.5 + 0.34 * dx, 0.46 + 0.42 * dy),
                               control2: at(0.5 + 0.42 * dx, 0.46 + 0.34 * dy))
                petal.addCurve(to: at(0.5, 0.46), control1: at(0.5 + 0.46 * dx, 0.46 + 0.04 * dy),
                               control2: at(0.5 + 0.22 * dx, 0.46 + 0.04 * dy))
                context.fill(petal, with: .color(color))
            }
            line([(0.5, 0.5), (0.54, 0.82), (0.68, 0.99)], 0.08, color, &context)
        case 11:  // flor
            for step in 0..<5 {
                let angle = Double(step) * 2 * .pi / 5 - .pi / 2
                disc(0.5 + cos(angle) * 0.29, 0.52 + sin(angle) * 0.29, 0.2, color, &context)
            }
            disc(0.5, 0.52, 0.2, paper, &context)
            disc(0.5, 0.52, 0.1, color, &context)
        case 12:  // pinheiro
            polygon([(0.5, 0.0), (0.74, 0.3), (0.26, 0.3)], color, &context)
            polygon([(0.5, 0.18), (0.83, 0.56), (0.17, 0.56)], color, &context)
            polygon([(0.5, 0.4), (0.94, 0.82), (0.06, 0.82)], color, &context)
            box(0.41, 0.8, 0.18, 0.2, 0.02, color, &context)
        case 13:  // cacto
            box(0.37, 0.02, 0.26, 0.92, 0.13, color, &context)
            line([(0.4, 0.62), (0.17, 0.62), (0.17, 0.32)], 0.17, color, &context)
            line([(0.6, 0.48), (0.84, 0.48), (0.84, 0.2)], 0.17, color, &context)
            box(0.12, 0.9, 0.76, 0.09, 0.03, color, &context)
        case 14:  // cogumelo
            var cap = Path()
            cap.move(to: at(0.02, 0.56))
            cap.addCurve(to: at(0.98, 0.56), control1: at(0.06, -0.14), control2: at(0.94, -0.14))
            cap.closeSubpath()
            context.fill(cap, with: .color(color))
            box(0.34, 0.54, 0.32, 0.44, 0.1, color, &context)
            line([(0.34, 0.57), (0.66, 0.57)], 0.04, paper, &context)
            for (x, y, r) in [(0.3, 0.32, 0.09), (0.56, 0.18, 0.08), (0.73, 0.4, 0.08)] { disc(x, y, r, paper, &context) }
        case 15:  // maçã
            var apple = Path()
            apple.move(to: at(0.5, 0.34))
            apple.addCurve(to: at(0.5, 0.94), control1: at(1.14, 0.06), control2: at(0.96, 1.12))
            apple.addCurve(to: at(0.5, 0.34), control1: at(0.04, 1.12), control2: at(-0.14, 0.06))
            context.fill(apple, with: .color(color))
            line([(0.5, 0.36), (0.54, 0.06)], 0.09, color, &context)
            var leaf = Path()
            leaf.move(to: at(0.56, 0.16))
            leaf.addQuadCurve(to: at(0.88, 0.06), control: at(0.66, -0.06))
            leaf.addQuadCurve(to: at(0.56, 0.16), control: at(0.8, 0.28))
            context.fill(leaf, with: .color(color))
        case 16:  // cerejas
            line([(0.27, 0.68), (0.36, 0.34), (0.66, 0.06), (0.64, 0.4), (0.72, 0.68)], 0.07, color, &context)
            disc(0.25, 0.74, 0.23, color, &context)
            disc(0.75, 0.74, 0.23, color, &context)
            disc(0.18, 0.67, 0.055, paper, &context)
            disc(0.68, 0.67, 0.055, paper, &context)
        case 17:  // cenoura
            var root = Path()
            root.move(to: at(0.08, 0.96))
            root.addQuadCurve(to: at(0.5, 0.26), control: at(0.2, 0.52))
            root.addQuadCurve(to: at(0.74, 0.5), control: at(0.78, 0.26))
            root.addQuadCurve(to: at(0.08, 0.96), control: at(0.5, 0.78))
            context.fill(root, with: .color(color))
            line([(0.62, 0.36), (0.6, 0.02)], 0.1, color, &context)
            line([(0.62, 0.36), (0.88, 0.1)], 0.1, color, &context)
            line([(0.62, 0.36), (0.98, 0.38)], 0.1, color, &context)
        case 18:  // peixe
            context.fill(Path(ellipseIn: rect(0.02, 0.22, 0.72, 0.56)), with: .color(color))
            polygon([(0.62, 0.5), (0.99, 0.18), (0.99, 0.82)], color, &context)
            disc(0.22, 0.42, 0.075, paper, &context)
        case 19:  // borboleta
            for side in [-1.0, 1.0] {
                context.fill(Path(ellipseIn: rect(0.5 + side * 0.27 - 0.22, 0.1, 0.44, 0.46)), with: .color(color))
                context.fill(Path(ellipseIn: rect(0.5 + side * 0.22 - 0.18, 0.52, 0.36, 0.36)), with: .color(color))
                disc(0.5 + side * 0.28, 0.32, 0.075, paper, &context)
                line([(0.5, 0.24), (0.5 + side * 0.14, 0.02)], 0.05, color, &context)
            }
            line([(0.5, 0.2), (0.5, 0.86)], 0.13, paper, &context)
            line([(0.5, 0.22), (0.5, 0.84)], 0.07, color, &context)
        case 20:  // coração
            var heart = Path()
            heart.move(to: at(0.5, 0.96))
            heart.addCurve(to: at(0.5, 0.26), control1: at(-0.28, 0.48), control2: at(0.18, -0.14))
            heart.addCurve(to: at(0.5, 0.96), control1: at(0.82, -0.14), control2: at(1.28, 0.48))
            context.fill(heart, with: .color(color))
        case 21:  // coroa
            polygon([(0.06, 0.72), (0.02, 0.22), (0.29, 0.46), (0.5, 0.1), (0.71, 0.46), (0.98, 0.22), (0.94, 0.72)], color, &context)
            box(0.06, 0.76, 0.88, 0.16, 0.04, color, &context)
            for (x, y) in [(0.03, 0.19), (0.5, 0.09), (0.97, 0.19)] { disc(x, y, 0.085, color, &context) }
        case 22:  // diamante
            polygon([(0.24, 0.1), (0.76, 0.1), (0.99, 0.38), (0.5, 0.96), (0.01, 0.38)], color, &context)
            line([(0.03, 0.38), (0.97, 0.38)], 0.05, paper, &context)
            line([(0.36, 0.12), (0.3, 0.38), (0.5, 0.92), (0.7, 0.38), (0.64, 0.12)], 0.05, paper, &context)
        case 23:  // sino
            var bell = Path()
            bell.move(to: at(0.04, 0.76))
            bell.addCurve(to: at(0.5, 0.1), control1: at(0.28, 0.6), control2: at(0.1, 0.1))
            bell.addCurve(to: at(0.96, 0.76), control1: at(0.9, 0.1), control2: at(0.72, 0.6))
            bell.closeSubpath()
            context.fill(bell, with: .color(color))
            disc(0.5, 0.1, 0.09, color, &context)
            disc(0.5, 0.86, 0.12, color, &context)
            line([(0.08, 0.76), (0.92, 0.76)], 0.05, paper, &context)
            line([(0.08, 0.8), (0.92, 0.8)], 0.04, color, &context)
        case 24:  // chave
            disc(0.27, 0.3, 0.27, color, &context)
            disc(0.27, 0.3, 0.11, paper, &context)
            line([(0.42, 0.45), (0.9, 0.93)], 0.14, color, &context)
            line([(0.66, 0.69), (0.83, 0.52)], 0.12, color, &context)
            line([(0.82, 0.85), (0.97, 0.7)], 0.12, color, &context)
        case 25:  // âncora
            ring(0.5, 0.13, 0.11, 0.08, color, &context)
            line([(0.5, 0.24), (0.5, 0.92)], 0.12, color, &context)
            line([(0.26, 0.38), (0.74, 0.38)], 0.11, color, &context)
            var arc = Path()
            arc.move(to: at(0.1, 0.62))
            arc.addCurve(to: at(0.9, 0.62), control1: at(0.14, 1.04), control2: at(0.86, 1.04))
            context.stroke(arc, with: .color(color), style: pen(0.12))
            polygon([(0.0, 0.68), (0.1, 0.48), (0.24, 0.66)], color, &context)
            polygon([(1.0, 0.68), (0.9, 0.48), (0.76, 0.66)], color, &context)
        case 26:  // barco
            polygon([(0.52, 0.02), (0.52, 0.62), (0.92, 0.62)], color, &context)
            polygon([(0.43, 0.18), (0.43, 0.62), (0.1, 0.62)], color, &context)
            polygon([(0.0, 0.69), (1.0, 0.69), (0.8, 0.94), (0.2, 0.94)], color, &context)
        case 27:  // casa
            polygon([(0.0, 0.48), (0.5, 0.04), (1.0, 0.48)], color, &context)
            box(0.14, 0.45, 0.72, 0.52, 0.02, color, &context)
            box(0.4, 0.64, 0.2, 0.33, 0.01, paper, &context)
            box(0.72, 0.1, 0.13, 0.26, 0.01, color, &context)
        case 28:  // xícara
            var cup = Path()
            cup.move(to: at(0.08, 0.42))
            cup.addLine(to: at(0.74, 0.42))
            cup.addCurve(to: at(0.08, 0.42), control1: at(0.74, 1.04), control2: at(0.08, 1.04))
            context.fill(cup, with: .color(color))
            ring(0.77, 0.58, 0.14, 0.09, color, &context)
            box(0.02, 0.9, 0.8, 0.09, 0.03, color, &context)
            for x in [0.28, 0.52] {
                var steam = Path()
                steam.move(to: at(x, 0.32))
                steam.addCurve(to: at(x + 0.04, 0.03), control1: at(x - 0.12, 0.22), control2: at(x + 0.16, 0.14))
                context.stroke(steam, with: .color(color), style: pen(0.075))
            }
        case 29:  // guarda-chuva
            var canopy = Path()
            canopy.move(to: at(0.01, 0.52))
            canopy.addCurve(to: at(0.99, 0.52), control1: at(0.04, -0.12), control2: at(0.96, -0.12))
            for step in stride(from: 3, through: 0, by: -1) {
                let x = 0.01 + 0.245 * Double(step)
                canopy.addQuadCurve(to: at(x, 0.52), control: at(x + 0.122, 0.34))
            }
            context.fill(canopy, with: .color(color))
            line([(0.5, 0.02), (0.5, 0.86)], 0.08, color, &context)
            var hook = Path()
            hook.move(to: at(0.5, 0.82))
            hook.addCurve(to: at(0.26, 0.82), control1: at(0.5, 1.02), control2: at(0.26, 1.02))
            context.stroke(hook, with: .color(color), style: pen(0.09))
        case 30:  // ampulheta
            polygon([(0.2, 0.12), (0.8, 0.12), (0.5, 0.52)], color, &context)
            polygon([(0.5, 0.48), (0.8, 0.88), (0.2, 0.88)], color, &context)
            box(0.1, 0.0, 0.8, 0.13, 0.04, color, &context)
            box(0.1, 0.87, 0.8, 0.13, 0.04, color, &context)
        case 31:  // nota musical
            context.fill(Path(ellipseIn: rect(0.04, 0.7, 0.34, 0.27)), with: .color(color))
            context.fill(Path(ellipseIn: rect(0.58, 0.6, 0.34, 0.27)), with: .color(color))
            line([(0.34, 0.82), (0.34, 0.2)], 0.09, color, &context)
            line([(0.88, 0.72), (0.88, 0.1)], 0.09, color, &context)
            polygon([(0.3, 0.14), (0.92, 0.02), (0.92, 0.24), (0.3, 0.36)], color, &context)
        case 32:  // espiral
            let points = (0...90).map { step -> (Double, Double) in
                let turn = Double(step) / 90
                let angle = turn * 4.6 * .pi
                let radius = 0.04 + 0.44 * turn
                return (0.5 + cos(angle) * radius, 0.5 + sin(angle) * radius)
            }
            line(points, 0.1, color, &context)
        case 33:  // pipa
            polygon([(0.56, 0.0), (0.92, 0.32), (0.44, 0.74), (0.2, 0.24)], color, &context)
            line([(0.56, 0.02), (0.44, 0.72)], 0.045, paper, &context)
            line([(0.22, 0.25), (0.9, 0.32)], 0.045, paper, &context)
            line([(0.44, 0.74), (0.3, 0.84), (0.34, 0.92), (0.14, 0.99)], 0.055, color, &context)
            polygon([(0.2, 0.76), (0.31, 0.84), (0.2, 0.89)], color, &context)
            polygon([(0.42, 0.98), (0.33, 0.91), (0.45, 0.87)], color, &context)
        case 34:  // rosca
            ring(0.5, 0.5, 0.33, 0.27, color, &context)
            for step in 0..<6 {
                let angle = Double(step) * .pi / 3 + 0.3
                disc(0.5 + cos(angle) * 0.33, 0.5 + sin(angle) * 0.33, 0.045, paper, &context)
            }
        default:  // lápis
            polygon([(0.62, 0.08), (0.92, 0.38), (0.38, 0.92), (0.08, 0.62)], color, &context)
            polygon([(0.08, 0.62), (0.38, 0.92), (0.0, 1.0)], color, &context)
            line([(0.1, 0.64), (0.36, 0.9)], 0.05, paper, &context)
            polygon([(0.72, -0.02), (1.02, 0.28), (0.95, 0.35), (0.65, 0.05)], color, &context)
        }
    }

    // MARK: Traços em coordenadas de 0 a 1

    private func at(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
    }

    private func rect(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect {
        CGRect(origin: at(x, y), size: CGSize(width: width * rect.width, height: height * rect.height))
    }

    private func pen(_ width: Double) -> StrokeStyle {
        StrokeStyle(lineWidth: width * rect.width, lineCap: .round, lineJoin: .round)
    }

    private func disc(_ x: Double, _ y: Double, _ radius: Double, _ color: Color, _ context: inout GraphicsContext) {
        context.fill(Path(ellipseIn: rect(x - radius, y - radius, 2 * radius, 2 * radius)), with: .color(color))
    }

    private func ring(_ x: Double, _ y: Double, _ radius: Double, _ width: Double, _ color: Color, _ context: inout GraphicsContext) {
        context.stroke(Path(ellipseIn: rect(x - radius, y - radius, 2 * radius, 2 * radius)), with: .color(color), style: pen(width))
    }

    private func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ corner: Double, _ color: Color,
                     _ context: inout GraphicsContext) {
        context.fill(Path(roundedRect: rect(x, y, width, height), cornerRadius: corner * rect.width), with: .color(color))
    }

    private func polygon(_ points: [(Double, Double)], _ color: Color, _ context: inout GraphicsContext) {
        var path = Path()
        path.addLines(points.map { at($0.0, $0.1) })
        path.closeSubpath()
        context.fill(path, with: .color(color))
    }

    private func line(_ points: [(Double, Double)], _ width: Double, _ color: Color, _ context: inout GraphicsContext) {
        var path = Path()
        path.addLines(points.map { at($0.0, $0.1) })
        context.stroke(path, with: .color(color), style: pen(width))
    }
}
