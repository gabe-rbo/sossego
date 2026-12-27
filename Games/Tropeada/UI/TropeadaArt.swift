import SuiteUI
import SwiftUI
import TropeadaRules

/// Cores e desenhos, todos feitos em código.
enum TropeadaArt {
    static let paper = Color(light: 0xE9DFC3, dark: 0x2B2A22)
    static let panel = Color(light: 0xF7F1DF, dark: 0x35332A)
    static let ink = Color(light: 0x2F271C, dark: 0xF0E8D3)
    static let soft = Color(light: 0x6B5E48, dark: 0xBCB098)
    static let edge = Color(light: 0xB6A582, dark: 0x625B47)
    static let ridge = Color(light: 0xC9B68F, dark: 0x494130)
    static let ridgeShade = Color(light: 0xAD976F, dark: 0x363023)
    static let water = Color(light: 0x9DC0C6, dark: 0x2C4B55)
    static let leaf = Color(light: 0xB3BC8A, dark: 0x3A4630)
    static let tuft = Color(light: 0xB7A97F, dark: 0x4C4A35)
    static let dot = Color(light: 0x3B2A1A, dark: 0xEFE4C8)
    static let gold = Color(light: 0xE08A00, dark: 0xFFC22E)
    static let alert = Color(light: 0xB02A20, dark: 0xC8473B)
    static let leather = Color(red: 0.55, green: 0.33, blue: 0.16)

    /// Sal, milho, charque, mate, anil, feijão, madrinha e, por fim, qualquer carga.
    static let cargo: [Color] = [
        Color(red: 0.96, green: 0.95, blue: 0.91), Color(red: 0.93, green: 0.72, blue: 0.13),
        Color(red: 0.74, green: 0.25, blue: 0.20), Color(red: 0.24, green: 0.54, blue: 0.29),
        Color(red: 0.19, green: 0.40, blue: 0.71), Color(red: 0.38, green: 0.22, blue: 0.34),
        Color(red: 0.80, green: 0.55, blue: 0.20), Color(red: 0.68, green: 0.65, blue: 0.58),
    ]
    /// A cor do desenho sobre a carga.
    static func onCargo(_ kind: Int) -> Color {
        kind == 0 || kind == 1 || kind >= 6 ? Color(red: 0.16, green: 0.12, blue: 0.08) : .white
    }

    static func name(_ kind: Int) -> String { kind < Load.cargos ? TropeadaMap.cargoNames[kind] : "Madrinha" }

    static func describe(_ load: Load) -> String {
        (0...Load.lead).filter { load[$0] > 0 }.map { "\(load[$0]) \(name($0))" }.joined(separator: " + ")
    }

    // MARK: Tropeiros

    static let owner: [Color] = [
        Color(red: 0.84, green: 0.11, blue: 0.47), Color(red: 0.00, green: 0.58, blue: 0.66),
        Color(red: 0.92, green: 0.44, blue: 0.05), Color(red: 0.13, green: 0.12, blue: 0.11),
    ]
    static let signNames = ["círculo", "triângulo", "quadrado", "estrela"]

    /// O sinal de cada tropeiro: círculo, triângulo, quadrado ou estrela.
    static func sign(_ seat: Int, in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY), half = min(r.width, r.height) / 2
        switch seat {
        case 0: return Path(ellipseIn: CGRect(x: c.x - half * 0.85, y: c.y - half * 0.85, width: half * 1.7, height: half * 1.7))
        case 1: return polygon([(0, -1), (0.95, 0.72), (-0.95, 0.72)], c, half)
        case 2: return Path(CGRect(x: c.x - half * 0.75, y: c.y - half * 0.75, width: half * 1.5, height: half * 1.5))
        default:
            return polygon((0..<10).map { i in
                let a = Double(i) * .pi / 5 - .pi / 2, radius = i % 2 == 0 ? 1.1 : 0.48
                return (cos(a) * radius, sin(a) * radius)
            }, c, half)
        }
    }

    private static func polygon(_ points: [(Double, Double)], _ c: CGPoint, _ half: CGFloat) -> Path {
        Path { path in
            path.addLines(points.map { CGPoint(x: c.x + $0.0 * half, y: c.y + $0.1 * half) })
            path.closeSubpath()
        }
    }

    // MARK: Cargas

    /// Um desenho diferente para cada carga, para distinguir sem cor.
    static func glyph(_ context: inout GraphicsContext, _ kind: Int, in r: CGRect, color: Color) {
        let c = CGPoint(x: r.midX, y: r.midY), s = min(r.width, r.height) / 2
        func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: c.x + x * s, y: c.y + y * s) }
        var path = Path()
        switch kind {
        case 0: // sal: um cristal em losango
            path.addLines([p(0, -1), p(0.8, 0), p(0, 1), p(-0.8, 0)])
            path.closeSubpath()
            context.fill(path, with: .color(color))
        case 1: // milho: três grãos
            for (x, y) in [(0.0, -0.52), (-0.52, 0.42), (0.52, 0.42)] {
                context.fill(Path(ellipseIn: CGRect(x: p(x, y).x - s * 0.44, y: p(x, y).y - s * 0.44,
                                                    width: s * 0.88, height: s * 0.88)), with: .color(color))
            }
        case 2: // charque: duas mantas onduladas
            for y in [-0.4, 0.45] {
                path.move(to: p(-0.95, y))
                path.addCurve(to: p(0.95, y), control1: p(-0.35, y - 0.75), control2: p(0.35, y + 0.75))
            }
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: s * 0.38, lineCap: .round))
        case 3: // mate: uma folha com o talo
            path.move(to: p(-0.85, 0.85))
            path.addQuadCurve(to: p(0.9, -0.9), control: p(-0.85, -0.75))
            path.addQuadCurve(to: p(-0.85, 0.85), control: p(0.85, 0.7))
            context.fill(path, with: .color(color))
        case 4: // anil: uma gota
            path.move(to: p(0, -1.05))
            path.addCurve(to: p(0, 0.95), control1: p(1.15, 0.25), control2: p(0.75, 0.95))
            path.addCurve(to: p(0, -1.05), control1: p(-0.75, 0.95), control2: p(-1.15, 0.25))
            context.fill(path, with: .color(color))
        case 5: // feijão: o grão em forma de rim
            path.move(to: p(-0.9, -0.1))
            path.addCurve(to: p(0.9, -0.1), control1: p(-0.9, -0.95), control2: p(0.9, -0.95))
            path.addCurve(to: p(0.35, 0.55), control1: p(0.95, 0.5), control2: p(0.65, 0.75))
            path.addQuadCurve(to: p(-0.35, 0.55), control: p(0, 0.05))
            path.addCurve(to: p(-0.9, -0.1), control1: p(-0.65, 0.75), control2: p(-0.95, 0.5))
            context.fill(path, with: .color(color))
        default: // madrinha: o cincerro
            path.move(to: p(-0.35, -0.6))
            path.addLine(to: p(0.35, -0.6))
            path.addLine(to: p(0.75, 0.6))
            path.addLine(to: p(-0.75, 0.6))
            path.closeSubpath()
            path.addEllipse(in: CGRect(x: p(-0.22, 0.6).x, y: p(0, 0.55).y, width: s * 0.44, height: s * 0.44))
            context.fill(path, with: .color(color))
            context.stroke(Path(ellipseIn: CGRect(x: p(-0.28, -1).x, y: p(0, -1).y, width: s * 0.56, height: s * 0.48)),
                           with: .color(color), lineWidth: s * 0.18)
        }
    }

    // MARK: Mula

    /// Uma mula de perfil, virada para a direita, em uma caixa de 100 por 76.
    static let mule: Path = {
        var path = Path()
        path.addEllipse(in: CGRect(x: 14, y: 27, width: 58, height: 28))
        path.addLines([CGPoint(x: 56, y: 32), CGPoint(x: 72, y: 12), CGPoint(x: 84, y: 16), CGPoint(x: 74, y: 46)])
        path.closeSubpath()
        path.addLines([CGPoint(x: 70, y: 14), CGPoint(x: 82, y: 12), CGPoint(x: 98, y: 27),
                       CGPoint(x: 93, y: 35), CGPoint(x: 78, y: 28)])
        path.closeSubpath()
        for (base, tip) in [(72.0, 66.0), (80.0, 84.0)] {
            path.addLines([CGPoint(x: base - 3, y: 15), CGPoint(x: tip, y: 0), CGPoint(x: base + 5, y: 14)])
            path.closeSubpath()
        }
        for x in [20.0, 31, 55, 65] { path.addRect(CGRect(x: x, y: 45, width: 7, height: 31)) }
        path.addLines([CGPoint(x: 17, y: 34), CGPoint(x: 4, y: 52), CGPoint(x: 9, y: 56), CGPoint(x: 20, y: 44)])
        path.closeSubpath()
        return path
    }()

    static func mule(in r: CGRect) -> Path {
        let s = min(r.width / 100, r.height / 76)
        return mule.applying(CGAffineTransform(a: s, b: 0, c: 0, d: s, tx: r.midX - 50 * s, ty: r.midY - 38 * s))
    }

    /// A mula com as bruacas, para a capa e o monte.
    static func packMule(_ context: inout GraphicsContext, in r: CGRect, coat: Color, bell: Bool = false) {
        let s = min(r.width / 100, r.height / 76)
        let origin = CGPoint(x: r.midX - 50 * s, y: r.midY - 38 * s)
        func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
            CGRect(x: origin.x + x * s, y: origin.y + y * s, width: w * s, height: h * s)
        }
        context.fill(mule(in: r), with: .color(coat))
        context.fill(Path(roundedRect: box(24, 22, 34, 24), cornerRadius: 7 * s), with: .color(leather))
        context.stroke(Path(roundedRect: box(24, 22, 34, 24), cornerRadius: 7 * s), with: .color(.black.opacity(0.55)),
                       lineWidth: 2 * s)
        context.fill(Path(box(24, 29, 34, 4)), with: .color(.black.opacity(0.28)))
        if bell {
            glyph(&context, Load.lead, in: box(68, 40, 18, 18), color: gold)
        }
    }

    // MARK: Cartas

    /// Uma carta de carga: a cor, o desenho e o nome.
    static func card(_ context: inout GraphicsContext, _ kind: Int, in r: CGRect) {
        let shape = Path(roundedRect: r, cornerRadius: 5)
        context.fill(shape, with: .color(cargo[kind]))
        if kind == Load.lead {
            // A madrinha leva faixas de todas as cargas.
            var copy = context
            copy.clip(to: shape)
            for band in 0..<Load.cargos {
                let w = r.width / CGFloat(Load.cargos)
                copy.fill(Path(CGRect(x: r.minX + CGFloat(band) * w, y: r.minY, width: w + 0.5, height: 7)),
                          with: .color(cargo[band]))
            }
        }
        context.stroke(Path(roundedRect: r.insetBy(dx: 0.6, dy: 0.6), cornerRadius: 4.4),
                       with: .color(.black.opacity(0.4)), lineWidth: 1.2)
        let side = r.width * 0.52
        glyph(&context, kind, in: CGRect(x: r.midX - side / 2, y: r.minY + r.height * 0.4 - side / 2,
                                         width: side, height: side), color: onCargo(kind))
        let title = Text(name(kind)).font(.system(size: kind == Load.lead ? 6.6 : 7.8, weight: .bold))
            .foregroundStyle(onCargo(kind))
        context.draw(title, at: CGPoint(x: r.midX, y: r.maxY - 7.5))
    }
}

/// Uma carta desenhada no tamanho da moldura.
struct TropeadaCardArt: View {
    let kind: Int

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 36, y: size.height / 50)
            TropeadaArt.card(&context, kind, in: CGRect(x: 0, y: 0, width: 36, height: 50))
        }
    }
}

/// O sinal de um tropeiro na sua cor.
struct TropeadaSign: View {
    let seat: Int
    var side: CGFloat = 10

    var body: some View {
        TropeadaArt.sign(seat, in: CGRect(x: 0, y: 0, width: side, height: side))
            .fill(TropeadaArt.owner[seat])
            .overlay(TropeadaArt.sign(seat, in: CGRect(x: 0, y: 0, width: side, height: side))
                .stroke(TropeadaArt.ink.opacity(0.7), lineWidth: 0.7))
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}

/// A capa: serra, rio e uma tropa na trilha.
struct TropeadaArtwork: View {
    var body: some View {
        Canvas { context, size in
            let s = max(size.width / 280, size.height / 170)
            context.translateBy(x: (size.width - 280 * s) / 2, y: (size.height - 170 * s) / 2)
            context.scaleBy(x: s, y: s)
            context.fill(Path(CGRect(x: 0, y: 0, width: 280, height: 170)), with: .color(TropeadaArt.paper))
            context.fill(Path(ellipseIn: CGRect(x: 208, y: 18, width: 30, height: 30)),
                         with: .color(TropeadaArt.cargo[1].opacity(0.8)))
            for (color, peaks) in [(TropeadaArt.ridge, [(0.0, 82.0), (48, 28), (86, 66), (128, 34), (182, 88), (230, 54), (280, 86)]),
                                   (TropeadaArt.ridgeShade, [(0.0, 112.0), (36, 72), (84, 104), (150, 64), (200, 108), (246, 84), (280, 106)])] {
                var hill = Path()
                hill.move(to: CGPoint(x: 0, y: 170))
                for p in peaks { hill.addLine(to: CGPoint(x: p.0, y: p.1)) }
                hill.addLine(to: CGPoint(x: 280, y: 170))
                context.fill(hill, with: .color(color))
            }
            context.fill(Path(CGRect(x: 0, y: 116, width: 280, height: 54)), with: .color(TropeadaArt.leaf))
            var river = Path()
            river.move(to: CGPoint(x: -5, y: 158))
            river.addCurve(to: CGPoint(x: 285, y: 150), control1: CGPoint(x: 80, y: 136), control2: CGPoint(x: 170, y: 182))
            context.stroke(river, with: .color(TropeadaArt.water), lineWidth: 13)
            for i in 0..<9 {
                let x = 8 + Double(i) * 31
                context.fill(Path(roundedRect: CGRect(x: x, y: 130, width: 25, height: 8), cornerRadius: 2),
                             with: .color(TropeadaArt.cargo[i % 6]))
                context.stroke(Path(roundedRect: CGRect(x: x, y: 130, width: 25, height: 8), cornerRadius: 2),
                               with: .color(.black.opacity(0.45)), lineWidth: 0.8)
            }
            for (i, x) in [30.0, 108, 186].enumerated() {
                TropeadaArt.packMule(&context, in: CGRect(x: x, y: 72, width: 70, height: 56),
                                     coat: Color(red: 0.24, green: 0.17, blue: 0.12), bell: i == 2)
            }
        }
        .accessibilityHidden(true)
    }
}
