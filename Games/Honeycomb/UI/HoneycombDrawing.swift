import HoneycombRules
import SuiteUI
import SwiftUI

/// Onde cada hexágono fica na tela. `radius` é do meio até a ponta.
struct HexLayout {
    let radius: CGFloat
    /// Onde cai o meio da casa (0, 0).
    let origin: CGPoint

    func center(_ cell: HexCell) -> CGPoint {
        CGPoint(x: origin.x + radius * sqrt(3) * (CGFloat(cell.q) + CGFloat(cell.r) / 2),
                y: origin.y + radius * 1.5 * CGFloat(cell.r))
    }

    /// A casa debaixo de um ponto da tela.
    func cell(at point: CGPoint) -> HexCell {
        let x = (point.x - origin.x) / radius, y = (point.y - origin.y) / radius
        let q = sqrt(3) / 3 * x - y / 3, r = 2 / 3 * y
        // Arredonda nas três coordenadas do cubo e refaz a que errou mais.
        var rounded = (q: q.rounded(), r: r.rounded(), s: (-q - r).rounded())
        let off = (q: abs(rounded.q - q), r: abs(rounded.r - r), s: abs(rounded.s + q + r))
        if off.q > off.r, off.q > off.s { rounded.q = -rounded.r - rounded.s }
        else if off.r > off.s { rounded.r = -rounded.q - rounded.s }
        return HexCell(Int(rounded.q), Int(rounded.r))
    }

    /// Ponta do hexágono no ângulo dado, em graus, no sentido do relógio a partir do leste.
    func corner(_ center: CGPoint, degrees: CGFloat, reach: CGFloat = 1) -> CGPoint {
        let angle = degrees * .pi / 180
        return CGPoint(x: center.x + cos(angle) * radius * reach, y: center.y + sin(angle) * radius * reach)
    }

    func outline(_ cell: HexCell, reach: CGFloat = 1) -> Path {
        let middle = center(cell)
        var path = Path()
        for number in 0..<6 {
            let point = corner(middle, degrees: CGFloat(number) * 60 - 30, reach: reach)
            number == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        path.closeSubpath()
        return path
    }
}

enum HoneycombDrawing {
    static func color(_ terrain: Terrain) -> Color {
        switch terrain {
        case .meadow: Color(light: 0xC5DB8F, dark: 0x6F8A48)
        case .forest: Color(light: 0x5E9460, dark: 0x3C6645)
        case .village: Color(light: 0xE0B79B, dark: 0x8D6A57)
        case .field: Color(light: 0xEBCB6B, dark: 0x9C823A)
        case .lake: Color(light: 0x8FC1E0, dark: 0x3E6E92)
        }
    }

    /// Cor dos desenhos em cima do terreno.
    static func detail(_ terrain: Terrain) -> Color {
        switch terrain {
        case .meadow: Color(light: 0x8FAE55, dark: 0x9CBB6C)
        case .forest: Color(light: 0x2F5E3A, dark: 0x86B98C)
        case .village: Color(light: 0x9A4A32, dark: 0xE7BCA6)
        case .field: Color(light: 0xB08A22, dark: 0xD9BC66)
        case .lake: Color(light: 0x3F7CA8, dark: 0x9CCBEA)
        }
    }

    /// As peças, juntando num traçado só tudo o que tem a mesma cor.
    static func draw(_ tiles: [(HexCell, HexTile)], in layout: HexLayout, _ context: inout GraphicsContext) {
        var grounds = Array(repeating: Path(), count: Terrain.allCases.count)
        var details = grounds
        var borders = Path()
        var stars = Path()
        for (cell, tile) in tiles {
            let middle = layout.center(cell)
            for side in 0..<6 {
                let terrain = tile.sides[side]
                let angle = CGFloat(-60 * side)
                var sector = Path()
                sector.move(to: middle)
                sector.addLine(to: layout.corner(middle, degrees: angle - 30))
                sector.addLine(to: layout.corner(middle, degrees: angle + 30))
                sector.closeSubpath()
                grounds[terrain.rawValue].addPath(sector)
                mark(terrain, at: layout.corner(middle, degrees: angle, reach: 0.56), size: layout.radius,
                     into: &details[terrain.rawValue])
            }
            borders.addPath(layout.outline(cell))
            if tile.isPerfect {
                let size = layout.radius * 0.13
                stars.addEllipse(in: CGRect(x: middle.x - size, y: middle.y - size, width: size * 2, height: size * 2))
            }
        }
        for terrain in Terrain.allCases {
            context.fill(grounds[terrain.rawValue], with: .color(color(terrain)))
            // A campina e o lago são traços; o resto, figuras cheias.
            if terrain == .meadow || terrain == .lake || terrain == .field {
                context.stroke(details[terrain.rawValue], with: .color(detail(terrain)),
                               style: StrokeStyle(lineWidth: max(1, layout.radius * 0.05), lineCap: .round))
            } else {
                context.fill(details[terrain.rawValue], with: .color(detail(terrain)))
            }
        }
        context.stroke(borders, with: .color(Theme.cell), lineWidth: max(1, layout.radius * 0.07))
        context.fill(stars, with: .color(Theme.glow))
    }

    /// O desenho de um lado: tufo, árvore, casa, sulcos ou onda.
    private static func mark(_ terrain: Terrain, at point: CGPoint, size: CGFloat, into path: inout Path) {
        let (x, y, u) = (point.x, point.y, size)
        switch terrain {
        case .meadow:
            for offset in [-0.07, 0.07] {
                path.move(to: CGPoint(x: x + u * offset, y: y + u * 0.05))
                path.addLine(to: CGPoint(x: x + u * offset * 1.6, y: y - u * 0.05))
            }
        case .forest:
            path.move(to: CGPoint(x: x, y: y - u * 0.18))
            path.addLine(to: CGPoint(x: x + u * 0.12, y: y + u * 0.08))
            path.addLine(to: CGPoint(x: x - u * 0.12, y: y + u * 0.08))
            path.closeSubpath()
            path.addRect(CGRect(x: x - u * 0.025, y: y + u * 0.08, width: u * 0.05, height: u * 0.07))
        case .village:
            path.move(to: CGPoint(x: x - u * 0.13, y: y - u * 0.02))
            path.addLine(to: CGPoint(x: x, y: y - u * 0.15))
            path.addLine(to: CGPoint(x: x + u * 0.13, y: y - u * 0.02))
            path.addLine(to: CGPoint(x: x + u * 0.09, y: y - u * 0.02))
            path.addLine(to: CGPoint(x: x + u * 0.09, y: y + u * 0.13))
            path.addLine(to: CGPoint(x: x - u * 0.09, y: y + u * 0.13))
            path.addLine(to: CGPoint(x: x - u * 0.09, y: y - u * 0.02))
            path.closeSubpath()
        case .field:
            for offset in [-0.09, 0, 0.09] {
                path.move(to: CGPoint(x: x - u * 0.1, y: y + u * offset + u * 0.03))
                path.addLine(to: CGPoint(x: x + u * 0.1, y: y + u * offset - u * 0.03))
            }
        case .lake:
            path.move(to: CGPoint(x: x - u * 0.13, y: y))
            path.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - u * 0.065, y: y - u * 0.09))
            path.addQuadCurve(to: CGPoint(x: x + u * 0.13, y: y), control: CGPoint(x: x + u * 0.065, y: y + u * 0.09))
        }
    }

    /// A peça como ficaria na casa e quanto ela renderia.
    static func preview(
        _ tile: HexTile, at cell: HexCell, gain: Int, in layout: HexLayout, _ context: inout GraphicsContext
    ) {
        var ghost = context
        ghost.opacity = 0.85
        draw([(cell, tile)], in: layout, &ghost)
        context.stroke(layout.outline(cell), with: .color(Theme.selection), lineWidth: max(2, layout.radius * 0.1))
        let text = context.resolve(
            Text("+\(gain)")
                .font(.system(size: max(12, layout.radius * 0.45), weight: .bold, design: .rounded))
                .foregroundStyle(Theme.ink))
        let size = text.measure(in: CGSize(width: 200, height: 100))
        let middle = layout.center(cell)
        // Acima da peça, mas nunca além da borda de cima do campo.
        let above = CGPoint(x: middle.x, y: max(size.height / 2 + 4, middle.y - layout.radius * 1.15))
        context.fill(
            Path(roundedRect: CGRect(x: above.x - size.width / 2 - 8, y: above.y - size.height / 2 - 3,
                                     width: size.width + 16, height: size.height + 6), cornerRadius: 9),
            with: .color(Theme.cell))
        context.draw(text, at: above)
    }

    /// Uma etiqueta redonda com o quanto falta de um pedido.
    static func badge(_ text: String, terrain: Terrain, at point: CGPoint, size: CGFloat,
                      _ context: inout GraphicsContext) {
        let label = context.resolve(Text(text).font(.system(size: size * 0.34, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.ink))
        // "12/25" é mais largo que "5": a etiqueta acompanha o texto.
        let width = max(size * 0.92, label.measure(in: CGSize(width: 999, height: 999)).width + size * 0.36)
        let box = CGRect(x: point.x - width / 2, y: point.y - size * 0.28, width: width, height: size * 0.56)
        let shape = Path(roundedRect: box, cornerRadius: size * 0.28)
        context.fill(shape, with: .color(Theme.cell))
        context.stroke(shape, with: .color(detail(terrain)), lineWidth: max(1.5, size * 0.09))
        context.draw(label, at: point)
    }
}

/// Uma peça sozinha, para mostrar a da vez e a seguinte.
struct HexTileView: View {
    let tile: HexTile

    var body: some View {
        Canvas { context, size in
            let radius = min(size.width / sqrt(3), size.height / 2)
            let layout = HexLayout(radius: radius, origin: CGPoint(x: size.width / 2, y: size.height / 2))
            HoneycombDrawing.draw([(HexCell(0, 0), tile)], in: layout, &context)
            if let quest = tile.quest {
                HoneycombDrawing.badge("\(quest.target)", terrain: quest.terrain,
                                       at: layout.center(HexCell(0, 0)), size: radius * 0.8, &context)
            }
        }
    }
}
