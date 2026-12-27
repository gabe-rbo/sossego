import EmporioRules
import SuiteUI
import SwiftUI

/// Desenhos do empório: mercadorias, rótulos e capa.
enum EmporioArt {
    static let paper = Color(light: 0xFBF5E6, dark: 0x34302A)
    static let wood = Color(light: 0xD8BD93, dark: 0x4A3A29)
    static let woodDark = Color(light: 0x8A6236, dark: 0xB28E62)
    static let shelf = Color(light: 0xEFE3CB, dark: 0x262019)
    static let ink = Color(light: 0x33261A, dark: 0xF1E8D8)
    static let soft = Color(light: 0x6E5B45, dark: 0xBFB09A)

    static let fills: [Color] = [
        Color(light: 0x6F4428, dark: 0xA8704A), Color(light: 0xC2542D, dark: 0xD9693F),
        Color(light: 0xE0A100, dark: 0xF0B823), Color(light: 0x3F8048, dark: 0x62AD6A),
        Color(light: 0xC79A63, dark: 0xE2BD88), Color(light: 0xFFF8E4, dark: 0xF3E8CB),
    ]
    private static let edge = Color(light: 0x2E1E10, dark: 0x15100A)

    static func words(_ good: Int) -> String {
        good == 5 ? "vale" : EmporioCard.goodNames[good].lowercased()
    }

    /// "2 café, 1 mel".
    static func list(_ goods: Goods) -> String {
        (0...5).filter { goods[$0] > 0 }.map {
            $0 == 5 && goods[5] > 1 ? "\(goods[5]) vales" : "\(goods[$0]) \(words($0))"
        }.joined(separator: ", ")
    }

    static func text(_ context: inout GraphicsContext, _ string: String, size: CGFloat, weight: Font.Weight = .regular,
                     color: Color = ink, at point: CGPoint, anchor: UnitPoint = .center) {
        context.draw(Text(string).font(.system(size: size, weight: weight, design: .rounded)).foregroundStyle(color),
                     at: point, anchor: anchor)
    }

    /// Cada mercadoria tem forma própria, para não depender de cor.
    static func good(_ context: inout GraphicsContext, _ kind: Int, center: CGPoint, size: CGFloat) {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: center.x + x * size, y: center.y + y * size) }
        func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: center.x + (x - w / 2) * size, y: center.y + (y - h / 2) * size,
                                   width: w * size, height: h * size))
        }
        let fill = GraphicsContext.Shading.color(fills[kind]), line = max(0.7, size * 0.06)
        let light = GraphicsContext.Shading.color(Color.white.opacity(0.75))
        var shape = Path(), detail = Path()
        switch kind {
        case 0: // grão de café
            shape = oval(0, 0, 0.7, 0.94)
            detail.move(to: p(0.08, -0.4))
            detail.addCurve(to: p(-0.08, 0.4), control1: p(-0.3, -0.1), control2: p(0.3, 0.1))
        case 1: // fruto de cacau, pontudo e riscado
            shape.move(to: p(0, -0.5))
            shape.addCurve(to: p(0, 0.5), control1: p(0.56, -0.24), control2: p(0.4, 0.32))
            shape.addCurve(to: p(0, -0.5), control1: p(-0.4, 0.32), control2: p(-0.56, -0.24))
            for x in [-0.2, 0, 0.2] as [CGFloat] {
                detail.move(to: p(0, -0.42))
                detail.addQuadCurve(to: p(0, 0.42), control: p(x * 1.8, 0))
            }
        case 2: // favo
            for (i, r) in [CGFloat(0.5), 0.24].enumerated() {
                var hex = Path()
                for k in 0..<6 {
                    let a = CGFloat(k) * .pi / 3
                    let point = p(cos(a) * r, sin(a) * r)
                    if k == 0 { hex.move(to: point) } else { hex.addLine(to: point) }
                }
                hex.closeSubpath()
                if i == 0 { shape = hex } else { detail = hex }
            }
        case 3: // cuia com bomba
            shape.move(to: p(-0.38, -0.12))
            shape.addLine(to: p(0.38, -0.12))
            shape.addCurve(to: p(-0.38, -0.12), control1: p(0.46, 0.66), control2: p(-0.46, 0.66))
            var straw = Path()
            straw.move(to: p(0.02, -0.12))
            straw.addLine(to: p(0.26, -0.48))
            straw.addLine(to: p(0.44, -0.48))
            context.stroke(straw, with: .color(ink), style: StrokeStyle(lineWidth: size * 0.1, lineCap: .round))
            detail.move(to: p(-0.33, 0.04))
            detail.addLine(to: p(0.33, 0.04))
        case 4: // castanha em meia-lua
            shape.move(to: p(-0.42, -0.26))
            shape.addCurve(to: p(0.42, -0.26), control1: p(-0.16, -0.02), control2: p(0.16, -0.02))
            shape.addCurve(to: p(0, 0.44), control1: p(0.66, 0.1), control2: p(0.36, 0.44))
            shape.addCurve(to: p(-0.42, -0.26), control1: p(-0.36, 0.44), control2: p(-0.66, 0.1))
            detail.move(to: p(-0.28, 0.1))
            detail.addQuadCurve(to: p(0.28, 0.1), control: p(0, 0.3))
        default: // vale: papel de fiado carimbado
            shape.move(to: p(-0.38, -0.46))
            shape.addLine(to: p(0.16, -0.46))
            shape.addLine(to: p(0.38, -0.24))
            shape.addLine(to: p(0.38, 0.46))
            shape.addLine(to: p(-0.38, 0.46))
            shape.closeSubpath()
        }
        context.fill(shape, with: fill)
        context.stroke(shape, with: .color(edge), lineWidth: line)
        if kind == 5 {
            var lines = Path()
            for y in [-0.24, -0.08] as [CGFloat] {
                lines.move(to: p(-0.24, y))
                lines.addLine(to: p(0.14, y))
            }
            context.stroke(lines, with: .color(Color(red: 0.35, green: 0.28, blue: 0.2)), lineWidth: line)
            context.stroke(oval(0.08, 0.2, 0.36, 0.36), with: .color(Color(red: 0.72, green: 0.15, blue: 0.12)),
                           lineWidth: size * 0.09)
        } else {
            context.stroke(detail, with: light, lineWidth: line * 1.2)
        }
    }

    /// Toldo, pote ou vitrine: o desenho de cada prateleira.
    static func tier(_ context: inout GraphicsContext, _ tier: Int, in r: CGRect) {
        var path = Path()
        let w = r.width, h = r.height
        switch tier {
        case 0:
            path.addRect(CGRect(x: r.minX, y: r.minY, width: w, height: h * 0.34))
            for i in 0..<4 {
                path.addEllipse(in: CGRect(x: r.minX + CGFloat(i) * w / 4, y: r.minY + h * 0.2, width: w / 4, height: h * 0.3))
            }
            path.addRect(CGRect(x: r.minX + w * 0.08, y: r.minY + h * 0.75, width: w * 0.84, height: h * 0.25))
        case 1:
            path.addRoundedRect(in: CGRect(x: r.minX + w * 0.22, y: r.minY + h * 0.22, width: w * 0.56, height: h * 0.78),
                                cornerSize: CGSize(width: 3, height: 3))
            path.addRect(CGRect(x: r.minX + w * 0.3, y: r.minY, width: w * 0.4, height: h * 0.16))
        default:
            path.addRect(CGRect(x: r.minX, y: r.minY, width: w, height: h * 0.16))
            path.addRect(CGRect(x: r.minX, y: r.minY + h * 0.84, width: w, height: h * 0.16))
            for x in [0.1, 0.4, 0.7] as [CGFloat] {
                path.addEllipse(in: CGRect(x: r.minX + w * x, y: r.minY + h * 0.36, width: w * 0.2, height: h * 0.44))
            }
        }
        context.fill(path, with: .color(woodDark))
    }

    static func fameSeal(_ context: inout GraphicsContext, _ fame: Int, center: CGPoint, size: CGFloat) {
        var star = Path()
        for k in 0..<16 {
            let a = CGFloat(k) * .pi / 8, r = size / 2 * (k.isMultiple(of: 2) ? 1.12 : 0.9)
            let point = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
            if k == 0 { star.move(to: point) } else { star.addLine(to: point) }
        }
        star.closeSubpath()
        context.fill(star, with: .color(ink))
        text(&context, "\(fame)", size: size * 0.68, weight: .bold, color: paper, at: center)
    }

    /// O custo em mercadoria e número, em duas colunas.
    private static func cost(_ context: inout GraphicsContext, _ goods: Goods, in r: CGRect) {
        let kinds = (0..<5).filter { goods[$0] > 0 }
        for (i, kind) in kinds.enumerated() {
            let x = r.minX + CGFloat(i % 2) * r.width / 2 + r.width / 4
            let y = r.minY + CGFloat(i / 2) * 14 + (kinds.count <= 2 ? 14 : 0) + 7
            good(&context, kind, center: CGPoint(x: x - 7, y: y), size: 13)
            text(&context, "\(goods[kind])", size: 12, weight: .bold, at: CGPoint(x: x + 7, y: y))
        }
    }

    /// O rótulo de um produto. `buyable` ganha borda dupla e um selo de visto.
    static func card(_ context: inout GraphicsContext, _ card: EmporioCard, in r: CGRect, buyable: Bool) {
        let outline = Path(roundedRect: r, cornerRadius: 6)
        context.fill(outline, with: .color(paper))
        context.stroke(Path(roundedRect: r.insetBy(dx: 2, dy: 2), cornerRadius: 4), with: .color(wood), lineWidth: 1)
        context.stroke(outline, with: .color(woodDark), lineWidth: 1)
        good(&context, card.good, center: CGPoint(x: r.minX + 13, y: r.minY + 13), size: 19)
        text(&context, "+1", size: 10, weight: .bold, color: soft, at: CGPoint(x: r.minX + 29, y: r.minY + 13))
        if card.fame > 0 {
            fameSeal(&context, card.fame, center: CGPoint(x: r.maxX - 12, y: r.minY + 12), size: 16)
        } else {
            tier(&context, card.tier, in: CGRect(x: r.maxX - 20, y: r.minY + 6, width: 13, height: 12))
        }
        let lines = lines(of: card.name, width: r.width - 6, context: context)
        for (index, line) in lines.enumerated() {
            context.draw(Text(line).font(nameFont).foregroundStyle(ink),
                         at: CGPoint(x: r.midX, y: r.minY + 35 + (CGFloat(index) - CGFloat(lines.count - 1) / 2) * 11.5))
        }
        cost(&context, card.cost, in: CGRect(x: r.minX + 3, y: r.minY + 47, width: r.width - 6, height: 28))
        if buyable {
            let green = Theme.done
            context.stroke(Path(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 6), with: .color(green), lineWidth: 3)
            let c = CGPoint(x: r.midX + 7, y: r.minY + 12)
            context.fill(Path(ellipseIn: CGRect(x: c.x - 7, y: c.y - 7, width: 14, height: 14)), with: .color(green))
            var tick = Path()
            tick.move(to: CGPoint(x: c.x - 3.5, y: c.y))
            tick.addLine(to: CGPoint(x: c.x - 1, y: c.y + 3))
            tick.addLine(to: CGPoint(x: c.x + 4, y: c.y - 3))
            context.stroke(tick, with: .color(paper), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }
    }

    private static let nameFont = Font.system(size: 10, weight: .semibold, design: .serif)

    /// O nome inteiro em uma linha ou, se não couber, em duas o mais iguais possível.
    private static func lines(of name: String, width: CGFloat, context: GraphicsContext) -> [String] {
        func measure(_ text: String) -> CGFloat {
            context.resolve(Text(text).font(nameFont)).measure(in: CGSize(width: CGFloat.infinity, height: .infinity)).width
        }
        guard measure(name) > width else { return [name] }
        let words = name.split(separator: " ")
        let cuts = (1..<max(2, words.count)).map { [words.prefix($0).joined(separator: " "), words.dropFirst($0).joined(separator: " ")] }
        return cuts.min { max(measure($0[0]), measure($0[1])) < max(measure($1[0]), measure($1[1])) } ?? [name]
    }

    /// O verso, para montes e encomendas secretas: a prateleira em pontos.
    static func back(_ context: inout GraphicsContext, tier level: Int, in r: CGRect, label: String? = nil) {
        let outline = Path(roundedRect: r, cornerRadius: 5)
        context.fill(outline, with: .color(wood))
        context.stroke(outline, with: .color(woodDark), lineWidth: 1.2)
        context.stroke(Path(roundedRect: r.insetBy(dx: 3, dy: 3), cornerRadius: 3), with: .color(woodDark),
                       style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
        let side = min(r.width, r.height) * 0.45
        tier(&context, level, in: CGRect(x: r.midX - side / 2, y: r.midY - side * 0.8, width: side, height: side))
        for i in 0...level {
            let x = r.midX + (CGFloat(i) - CGFloat(level) / 2) * 6
            context.fill(Path(ellipseIn: CGRect(x: x - 2, y: r.midY + side * 0.45, width: 4, height: 4)),
                         with: .color(ink))
        }
        if let label { text(&context, label, size: 10, weight: .bold, at: CGPoint(x: r.midX, y: r.maxY - 9)) }
    }
}

struct EmporioArtwork: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(EmporioArt.shelf))
            // Toldo.
            let stripe = w / 10
            for i in 0..<10 {
                let color: Color = i.isMultiple(of: 2) ? EmporioArt.fills[1] : EmporioArt.paper
                let x = CGFloat(i) * stripe
                context.fill(Path(CGRect(x: x, y: 0, width: stripe, height: h * 0.16)), with: .color(color))
                context.fill(Path(ellipseIn: CGRect(x: x, y: h * 0.1, width: stripe, height: h * 0.12)), with: .color(color))
            }
            // Duas prateleiras de potes, um de cada mercadoria.
            for (row, y) in [h * 0.55, h * 0.92].enumerated() {
                context.fill(Path(CGRect(x: 0, y: y, width: w, height: h * 0.04)), with: .color(EmporioArt.woodDark))
                for i in 0..<3 {
                    let kind = row * 3 + i
                    let jar = CGRect(x: w * (0.1 + 0.29 * CGFloat(i)), y: y - h * 0.27, width: w * 0.22, height: h * 0.27)
                    let body = Path(roundedRect: jar, cornerRadius: h * 0.05)
                    context.fill(body, with: .color(EmporioArt.paper))
                    context.stroke(body, with: .color(EmporioArt.woodDark), lineWidth: 1.5)
                    context.fill(Path(CGRect(x: jar.minX + jar.width * 0.18, y: jar.minY - h * 0.035,
                                             width: jar.width * 0.64, height: h * 0.045)), with: .color(EmporioArt.wood))
                    EmporioArt.good(&context, kind, center: CGPoint(x: jar.midX, y: jar.midY),
                                    size: min(jar.width, jar.height) * 0.72)
                }
            }
        }
    }
}
