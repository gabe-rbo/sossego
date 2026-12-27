import CanteiroRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Uma das quatro flores. A cor nunca é a única pista: cada uma tem um desenho próprio.
struct CanteiroFlower {
    let name: String
    let fill: Color
    let edge: Color
    let petal: Color
    let heart: Color

    static let all: [CanteiroFlower] = [
        CanteiroFlower(name: "Lavanda", fill: Color(light: 0x8C74C6, dark: 0x6F5AA8),
                       edge: Color(light: 0x4F3B86, dark: 0xC3B2F0), petal: Color(light: 0xF4EFFF, dark: 0xE6DCFF),
                       heart: Color(light: 0x3F6E4A, dark: 0xA9D6A0)),
        CanteiroFlower(name: "Calêndula", fill: Color(light: 0xEE9A35, dark: 0xB5691C),
                       edge: Color(light: 0x8A4C0C, dark: 0xFFC978), petal: Color(light: 0xFFF2BF, dark: 0xFFE59C),
                       heart: Color(light: 0x6B3410, dark: 0x4A230A)),
        CanteiroFlower(name: "Tulipa", fill: Color(light: 0xC94570, dark: 0x97304F),
                       edge: Color(light: 0x7C1E3E, dark: 0xF59AB6), petal: Color(light: 0xFFE4EC, dark: 0xFFD3E0),
                       heart: Color(light: 0xD5F0B8, dark: 0xB9DC9A)),
        CanteiroFlower(name: "Margarida", fill: Color(light: 0x5C9270, dark: 0x38654A),
                       edge: Color(light: 0x2E5540, dark: 0x9FD4B2), petal: Color(light: 0xFFFFFF, dark: 0xF0F2EA),
                       heart: Color(light: 0xF5C73A, dark: 0xE3B230)),
    ]

    /// O desenho da flor dentro de um quadrado.
    func drawMotif(_ context: inout GraphicsContext, in rect: CGRect, color number: Int) {
        let side = rect.width
        let center = CGPoint(x: rect.midX, y: rect.midY)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * side, y: rect.minY + y * side) }
        func dot(_ at: CGPoint, _ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: at.x - radius * side, y: at.y - radius * side,
                                   width: 2 * radius * side, height: 2 * radius * side))
        }
        switch number {
        case 0:
            // Lavanda: uma espiga com o cabo embaixo.
            var stem = Path()
            stem.move(to: point(0.5, 0.45))
            stem.addLine(to: point(0.5, 0.86))
            context.stroke(stem, with: .color(heart), lineWidth: max(1, side * 0.07))
            var buds = dot(point(0.5, 0.2), 0.09)
            for y in [0.34, 0.5] {
                buds.addPath(dot(point(0.37, y), 0.095))
                buds.addPath(dot(point(0.63, y), 0.095))
            }
            context.fill(buds, with: .color(petal))
        case 1:
            // Calêndula: estrela de oito pontas.
            var star = Path()
            for tip in 0..<16 {
                let angle = CGFloat(tip) * .pi / 8
                let radius = side * (tip.isMultiple(of: 2) ? 0.36 : 0.2)
                let at = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                if tip == 0 { star.move(to: at) } else { star.addLine(to: at) }
            }
            star.closeSubpath()
            context.fill(star, with: .color(petal))
            context.fill(dot(center, 0.11), with: .color(heart))
        case 2:
            // Tulipa: a taça de três pontas sobre o cabo e duas folhas.
            var leaves = Path()
            leaves.move(to: point(0.5, 0.86))
            leaves.addQuadCurve(to: point(0.22, 0.6), control: point(0.24, 0.82))
            leaves.addQuadCurve(to: point(0.5, 0.86), control: point(0.46, 0.64))
            leaves.addQuadCurve(to: point(0.78, 0.6), control: point(0.76, 0.82))
            leaves.addQuadCurve(to: point(0.5, 0.86), control: point(0.54, 0.64))
            context.fill(leaves, with: .color(heart))
            var cup = Path()
            cup.move(to: point(0.27, 0.16))
            cup.addLine(to: point(0.4, 0.32))
            cup.addLine(to: point(0.5, 0.13))
            cup.addLine(to: point(0.6, 0.32))
            cup.addLine(to: point(0.73, 0.16))
            cup.addCurve(to: point(0.5, 0.68), control1: point(0.8, 0.5), control2: point(0.7, 0.68))
            cup.addCurve(to: point(0.27, 0.16), control1: point(0.3, 0.68), control2: point(0.2, 0.5))
            context.fill(cup, with: .color(petal))
        default:
            // Margarida: cinco pétalas redondas.
            var petals = Path()
            for tip in 0..<5 {
                let angle = CGFloat(tip) * 2 * .pi / 5 - .pi / 2
                petals.addPath(dot(CGPoint(x: center.x + cos(angle) * side * 0.22,
                                           y: center.y + sin(angle) * side * 0.22), 0.145))
            }
            context.fill(petals, with: .color(petal))
            context.fill(dot(center, 0.12), with: .color(heart))
        }
    }
}

enum CanteiroStyle {
    static let soil = Color(light: 0xE4D7BF, dark: 0x2F2822)
    static let furrow = Color(light: 0xCBB999, dark: 0x473C32)
    static let frame = Color(light: 0x8A7150, dark: 0x6A5540)

    /// O contorno dos quadrados de um canteiro, só onde o vizinho não é dele. Fica do lado de dentro, para dois
    /// canteiros encostados mostrarem cada um o seu.
    static func outline(_ points: [GridPoint], cell: CGFloat, inset: CGFloat) -> Path {
        let set = Set(points)
        var path = Path()
        for point in points {
            let box = CGRect(x: CGFloat(point.column) * cell, y: CGFloat(point.row) * cell, width: cell, height: cell)
            func has(_ row: Int, _ column: Int) -> Bool { set.contains(GridPoint(point.row + row, point.column + column)) }
            // Nas pontas, o traço recua onde o canteiro acaba e avança onde ele continua.
            func end(_ side: (Int, Int), _ turn: (Int, Int)) -> CGFloat {
                if !has(side.0, side.1) { return inset }
                return has(side.0 + turn.0, side.1 + turn.1) ? -inset : 0
            }
            for (out, along) in [((-1, 0), (0, 1)), ((1, 0), (0, 1)), ((0, -1), (1, 0)), ((0, 1), (1, 0))] {
                guard !has(out.0, out.1) else { continue }
                let low = end((-along.0, -along.1), out), high = end(along, out)
                if out.0 != 0 {
                    let y = out.0 < 0 ? box.minY + inset : box.maxY - inset
                    path.move(to: CGPoint(x: box.minX + low, y: y))
                    path.addLine(to: CGPoint(x: box.maxX - high, y: y))
                } else {
                    let x = out.1 < 0 ? box.minX + inset : box.maxX - inset
                    path.move(to: CGPoint(x: x, y: box.minY + low))
                    path.addLine(to: CGPoint(x: x, y: box.maxY - high))
                }
            }
        }
        return path
    }

    static func rect(_ point: GridPoint, _ cell: CGFloat) -> CGRect {
        CGRect(x: CGFloat(point.column) * cell, y: CGFloat(point.row) * cell, width: cell, height: cell)
    }

    /// Um canteiro inteiro: terra da cor, uma flor por quadrado e o contorno em volta.
    static func drawBed(_ context: inout GraphicsContext, _ points: [GridPoint], color: Int, cell: CGFloat) {
        let flower = CanteiroFlower.all[color]
        var body = Path()
        for point in points { body.addRect(rect(point, cell)) }
        context.fill(body, with: .color(flower.fill))
        for point in points { flower.drawMotif(&context, in: rect(point, cell), color: color) }
        let width = max(1, cell * 0.09)
        context.stroke(outline(points, cell: cell, inset: width / 2), with: .color(flower.edge),
                       style: StrokeStyle(lineWidth: width, lineCap: .square))
    }
}

/// A flor sozinha, para o resumo dos jardineiros.
struct CanteiroSwatch: View {
    let color: Int
    var size: CGFloat = 22

    var body: some View {
        Canvas { context, _ in CanteiroStyle.drawBed(&context, [GridPoint(0, 0)], color: color, cell: size) }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct CanteiroArtwork: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(CanteiroStyle.soil))
            let cell = size.height / 6.4
            let columns = Int((size.width / cell).rounded(.up)) + 1
            let left = (size.width - CGFloat(columns) * cell) / 2, top = (size.height - 6 * cell) / 2
            context.translateBy(x: left, y: top)
            var lines = Path()
            for row in -1...7 {
                lines.move(to: CGPoint(x: 0, y: CGFloat(row) * cell))
                lines.addLine(to: CGPoint(x: CGFloat(columns) * cell, y: CGFloat(row) * cell))
            }
            for column in 0...columns {
                lines.move(to: CGPoint(x: CGFloat(column) * cell, y: -cell))
                lines.addLine(to: CGPoint(x: CGFloat(column) * cell, y: 7 * cell))
            }
            context.stroke(lines, with: .color(CanteiroStyle.furrow), lineWidth: 1)
            // Contados a partir do meio do cartão.
            let middle = columns / 2
            let beds: [(Int, [(Int, Int)])] = [
                (0, [(0, -5), (1, -5), (2, -5), (2, -4), (2, -3)]),
                (1, [(3, -2), (3, -1), (4, -1), (4, 0), (5, 0)]),
                (2, [(1, -1), (1, 0), (2, 0), (1, 1), (0, 1)]),
                (3, [(3, 2), (2, 2), (2, 3), (2, 4), (3, 3)]),
                (0, [(3, -6), (4, -6), (4, -5), (5, -5)]),
                (1, [(0, 3), (0, 4), (1, 4), (0, 5)]),
                (2, [(4, 4), (4, 5), (5, 5)]),
            ]
            for (color, shape) in beds {
                CanteiroStyle.drawBed(&context, shape.map { GridPoint($0.0, $0.1 + middle) }, color: color, cell: cell)
            }
        }
    }
}
