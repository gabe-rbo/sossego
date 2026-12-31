import NascenteRules
import SuiteUI
import SwiftUI

/// Cores e desenhos do mapa.
enum NascenteStyle {
    static let backdrop = Color(light: 0xEFEADD, dark: 0x191A1C)
    static let panel = Color(light: 0xFBF8F0, dark: 0x27292D)
    static let fog = Color(light: 0xE3DDCE, dark: 0x232427)
    static let fogMark = Color(light: 0xD2CAB7, dark: 0x303236)
    static let ink = Color(light: 0x2E2A22, dark: 0xF1EDE3)
    static let leaf = Color(light: 0x3E7747, dark: 0x5C8F62)
    static let rock = Color(light: 0x867B72, dark: 0x8F8983)
    static let peak = Color(light: 0xF6F2EC, dark: 0xD8D5D0)
    static let earth = Color(light: 0x8A5B22, dark: 0xD0A860)
    static let grain = Color(light: 0xE3B23C, dark: 0xB88A2C)
    static let berry = Color(light: 0xBE2F39, dark: 0xF0757B)
    static let metal = Color(light: 0xD9731A, dark: 0xF59A45)
    static let spring = Color(light: 0x1F6FC4, dark: 0x7DB9F5)
    static let road = Color(light: 0xA9834F, dark: 0xB59467)
    static let target = Color(light: 0xC1271A, dark: 0xFF7A6B)

    static func ground(_ terrain: Terrain) -> Color {
        switch terrain {
        case .unknown: fog
        case .field: Color(light: 0xD6E0A3, dark: 0x4A5A38)
        case .wood: Color(light: 0xA2C78E, dark: 0x2E4A33)
        case .hill: Color(light: 0xCBC3B8, dark: 0x57534F)
        case .water: Color(light: 0xA3D0E2, dark: 0x24435A)
        }
    }

    /// A cor de cada lugar, e a do desenho por cima dela.
    static let peoples = [
        Color(light: 0x1F4F9C, dark: 0x82AEFF), Color(light: 0xA8321C, dark: 0xFF9079), Color(light: 0x6A2F91, dark: 0xD5A3FA), Color(light: 0x2A2A2E, dark: 0xF2EBD9),
    ]
    static let onPeople = Color(light: 0xFFFFFF, dark: 0x17181A)
    static let nobody = Color(light: 0x7C7466, dark: 0xA9A294)

    static func people(_ seat: Int) -> Color { seat < 0 ? nobody : peoples[seat] }

    /// Círculo, quadrado, losango e escudo: a forma repete a informação da cor.
    static func token(_ seat: Int, _ center: CGPoint, _ radius: CGFloat) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: center.x + x * radius, y: center.y + y * radius) }
        var path = Path()
        switch seat {
        case 1: return Path(roundedRect: CGRect(x: center.x - radius * 0.9, y: center.y - radius * 0.9, width: radius * 1.8, height: radius * 1.8), cornerRadius: radius * 0.25)
        case 2: path.addLines([at(0, -1.22), at(1.22, 0), at(0, 1.22), at(-1.22, 0)])
        case 3:
            path.move(to: at(-0.95, -0.95))
            path.addLine(to: at(0.95, -0.95))
            path.addLine(to: at(0.95, 0.15))
            path.addQuadCurve(to: at(0, 1.2), control: at(0.9, 0.85))
            path.addQuadCurve(to: at(-0.95, 0.15), control: at(-0.9, 0.85))
        default: return Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
        }
        path.closeSubpath()
        return path
    }

    /// A figura de uma tropa, em um quadrado de lado 2.
    static func drawFigure(_ context: GraphicsContext, _ kind: UnitKind, at center: CGPoint, size: CGFloat, color: Color) {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: center.x + x * size, y: center.y + y * size) }
        let pen = StrokeStyle(lineWidth: max(1, size * 0.24), lineCap: .round, lineJoin: .round), ink = GraphicsContext.Shading.color(color)
        var line = Path(), solid = Path()
        switch kind {
        case .scout: // um olho
            line.move(to: at(-0.95, 0))
            line.addQuadCurve(to: at(0.95, 0), control: at(0, -1.15))
            line.addQuadCurve(to: at(-0.95, 0), control: at(0, 1.15))
            solid.addEllipse(in: CGRect(x: center.x - size * 0.3, y: center.y - size * 0.3, width: size * 0.6, height: size * 0.6))
        case .spear:
            line.move(to: at(-0.7, 0.8))
            line.addLine(to: at(0.35, -0.4))
            solid.addLines([at(0.85, -0.95), at(0.7, -0.1), at(0.05, -0.65)])
            solid.closeSubpath()
        case .archer:
            line.move(to: at(-0.15, -0.95))
            line.addQuadCurve(to: at(-0.15, 0.95), control: at(1.05, 0))
            line.addLine(to: at(-0.15, -0.95))
            line.move(to: at(-0.9, 0))
            line.addLine(to: at(0.85, 0))
        case .rider: // uma ferradura
            line.move(to: at(-0.5, 0.85))
            line.addCurve(to: at(0.5, 0.85), control1: at(-1.5, -1.35), control2: at(1.5, -1.35))
        case .engine: // a haste sobre o cavalete
            line.move(to: at(-0.6, 0.9))
            line.addLine(to: at(0, 0))
            line.addLine(to: at(0.6, 0.9))
            line.move(to: at(-0.85, 0.35))
            line.addLine(to: at(0.6, -0.5))
            solid.addEllipse(in: CGRect(x: center.x + size * 0.38, y: center.y - size * 0.98, width: size * 0.62, height: size * 0.62))
        case .guardian:
            solid.move(to: at(-0.75, -0.8))
            solid.addLine(to: at(0.75, -0.8))
            solid.addLine(to: at(0.75, 0.1))
            solid.addQuadCurve(to: at(0, 0.95), control: at(0.7, 0.65))
            solid.addQuadCurve(to: at(-0.75, 0.1), control: at(-0.7, 0.65))
            solid.closeSubpath()
        }
        context.stroke(line, with: ink, style: pen)
        context.fill(solid, with: ink)
    }

    static func drawPiece(_ context: GraphicsContext, _ kind: UnitKind, _ seat: Int, at center: CGPoint, radius: CGFloat) {
        let shape = token(seat, center, radius)
        context.fill(shape, with: .color(people(seat)))
        context.stroke(shape, with: .color(onPeople), lineWidth: max(1, radius * 0.12))
        drawFigure(context, kind, at: center, size: radius * 0.6, color: onPeople)
    }

    static func drawTroop(_ context: GraphicsContext, _ troop: Troop, at center: CGPoint, radius: CGFloat, isSpent: Bool) {
        var faded = context
        if isSpent { faded.opacity = 0.62 }
        drawPiece(faded, troop.kind, troop.owner, at: center, radius: radius)
        guard troop.health < UnitKind.health else { return }
        let bar = CGRect(x: center.x - radius * 0.95, y: center.y + radius * 1.02, width: radius * 1.9, height: max(2.5, radius * 0.34)), share = Double(troop.health) / Double(UnitKind.health)
        context.fill(Path(bar.insetBy(dx: -0.8, dy: -0.8)), with: .color(.black))
        context.fill(Path(CGRect(x: bar.minX, y: bar.minY, width: bar.width * share, height: bar.height)), with: .color(share > 0.6 ? .green : share > 0.35 ? .yellow : .red))
    }

    /// A casa de uma vila. Estrela é a capital, e o anel é a muralha.
    static func drawVillage(_ context: GraphicsContext, _ village: Village, at center: CGPoint, unit: CGFloat, isOccupied: Bool) {
        drawVillage(context, owner: village.owner, level: village.level, isCapital: village.isCapital, hasWall: village.hasWall, at: center, unit: unit, isOccupied: isOccupied)
    }

    static func drawVillage(_ context: GraphicsContext, owner: Int, level: Int, isCapital: Bool = false, hasWall: Bool = false, at center: CGPoint, unit: CGFloat, isOccupied: Bool = false) {
        // Com uma tropa dentro, a casa sobe para o canto e a tropa fica no outro.
        let color = people(owner), wide = (isOccupied ? 0.46 : 0.58) * unit, tall = wide / 0.58
        let middle = center.x - (isOccupied ? 0.3 : 0) * unit, y = center.y - (isOccupied ? 0.24 : 0.08) * unit
        if hasWall {
            context.stroke(Path(ellipseIn: CGRect(x: center.x - unit * 0.78, y: center.y - unit * 0.78, width: unit * 1.56, height: unit * 1.56)), with: .color(rock), style: StrokeStyle(lineWidth: unit * 0.17, dash: [unit * 0.22, unit * 0.09]))
        }
        var house = Path()
        house.addLines([
            CGPoint(x: middle - wide, y: y), CGPoint(x: middle, y: y - 0.52 * tall), CGPoint(x: middle + wide, y: y), CGPoint(x: middle + wide * 0.78, y: y),
            CGPoint(x: middle + wide * 0.78, y: y + 0.44 * tall), CGPoint(x: middle - wide * 0.78, y: y + 0.44 * tall), CGPoint(x: middle - wide * 0.78, y: y),
        ])
        house.closeSubpath()
        context.fill(house, with: .color(color))
        context.stroke(house, with: .color(onPeople), lineWidth: 0.8)
        if isCapital { drawSymbol(context, "star.fill", at: CGPoint(x: middle, y: y + 0.12 * tall), size: 0.42 * tall, color: onPeople) }
        for index in 0..<level {
            // Em uma linha embaixo da casa ou, com a tropa ali, em duas colunas ao lado dela.
            let x = isOccupied ? center.x - (0.66 - 0.25 * CGFloat(index / 3)) * unit : center.x + (CGFloat(index) - CGFloat(level - 1) / 2) * 0.27 * unit
            let y = isOccupied ? center.y + (0.12 + 0.25 * CGFloat(index % 3)) * unit : center.y + 0.6 * unit
            context.fill(Path(ellipseIn: CGRect(x: x - 0.105 * unit, y: y, width: 0.21 * unit, height: 0.21 * unit)), with: .color(color))
        }
    }

    static func drawSymbol(_ context: GraphicsContext, _ name: String, at center: CGPoint, size: CGFloat, color: Color) {
        var image = context.resolve(Image(systemName: name))
        image.shading = .color(color)
        let scale = size / max(image.size.width, image.size.height), width = image.size.width * scale, height = image.size.height * scale
        context.draw(image, in: CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height))
    }

    /// O que há em uma casa, sem vilas nem tropas. O chão e as estradas vêm antes, por baixo.
    static func drawLand(_ context: GraphicsContext, _ terrain: Terrain, _ goods: Goods, _ work: Work?, at p: CGPoint, unit s: CGFloat) {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: p.x + x * s, y: p.y + y * s) }
        func shape(_ points: [CGPoint]) -> Path {
            var path = Path()
            path.addLines(points)
            path.closeSubpath()
            return path
        }
        switch terrain {
        case .unknown: context.fill(Path(ellipseIn: CGRect(x: p.x - 1, y: p.y - 1, width: 2, height: 2)), with: .color(fogMark))
        case .wood where work == nil:
            for (x, y) in [(-0.4, 0.02), (0.4, 0.02), (0, -0.42)] as [(CGFloat, CGFloat)] {
                context.fill(shape([at(x, y - 0.33), at(x + 0.25, y + 0.19), at(x - 0.25, y + 0.19)]), with: .color(leaf))
            }
        case .hill:
            context.fill(shape([at(-0.66, 0.32), at(-0.14, -0.55), at(0.14, -0.12), at(0.32, -0.34), at(0.7, 0.32)]), with: .color(rock))
            context.fill(shape([at(-0.14, -0.55), at(0.02, -0.29), at(-0.14, -0.2), at(-0.3, -0.29)]), with: .color(peak))
        default: break
        }
        switch goods {
        case .none: break
        case .fruit:
            for (x, y) in [(-0.22, 0.14), (0.24, 0.16), (0.02, -0.2)] as [(CGFloat, CGFloat)] { context.fill(Path(ellipseIn: CGRect(x: p.x + (x - 0.2) * s, y: p.y + (y - 0.2) * s, width: 0.4 * s, height: 0.4 * s)), with: .color(berry)) }
        case .game: drawSymbol(context, "pawprint.fill", at: at(0, 0.5), size: 0.55 * s, color: ink)
        case .fish: drawSymbol(context, "fish.fill", at: p, size: 0.85 * s, color: ink.opacity(0.75))
        case .soil:
            for row in -1...1 {
                var line = Path()
                line.move(to: at(-0.5, CGFloat(row) * 0.29))
                line.addQuadCurve(to: at(0, CGFloat(row) * 0.29), control: at(-0.25, CGFloat(row) * 0.29 - 0.14))
                line.addQuadCurve(to: at(0.5, CGFloat(row) * 0.29), control: at(0.25, CGFloat(row) * 0.29 + 0.14))
                context.stroke(line, with: .color(earth), lineWidth: max(1.2, s * 0.09))
            }
        case .ore: context.fill(shape([at(0, 0.16), at(0.24, 0.44), at(0, 0.72), at(-0.24, 0.44)]), with: .color(metal))
        case .spring:
            context.stroke(Path(ellipseIn: CGRect(x: p.x - 0.66 * s, y: p.y + 0.16 * s, width: 1.32 * s, height: 0.5 * s)), with: .color(spring), lineWidth: max(1, s * 0.08))
            drawSymbol(context, "drop.fill", at: at(0, -0.06), size: 0.92 * s, color: spring)
        }
        switch work {
        case .farm:
            context.fill(Path(roundedRect: CGRect(x: p.x - 0.55 * s, y: p.y - 0.45 * s, width: 1.1 * s, height: 0.9 * s), cornerRadius: 0.1 * s), with: .color(grain))
            for column in -1...1 {
                var line = Path()
                line.move(to: at(CGFloat(column) * 0.3, -0.35))
                line.addLine(to: at(CGFloat(column) * 0.3, 0.35))
                context.stroke(line, with: .color(Color(light: 0x7A5312, dark: 0x3C2A0C)), lineWidth: max(1, s * 0.08))
            }
        case .mine:
            var mouth = Path()
            mouth.move(to: at(-0.3, 0.62))
            mouth.addLine(to: at(-0.3, 0.3))
            mouth.addArc(center: at(0, 0.3), radius: 0.3 * s, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            mouth.addLine(to: at(0.3, 0.62))
            mouth.closeSubpath()
            context.fill(mouth, with: .color(Color(light: 0x2B2622, dark: 0x100F0E)))
            context.stroke(mouth, with: .color(metal), lineWidth: max(1.2, s * 0.1))
        case .market:
            context.fill(Path(CGRect(x: p.x - 0.42 * s, y: p.y - 0.05 * s, width: 0.84 * s, height: 0.5 * s)), with: .color(peak))
            for stripe in 0..<4 {
                let x = -0.6 + CGFloat(stripe) * 0.3
                context.fill(shape([at(x * 0.8, -0.45), at((x + 0.3) * 0.8, -0.45), at(x + 0.3, 0), at(x, 0)]), with: .color(stripe % 2 == 0 ? berry : peak))
            }
            context.stroke(Path(CGRect(x: p.x - 0.42 * s, y: p.y, width: 0.84 * s, height: 0.45 * s)), with: .color(ink.opacity(0.6)), lineWidth: 1)
        default: break
        }
    }
}
