import RincaoRules
import SuiteUI
import SwiftUI

/// Cores e desenhos. As medidas têm como unidade o lado de um hexágono.
enum RincaoStyle {
    static let backdrop = Color(light: 0xE4E9DE, dark: 0x191D1A)
    static let panel = Color(light: 0xF8F9F5, dark: 0x262B27)
    static let river = Color(light: 0x9CC9DC, dark: 0x1F3A47)
    static let ripple = Color(light: 0xB7DAE8, dark: 0x2A4B5A)
    static let bank = Color(light: 0xE6D3A4, dark: 0x6B5B3C)
    static let paper = Color(light: 0xFBF4E1, dark: 0xEADFC4)
    static let ink = Color(light: 0x33291F, dark: 0x33291F)
    static let hot = Color(light: 0xC23B22, dark: 0xB83419)
    static let wood = Color(light: 0x8A5A35, dark: 0x8A5A35)

    /// A cor de cada lugar. Uma marca no telhado e um traço na estrada repetem a informação.
    static let players = [
        Color(light: 0xD23B2E, dark: 0xE4543F), Color(light: 0x2B62C4, dark: 0x4C86EA),
        Color(light: 0xF6F2E6, dark: 0xF6F2E6), Color(light: 0x7A3FA6, dark: 0xA768D6),
    ]
    static let marks = [Color.white, .white, Color(light: 0x33291F, dark: 0x33291F), .white]
    static let symbols = ["circle.fill", "triangle.fill", "square.fill", "star.fill"]

    static func ground(_ land: Good?) -> Color {
        switch land {
        case .wood: Color(light: 0x5F9A58, dark: 0x35603C)
        case .clay: Color(light: 0xD07B4B, dark: 0x8C4A2B)
        case .corn: Color(light: 0xEBC754, dark: 0xA8872F)
        case .milk: Color(light: 0xA9D47B, dark: 0x5F8A46)
        case .stone: Color(light: 0xA7ACB5, dark: 0x5C626C)
        case nil: Color(light: 0xDCCBA6, dark: 0x7C6E54)
        }
    }

    // MARK: Terrenos

    static func hexagon(_ center: CGPoint, _ radius: CGFloat) -> Path {
        var path = Path()
        path.addLines((0..<6).map { index in
            let angle = Double(index) * .pi / 3 - .pi / 2
            return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
        })
        path.closeSubpath()
        return path
    }

    static func drawLand(_ context: GraphicsContext, _ land: Good?, center: CGPoint, side: CGFloat, seed: Int) {
        let shape = hexagon(center, side * 0.965)
        context.fill(shape, with: .color(ground(land)))
        var inner = context
        inner.clip(to: shape)
        inner.translateBy(x: center.x, y: center.y)
        inner.scaleBy(x: side, y: side)
        // Cada terreno do mesmo tipo é espelhado de um jeito.
        if seed % 2 == 1 { inner.scaleBy(x: -1, y: 1) }
        switch land {
        case .wood: drawForest(inner)
        case .clay: drawClay(inner)
        case .corn: drawCorn(inner)
        case .milk: drawPasture(inner)
        case .stone: drawQuarry(inner)
        case nil: drawBare(inner)
        }
        context.stroke(shape, with: .color(.black.opacity(0.16)), lineWidth: side * 0.03)
    }

    private static func oval(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height))
    }

    private static func lines(_ points: [(Double, Double)], closed: Bool = true) -> Path {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        if closed { path.closeSubpath() }
        return path
    }

    private static func drawForest(_ context: GraphicsContext) {
        let dark = Color(light: 0x37693B, dark: 0x1F4027), light = Color(light: 0x7DB56D, dark: 0x4C7F52)
        for (x, y, size) in [(-0.5, -0.36, 0.3), (-0.12, -0.6, 0.32), (0.34, -0.5, 0.3), (0.62, -0.1, 0.26), (-0.68, 0.08, 0.26),
                             (-0.46, 0.46, 0.32), (0.0, 0.68, 0.3), (0.46, 0.42, 0.33)] {
            context.fill(oval(x + 0.03, y + 0.05, size, size), with: .color(.black.opacity(0.18)))
            context.fill(oval(x, y, size, size), with: .color(dark))
            context.fill(oval(x - size * 0.13, y - size * 0.13, size * 0.55, size * 0.55), with: .color(light))
        }
    }

    private static func drawClay(_ context: GraphicsContext) {
        let dark = Color(light: 0xA65630, dark: 0x64321B), light = Color(light: 0xE79B6C, dark: 0xB56A42)
        for (x, y, size) in [(-0.44, -0.3, 0.6), (0.4, -0.42, 0.5), (0.5, 0.36, 0.55), (-0.38, 0.5, 0.6)] {
            context.fill(lines([(x - size / 2, y + size * 0.22), (x - size * 0.2, y - size * 0.24), (x + size * 0.22, y - size * 0.2),
                                (x + size / 2, y + size * 0.22)]), with: .color(dark))
            context.fill(lines([(x - size * 0.34, y + size * 0.12), (x - size * 0.16, y - size * 0.18), (x + size * 0.18, y - size * 0.14),
                                (x + size * 0.1, y + size * 0.12)]), with: .color(light))
        }
    }

    private static func drawCorn(_ context: GraphicsContext) {
        let stalk = Color(light: 0x7F9A37, dark: 0x5F7429), ear = Color(light: 0xFFE27A, dark: 0xE0BC4C)
        for row in 0..<5 {
            let y = -0.62 + Double(row) * 0.33
            context.stroke(lines([(-1, y + 0.1), (1, y + 0.1)], closed: false), with: .color(.black.opacity(0.10)), lineWidth: 0.05)
            for column in 0..<7 {
                let x = -0.84 + Double(column) * 0.28 + (row % 2 == 0 ? 0 : 0.14)
                context.stroke(lines([(x - 0.07, y - 0.05), (x, y + 0.09), (x + 0.07, y - 0.05)], closed: false), with: .color(stalk), lineWidth: 0.035)
                context.fill(oval(x, y - 0.05, 0.075, 0.16), with: .color(ear))
            }
        }
    }

    private static func drawPasture(_ context: GraphicsContext) {
        let tuft = Color(light: 0x7FB257, dark: 0x47703A)
        for (x, y) in [(-0.5, -0.5), (0.1, -0.66), (0.62, -0.2), (-0.7, 0.16), (-0.1, 0.72), (0.55, 0.52)] {
            context.stroke(lines([(x - 0.06, y - 0.07), (x, y), (x + 0.06, y - 0.07)], closed: false), with: .color(tuft), lineWidth: 0.035)
        }
        for (x, y, flip) in [(-0.4, -0.42, 1.0), (0.44, 0.48, -1.0), (0.44, -0.5, -1.0)] {
            let hide = Color(light: 0xFDFBF4, dark: 0xE6E1D4), spot = Color(light: 0x51402F, dark: 0x3A2D21)
            context.fill(oval(x, y + 0.13, 0.34, 0.08), with: .color(.black.opacity(0.15)))
            for leg in [-0.1, -0.05, 0.07, 0.12] {
                context.stroke(lines([(x + leg, y), (x + leg, y + 0.13)], closed: false), with: .color(spot), lineWidth: 0.03)
            }
            context.fill(Path(roundedRect: CGRect(x: x - 0.16, y: y - 0.09, width: 0.32, height: 0.17), cornerRadius: 0.07), with: .color(hide))
            context.fill(oval(x - 0.04, y - 0.03, 0.12, 0.1), with: .color(spot))
            context.fill(oval(x + flip * 0.2, y - 0.08, 0.13, 0.11), with: .color(hide))
            context.fill(oval(x + flip * 0.25, y - 0.06, 0.05, 0.06), with: .color(Color(light: 0xE8A79A, dark: 0xC98A7E)))
            context.fill(oval(x + flip * 0.15, y - 0.13, 0.06, 0.05), with: .color(spot))
        }
    }

    private static func drawQuarry(_ context: GraphicsContext) {
        let dark = Color(light: 0x737983, dark: 0x3B4048), light = Color(light: 0xD3D7DD, dark: 0x8A919C)
        for (x, y, size) in [(-0.46, -0.34, 0.5), (0.36, -0.5, 0.42), (0.58, 0.24, 0.44), (-0.44, 0.46, 0.5), (0.12, 0.68, 0.34)] {
            context.fill(lines([(x - size / 2, y + size * 0.3), (x - size * 0.34, y - size * 0.14), (x - size * 0.02, y - size * 0.42),
                                (x + size * 0.36, y - size * 0.1), (x + size / 2, y + size * 0.3)]), with: .color(dark))
            context.fill(lines([(x - size * 0.34, y - size * 0.14), (x - size * 0.02, y - size * 0.42), (x + size * 0.04, y - size * 0.02),
                                (x - size * 0.2, y + size * 0.16)]), with: .color(light))
        }
    }

    private static func drawBare(_ context: GraphicsContext) {
        let crack = Color(light: 0xB7A37A, dark: 0x5B503B), cactus = Color(light: 0x5F8E57, dark: 0x4C7347)
        context.stroke(lines([(-0.8, -0.2), (-0.4, -0.34), (-0.1, -0.16), (0.3, -0.4), (0.8, -0.3)], closed: false), with: .color(crack), lineWidth: 0.03)
        context.stroke(lines([(-0.7, 0.34), (-0.3, 0.26), (0.1, 0.46), (0.7, 0.3)], closed: false), with: .color(crack), lineWidth: 0.03)
        for (x, y, size) in [(-0.45, 0.5, 1.0), (0.5, -0.56, 0.8), (0.5, 0.5, 0.8)] {
            let style = StrokeStyle(lineWidth: 0.09 * size, lineCap: .round, lineJoin: .round)
            context.stroke(lines([(x, y + 0.14 * size), (x, y - 0.18 * size)], closed: false), with: .color(cactus), style: style)
            context.stroke(lines([(x - 0.13 * size, y - 0.1 * size), (x - 0.13 * size, y), (x, y + 0.02 * size), (x + 0.13 * size, y - 0.04 * size),
                                  (x + 0.13 * size, y - 0.12 * size)], closed: false), with: .color(cactus), style: style)
        }
    }

    // MARK: Peças

    static func drawNumber(_ context: GraphicsContext, _ number: Int, center: CGPoint, side: CGFloat, isLit: Bool) {
        let radius = side * 0.3
        let disc = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
        if isLit {
            context.stroke(disc, with: .color(Theme.glow), lineWidth: side * 0.2)
        }
        context.fill(disc, with: .color(paper))
        context.stroke(disc, with: .color(ink.opacity(isLit ? 1 : 0.35)), lineWidth: side * (isLit ? 0.045 : 0.02))
        let isHot = number == 6 || number == 8, color = isHot ? hot : ink
        context.draw(Text("\(number)").font(.system(size: side * 0.33, weight: isHot ? .heavy : .bold, design: .rounded)).foregroundStyle(color),
                     at: CGPoint(x: center.x, y: center.y - side * 0.055))
        // Um pontinho para cada chance em 36.
        let count = 6 - abs(7 - number)
        for index in 0..<count {
            let x = center.x + (CGFloat(index) - CGFloat(count - 1) / 2) * side * 0.075
            context.fill(Path(ellipseIn: CGRect(x: x - side * 0.024, y: center.y + side * 0.145, width: side * 0.048, height: side * 0.048)), with: .color(color))
        }
    }

    static func drawRoad(_ context: GraphicsContext, _ a: CGPoint, _ b: CGPoint, player: Int, side: CGFloat, opacity: Double = 1) {
        var context = context
        context.opacity = opacity
        func at(_ way: CGFloat) -> CGPoint { CGPoint(x: a.x + (b.x - a.x) * way, y: a.y + (b.y - a.y) * way) }
        var path = Path()
        path.move(to: at(0.17))
        path.addLine(to: at(0.83))
        context.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: side * 0.2, lineCap: .round))
        context.stroke(path, with: .color(players[player]), style: StrokeStyle(lineWidth: side * 0.14, lineCap: .round))
        let dash: [CGFloat] = [[], [side * 0.1, side * 0.09], [side * 0.02, side * 0.11], [side * 0.2, side * 0.06]][player]
        guard player > 0 else { return }
        context.stroke(path, with: .color(marks[player]), style: StrokeStyle(lineWidth: side * 0.045, lineCap: .round, dash: dash))
    }

    static func drawBuilding(_ context: GraphicsContext, isTown: Bool, center: CGPoint, player: Int, side: CGFloat, opacity: Double = 1) {
        var context = context
        context.opacity = opacity
        context.translateBy(x: center.x, y: center.y)
        context.scaleBy(x: side, y: side)
        let roof = players[player], wall = Color(light: 0xFFFAEC, dark: 0xF1E8D2)
        let edge = StrokeStyle(lineWidth: 0.045, lineJoin: .round)
        context.fill(oval(0, 0.2, isTown ? 0.78 : 0.56, 0.18), with: .color(.black.opacity(0.3)))
        func house(_ x: Double, _ width: Double, _ top: Double, _ peak: Double) {
            let walls = Path(CGRect(x: x - width / 2, y: top, width: width, height: 0.22 - top))
            context.fill(walls, with: .color(wall))
            context.stroke(walls, with: .color(ink), style: edge)
            let cover = lines([(x - width / 2 - 0.05, top + 0.02), (x, peak), (x + width / 2 + 0.05, top + 0.02)])
            context.fill(cover, with: .color(roof))
            context.stroke(cover, with: .color(ink), style: edge)
        }
        if isTown {
            // Uma capela com torre ao lado da casa.
            house(0.15, 0.36, -0.06, -0.3)
            house(-0.18, 0.24, -0.26, -0.52)
            context.stroke(lines([(-0.18, -0.52), (-0.18, -0.66)], closed: false), with: .color(ink), lineWidth: 0.04)
            context.stroke(lines([(-0.23, -0.61), (-0.13, -0.61)], closed: false), with: .color(ink), lineWidth: 0.04)
            drawMark(context, player, at: CGPoint(x: -0.18, y: -0.06), size: 0.17, on: roof)
            context.fill(Path(CGRect(x: 0.1, y: 0.06, width: 0.11, height: 0.16)), with: .color(ink))
        } else {
            house(0, 0.38, -0.08, -0.36)
            drawMark(context, player, at: CGPoint(x: 0, y: 0.07), size: 0.19, on: roof)
        }
    }

    private static func drawMark(_ context: GraphicsContext, _ player: Int, at center: CGPoint, size: CGFloat, on color: Color) {
        let r = size / 2
        let shape: Path = switch player {
        case 0: oval(center.x, center.y, size, size)
        case 1: lines([(center.x, center.y - r), (center.x + r, center.y + r * 0.8), (center.x - r, center.y + r * 0.8)])
        case 2: Path(CGRect(x: center.x - r * 0.85, y: center.y - r * 0.85, width: size * 0.85, height: size * 0.85))
        default: lines((0..<10).map { index in
            let angle = Double(index) * .pi / 5 - .pi / 2, reach = index % 2 == 0 ? r * 1.15 : r * 0.5
            return (center.x + reach * cos(angle), center.y + reach * sin(angle))
        })
        }
        context.fill(shape, with: .color(color))
        context.stroke(shape, with: .color(ink), lineWidth: 0.02)
    }

    /// O Saci chega em um redemoinho: dele só se vê a poeira girando e o gorro.
    static func drawSaci(_ context: GraphicsContext, center: CGPoint, side: CGFloat) {
        var context = context
        context.translateBy(x: center.x, y: center.y)
        context.scaleBy(x: side, y: side)
        let dust = Color(light: 0x7A5F43, dark: 0x5E4833), pale = Color(light: 0xE9D9B8, dark: 0xD2BE98)
        context.fill(oval(0, 0.36, 0.5, 0.13), with: .color(.black.opacity(0.3)))
        context.fill(lines([(-0.32, -0.16), (0.32, -0.16), (0.1, 0.32), (0.0, 0.4), (-0.08, 0.32)]), with: .color(dust))
        for (index, width) in [0.7, 0.58, 0.44, 0.3, 0.18].enumerated() {
            let y = -0.17 + Double(index) * 0.12, x = index % 2 == 0 ? 0.02 : -0.03
            context.fill(oval(x, y, width, 0.12), with: .color(dust))
            context.stroke(oval(x, y, width, 0.12), with: .color(pale), lineWidth: 0.03)
        }
        // Dois olhos espertos na poeira.
        for x in [-0.09, 0.09] {
            context.fill(oval(x, -0.03, 0.09, 0.08), with: .color(.white))
            context.fill(oval(x + 0.012, -0.025, 0.045, 0.05), with: .color(ink))
        }
        var cap = Path()
        cap.move(to: CGPoint(x: -0.2, y: -0.19))
        cap.addQuadCurve(to: CGPoint(x: 0.12, y: -0.54), control: CGPoint(x: -0.17, y: -0.5))
        cap.addQuadCurve(to: CGPoint(x: 0.3, y: -0.38), control: CGPoint(x: 0.26, y: -0.55))
        cap.addQuadCurve(to: CGPoint(x: 0.2, y: -0.19), control: CGPoint(x: 0.16, y: -0.38))
        cap.closeSubpath()
        context.fill(cap, with: .color(Color(light: 0xD5312A, dark: 0xD5312A)))
        context.stroke(cap, with: .color(ink), style: StrokeStyle(lineWidth: 0.03, lineJoin: .round))
        context.fill(Path(roundedRect: CGRect(x: -0.23, y: -0.23, width: 0.46, height: 0.08), cornerRadius: 0.04), with: .color(Color(light: 0xA81F1C, dark: 0xA81F1C)))
    }

    // MARK: Bens e cartas

    static func drawGood(_ context: GraphicsContext, _ good: Good, in frame: CGRect) {
        var context = context
        context.translateBy(x: frame.midX, y: frame.midY)
        context.scaleBy(x: frame.width, y: frame.height)
        let edge = StrokeStyle(lineWidth: 0.045, lineCap: .round, lineJoin: .round)
        switch good {
        case .wood:
            for (x, y) in [(-0.16, 0.16), (0.16, 0.16), (0, -0.12)] {
                let end = oval(x, y, 0.34, 0.34)
                context.fill(end, with: .color(Color(light: 0xD9A86C, dark: 0xD9A86C)))
                context.stroke(end, with: .color(Color(light: 0x6B4224, dark: 0x6B4224)), lineWidth: 0.07)
                context.stroke(oval(x, y, 0.13, 0.13), with: .color(Color(light: 0x9A6A3C, dark: 0x9A6A3C)), lineWidth: 0.035)
            }
        case .clay:
            for (x, y) in [(-0.2, 0.2), (0.2, 0.2), (0, -0.04), (-0.2, -0.28), (0.2, -0.28)] {
                let brick = Path(roundedRect: CGRect(x: x - 0.19, y: y - 0.105, width: 0.38, height: 0.21), cornerRadius: 0.03)
                context.fill(brick, with: .color(Color(light: 0xCF6A3C, dark: 0xD9774A)))
                context.stroke(brick, with: .color(Color(light: 0x7C3517, dark: 0x5E2811)), lineWidth: 0.035)
            }
        case .corn:
            context.fill(oval(0, -0.06, 0.34, 0.72), with: .color(Color(light: 0xF7C52F, dark: 0xF7C52F)))
            for row in 0..<4 { for column in 0..<3 {
                context.fill(oval(-0.1 + Double(column) * 0.1, -0.28 + Double(row) * 0.12, 0.075, 0.085), with: .color(Color(light: 0xFFE58A, dark: 0xFFE58A)))
            } }
            context.stroke(oval(0, -0.06, 0.34, 0.72), with: .color(Color(light: 0x9A7210, dark: 0x9A7210)), lineWidth: 0.035)
            for side in [-1.0, 1.0] {
                context.fill(lines([(0, 0.42), (side * 0.3, 0.02), (side * 0.13, 0.16), (side * 0.02, 0.3)]), with: .color(Color(light: 0x5E9440, dark: 0x6FA94E)))
            }
        case .milk:
            let can = lines([(-0.24, 0.4), (-0.24, -0.08), (-0.12, -0.24), (-0.12, -0.36), (0.12, -0.36), (0.12, -0.24), (0.24, -0.08), (0.24, 0.4)])
            context.fill(can, with: .color(Color(light: 0xF4F6F8, dark: 0xE6EAEE)))
            context.stroke(can, with: .color(Color(light: 0x5A6B7A, dark: 0x4B5A68)), style: edge)
            context.fill(Path(CGRect(x: -0.24, y: 0.04, width: 0.48, height: 0.16)), with: .color(Color(light: 0x7FB3D9, dark: 0x7FB3D9)))
            context.fill(Path(roundedRect: CGRect(x: -0.17, y: -0.44, width: 0.34, height: 0.1), cornerRadius: 0.03), with: .color(Color(light: 0x5A6B7A, dark: 0x4B5A68)))
        case .stone:
            let rock = lines([(-0.4, 0.3), (-0.32, -0.08), (-0.04, -0.34), (0.26, -0.18), (0.4, 0.3)])
            context.fill(rock, with: .color(Color(light: 0x8D949F, dark: 0x9AA2AE)))
            context.fill(lines([(-0.32, -0.08), (-0.04, -0.34), (0.02, 0.02), (-0.18, 0.12)]), with: .color(Color(light: 0xC9CED6, dark: 0xD5DAE1)))
            context.stroke(rock, with: .color(Color(light: 0x4C525B, dark: 0x30343A)), style: edge)
        }
    }

    static func symbol(_ card: Card) -> String {
        switch card {
        case .sieve: "circle.grid.3x3.circle.fill"
        case .feast: "party.popper.fill"
        case .roadwork: "person.3.fill"
        case .plenty: "basket.fill"
        case .broker: "bag.fill"
        }
    }
}

struct GoodIcon: View, Equatable {
    let good: Good

    init(_ good: Good) { self.good = good }

    var body: some View {
        Canvas { context, size in RincaoStyle.drawGood(context, good, in: CGRect(origin: .zero, size: size)) }
            .aspectRatio(1, contentMode: .fit)
            .accessibilityHidden(true)
    }
}

/// Um conjunto de bens em uma linha: ícone e quantidade.
struct GoodsRow: View, Equatable {
    let goods: Goods
    var size: CGFloat = 18

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Good.allCases.filter { goods[$0] > 0 }, id: \.self) { good in
                HStack(spacing: 1) {
                    if goods[good] > 1 { Text("\(goods[good])").font(.callout.weight(.semibold).monospacedDigit()) }
                    GoodIcon(good).equatable().frame(width: size, height: size)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(RincaoText.list(goods))
    }
}

struct PlayerBadge: View, Equatable {
    let seat: Int

    var body: some View {
        ZStack {
            Circle().fill(RincaoStyle.players[seat])
            Circle().strokeBorder(RincaoStyle.ink.opacity(0.7), lineWidth: 1)
            Image(systemName: RincaoStyle.symbols[seat]).font(.system(size: 8)).foregroundStyle(RincaoStyle.marks[seat])
        }
        .frame(width: 19, height: 19)
        .accessibilityHidden(true)
    }
}
