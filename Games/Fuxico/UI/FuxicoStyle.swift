import SuiteUI
import SwiftUI

/// Um dos cinco panos. Cada um tem cor e estampa próprias.
struct FuxicoCloth {
    /// Depois de "fuxico" ou "fuxicos".
    let one: String
    let many: String
    let fill: Color
    let edge: Color
    let print: Color

    func counted(_ count: Int) -> String { "\(count) \(count == 1 ? one : many)" }

    static let all: [FuxicoCloth] = [
        FuxicoCloth(one: "vermelho liso", many: "vermelhos lisos", fill: Color(light: 0xC8432F, dark: 0xC9493A),
                    edge: Color(light: 0x7A2015, dark: 0xF3A395), print: Color(light: 0xE8705C, dark: 0xE8705C)),
        FuxicoCloth(one: "amarelo de bolinhas", many: "amarelos de bolinhas", fill: Color(light: 0xF0B429, dark: 0xD99E1C),
                    edge: Color(light: 0x8A5A00, dark: 0xFFE08A), print: Color(light: 0x6E3B0A, dark: 0x4A2805)),
        FuxicoCloth(one: "anil listrado", many: "anil listrados", fill: Color(light: 0x2C5C9E, dark: 0x3A6CB0),
                    edge: Color(light: 0x142F57, dark: 0xA9C8F5), print: Color(light: 0xE8F0FB, dark: 0xDCE8F8)),
        FuxicoCloth(one: "verde xadrez", many: "verdes xadrez", fill: Color(light: 0x5DA66B, dark: 0x4E925C),
                    edge: Color(light: 0x23502E, dark: 0xB5E3BD), print: Color(light: 0x1F5530, dark: 0x153D22)),
        FuxicoCloth(one: "roxo florido", many: "roxos floridos", fill: Color(light: 0x8B4A9C, dark: 0x8F52A0),
                    edge: Color(light: 0x4C2058, dark: 0xE0B2EC), print: Color(light: 0xFFF0C8, dark: 0xFFE9B5)),
    ]
}

/// Desenhos do jogo, em coordenadas de projeto.
enum FuxicoArt {
    static let cream = Color(light: 0xFBF3E2, dark: 0xEDE2C9)
    static let thread = Color(light: 0x6B5537, dark: 0x4C3B24)
    static let cloth = Color(light: 0xF6EDDD, dark: 0x302B26)
    static let stitch = Color(light: 0xAD8F66, dark: 0x7C6A52)
    static let straw = Color(light: 0xD9B77E, dark: 0x6E5632)
    static let strawDark = Color(light: 0x9A7440, dark: 0xC0A06A)

    static func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
    }

    /// Borda em gomos, como a do tecido franzido.
    private static func scallop(_ center: CGPoint, _ radius: CGFloat) -> Path {
        let bumps = 9
        func point(_ i: CGFloat, _ r: CGFloat) -> CGPoint {
            let angle = i * 2 * .pi / CGFloat(bumps) - .pi / 2
            return CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
        }
        var path = Path()
        path.move(to: point(0, radius * 0.9))
        for i in 0..<bumps {
            path.addQuadCurve(to: point(CGFloat(i + 1), radius * 0.9), control: point(CGFloat(i) + 0.5, radius * 1.13))
        }
        path.closeSubpath()
        return path
    }

    /// Um fuxico: pano estampado, franzido e um botão no miolo.
    static func rosette(_ context: inout GraphicsContext, color: Int, center: CGPoint, diameter: CGFloat,
                        opacity: CGFloat = 1) {
        let cloth = FuxicoCloth.all[color], r = diameter / 2
        var layer = context
        layer.opacity = opacity
        let outline = scallop(center, r)
        layer.fill(outline, with: .color(cloth.fill))
        var print = layer
        print.clip(to: outline)
        let step = diameter * 0.25
        switch color {
        case 1:
            var dots = Path()
            for row in -2...2 {
                for column in -2...2 {
                    let shift = row.isMultiple(of: 2) ? 0 : step / 2
                    dots.addPath(circle(CGPoint(x: center.x + CGFloat(column) * step + shift,
                                                y: center.y + CGFloat(row) * step), diameter * 0.065))
                }
            }
            print.fill(dots, with: .color(cloth.print))
        case 2:
            var stripes = Path()
            for i in -4...4 {
                let x = center.x + CGFloat(i) * diameter * 0.2
                stripes.move(to: CGPoint(x: x - r, y: center.y + r))
                stripes.addLine(to: CGPoint(x: x + r, y: center.y - r))
            }
            print.stroke(stripes, with: .color(cloth.print), lineWidth: diameter * 0.07)
        case 3:
            var bands = Path()
            for i in -2...2 {
                let offset = CGFloat(i) * step * 1.2 - diameter * 0.06
                bands.addRect(CGRect(x: center.x + offset, y: center.y - r, width: diameter * 0.13, height: diameter))
                bands.addRect(CGRect(x: center.x - r, y: center.y + offset, width: diameter, height: diameter * 0.13))
            }
            // Cada faixa pintada sozinha: o cruzamento escurece.
            for band in [bands] { print.fill(band, with: .color(cloth.print.opacity(0.75)), style: FillStyle(eoFill: true)) }
        case 4:
            var petals = Path(), hearts = Path()
            for i in 0..<5 {
                let angle = CGFloat(i) * 2 * .pi / 5 - .pi / 2
                let at = CGPoint(x: center.x + cos(angle) * r * 0.62, y: center.y + sin(angle) * r * 0.62)
                for k in 0..<4 {
                    let turn = CGFloat(k) * .pi / 2
                    petals.addPath(circle(CGPoint(x: at.x + cos(turn) * diameter * 0.055,
                                                  y: at.y + sin(turn) * diameter * 0.055), diameter * 0.052))
                }
                hearts.addPath(circle(at, diameter * 0.033))
            }
            print.fill(petals, with: .color(cloth.print))
            print.fill(hearts, with: .color(cloth.fill))
        default:
            break
        }
        // Franzido: dobras saindo do miolo.
        var folds = Path()
        for i in 0..<9 {
            let angle = (CGFloat(i) + 0.5) * 2 * .pi / 9 - .pi / 2
            folds.move(to: CGPoint(x: center.x + cos(angle) * r * 0.3, y: center.y + sin(angle) * r * 0.3))
            folds.addQuadCurve(
                to: CGPoint(x: center.x + cos(angle + 0.12) * r * 0.66, y: center.y + sin(angle + 0.12) * r * 0.66),
                control: CGPoint(x: center.x + cos(angle - 0.1) * r * 0.5, y: center.y + sin(angle - 0.1) * r * 0.5))
        }
        layer.stroke(folds, with: .color(.black.opacity(0.28)), lineWidth: max(0.6, diameter * 0.035))
        layer.stroke(outline, with: .color(cloth.edge), lineWidth: max(0.8, diameter * 0.05))
        layer.fill(circle(center, r * 0.34), with: .color(.black.opacity(0.25)))
        layer.fill(circle(center, r * 0.26), with: .color(cream))
        let hole = diameter * 0.028
        layer.fill(circle(CGPoint(x: center.x - r * 0.09, y: center.y), hole), with: .color(thread))
        layer.fill(circle(CGPoint(x: center.x + r * 0.09, y: center.y), hole), with: .color(thread))
    }

    /// O dedal: a marca de quem abre a próxima rodada.
    static func thimble(_ context: inout GraphicsContext, center: CGPoint, size: CGFloat) {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: center.x + x * size, y: center.y + y * size) }
        var body = Path()
        body.move(to: point(-0.36, 0.36))
        body.addLine(to: point(-0.26, -0.18))
        body.addQuadCurve(to: point(0.26, -0.18), control: point(0, -0.66))
        body.addLine(to: point(0.36, 0.36))
        body.closeSubpath()
        context.fill(body, with: .color(Color(light: 0xB9C0C8, dark: 0xC9D0D8)))
        context.stroke(body, with: .color(Color(light: 0x4A525C, dark: 0x6C7682)), lineWidth: size * 0.06)
        let brim = Path(roundedRect: CGRect(x: center.x - 0.42 * size, y: center.y + 0.24 * size,
                                            width: 0.84 * size, height: 0.17 * size), cornerRadius: size * 0.06)
        context.fill(brim, with: .color(Color(light: 0x8C96A2, dark: 0x97A1AD)))
        var dimples = Path()
        for (x, y) in [(-0.11, -0.2), (0.11, -0.2), (0, -0.04), (-0.16, 0.1), (0.16, 0.1)] as [(CGFloat, CGFloat)] {
            dimples.addPath(circle(point(x, y), size * 0.04))
        }
        context.fill(dimples, with: .color(Color(light: 0x4A525C, dark: 0x4A525C)))
    }

    /// Um retalho de fundo com pesponto em volta.
    static func patch(_ context: inout GraphicsContext, _ rect: CGRect, radius: CGFloat = 10) {
        context.fill(Path(roundedRect: rect, cornerRadius: radius), with: .color(cloth))
        context.stroke(Path(roundedRect: rect.insetBy(dx: 3, dy: 3), cornerRadius: radius - 2), with: .color(stitch),
                       style: StrokeStyle(lineWidth: 1, dash: [3.5, 2.5]))
    }

    /// Um cesto de palha visto de cima.
    static func basket(_ context: inout GraphicsContext, _ rect: CGRect) {
        let outer = Path(roundedRect: rect, cornerRadius: rect.width * 0.3)
        context.fill(outer, with: .color(straw))
        context.stroke(outer, with: .color(strawDark), lineWidth: 1.5)
        context.stroke(Path(roundedRect: rect.insetBy(dx: 2.6, dy: 2.6), cornerRadius: rect.width * 0.26),
                       with: .color(strawDark), style: StrokeStyle(lineWidth: 2.2, dash: [3, 3]))
        context.fill(Path(roundedRect: rect.insetBy(dx: 4.5, dy: 4.5), cornerRadius: rect.width * 0.22),
                     with: .color(cloth))
    }
}

struct FuxicoArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(FuxicoArt.cloth))
            // Uma colcha em andamento, na diagonal.
            let cell = size.height / 3.6
            var layer = context
            layer.translateBy(x: size.width / 2, y: size.height / 2)
            layer.rotate(by: .degrees(-9))
            let columns = Int(size.width / cell / 2) + 2
            for row in -3...2 {
                for column in -columns...columns {
                    let square = CGRect(x: (CGFloat(column) - 0.5) * cell, y: (CGFloat(row) - 0.5 + 0.5) * cell,
                                        width: cell, height: cell)
                    layer.stroke(Path(roundedRect: square.insetBy(dx: 3, dy: 3), cornerRadius: 5),
                                 with: .color(FuxicoArt.stitch), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    let color = ((column - 2 * row) % 5 + 5) % 5
                    let sewn = (column + row * 3 + 30) % 4 != 0
                    FuxicoArt.rosette(&layer, color: color, center: CGPoint(x: square.midX, y: square.midY),
                                      diameter: cell * 0.86, opacity: sewn ? 1 : 0.2)
                }
            }
        }
    }
}
