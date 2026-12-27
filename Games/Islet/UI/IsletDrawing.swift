import IsletRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Desenha a ilha e as obras. `unit` é o lado de uma casa.
struct IsletDrawing {
    let unit: CGFloat

    static func color(_ ground: Ground) -> Color {
        switch ground {
        case .sea: Color(light: 0x9DC9E2, dark: 0x1F4560)
        case .sand: Color(light: 0xEEDDAE, dark: 0x8A7A52)
        case .grass: Color(light: 0xB7D684, dark: 0x58763C)
        case .woods: Color(light: 0xA3C876, dark: 0x4E6B36)
        case .rock: Color(light: 0xC4C2BC, dark: 0x6B6A66)
        }
    }

    static let tree = Color(light: 0x3F7A45, dark: 0x8FC48C)
    static let stone = Color(light: 0x8F8C85, dark: 0x9C9A93)
    static let wall = Color(light: 0xFBF4E6, dark: 0xE3D9C4)
    static let roof = Color(light: 0xB9513B, dark: 0xD8765C)
    static let timber = Color(light: 0x8A5A3B, dark: 0xB98760)
    static let crop = Color(light: 0xC89A2E, dark: 0xE4BE57)
    static let water = Color(light: 0x3F7CA8, dark: 0x9CCBEA)

    var size: CGSize {
        CGSize(width: unit * CGFloat(IsletState.size.columns), height: unit * CGFloat(IsletState.size.rows))
    }

    func rect(_ point: GridPoint) -> CGRect {
        CGRect(x: CGFloat(point.column) * unit, y: CGFloat(point.row) * unit, width: unit, height: unit)
    }

    func drawGround(_ grounds: [Ground], _ context: inout GraphicsContext) {
        context.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: unit * 0.5),
                     with: .color(Self.color(.sea)))
        var lands: [Ground: Path] = [:]
        var trees = Path(), stones = Path()
        for point in IsletState.size.points {
            let ground = grounds[IsletState.size.index(point)]
            guard ground != .sea else { continue }
            let cell = rect(point)
            // Um pouco maior que a casa, para as vizinhas se unirem numa ilha só.
            lands[ground, default: Path()].addRoundedRect(
                in: cell.insetBy(dx: -unit * 0.04, dy: -unit * 0.04),
                cornerSize: CGSize(width: unit * 0.22, height: unit * 0.22))
            if ground == .woods {
                for (x, y) in [(0.3, 0.42), (0.68, 0.34), (0.52, 0.72)] {
                    tree(at: CGPoint(x: cell.minX + unit * x, y: cell.minY + unit * y), into: &trees)
                }
            }
            if ground == .rock {
                for (x, y, size) in [(0.34, 0.66, 0.26), (0.66, 0.44, 0.2), (0.7, 0.76, 0.14)] {
                    let center = CGPoint(x: cell.minX + unit * x, y: cell.minY + unit * y)
                    stones.move(to: CGPoint(x: center.x - unit * size, y: center.y + unit * size * 0.5))
                    stones.addLine(to: CGPoint(x: center.x - unit * size * 0.3, y: center.y - unit * size * 0.8))
                    stones.addLine(to: CGPoint(x: center.x + unit * size * 0.6, y: center.y - unit * size * 0.4))
                    stones.addLine(to: CGPoint(x: center.x + unit * size, y: center.y + unit * size * 0.5))
                    stones.closeSubpath()
                }
            }
        }
        for ground in [Ground.sand, .grass, .woods, .rock] {
            if let path = lands[ground] { context.fill(path, with: .color(Self.color(ground))) }
        }
        context.fill(trees, with: .color(Self.tree))
        context.fill(stones, with: .color(Self.stone))
    }

    private func tree(at center: CGPoint, into path: inout Path) {
        path.move(to: CGPoint(x: center.x, y: center.y - unit * 0.22))
        path.addLine(to: CGPoint(x: center.x + unit * 0.15, y: center.y + unit * 0.1))
        path.addLine(to: CGPoint(x: center.x - unit * 0.15, y: center.y + unit * 0.1))
        path.closeSubpath()
        path.addRect(CGRect(x: center.x - unit * 0.03, y: center.y + unit * 0.1,
                            width: unit * 0.06, height: unit * 0.08))
    }

    /// Uma obra, centrada numa casa que começa em `cell`.
    func draw(_ building: Building, in cell: CGRect, _ context: inout GraphicsContext) {
        let u = cell.width
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: cell.minX + u * x, y: cell.minY + u * y) }
        func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect {
            CGRect(x: cell.minX + u * x, y: cell.minY + u * y, width: u * width, height: u * height)
        }
        func shape(_ points: [(Double, Double)]) -> Path {
            var path = Path()
            path.addLines(points.map { at($0.0, $0.1) })
            path.closeSubpath()
            return path
        }
        func line(_ from: (Double, Double), _ to: (Double, Double), _ color: Color, _ width: Double) {
            var path = Path()
            path.move(to: at(from.0, from.1))
            path.addLine(to: at(to.0, to.1))
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: u * width, lineCap: .round))
        }
        switch building {
        case .house:
            context.fill(Path(box(0.26, 0.48, 0.48, 0.34)), with: .color(Self.wall))
            context.fill(shape([(0.18, 0.5), (0.5, 0.2), (0.82, 0.5)]), with: .color(Self.roof))
            context.fill(Path(box(0.44, 0.62, 0.13, 0.2)), with: .color(Self.timber))
        case .farm:
            context.fill(Path(roundedRect: box(0.14, 0.2, 0.72, 0.62), cornerRadius: u * 0.08),
                         with: .color(Self.timber.opacity(0.55)))
            for y in [0.33, 0.51, 0.69] { line((0.22, y), (0.78, y), Self.crop, 0.09) }
        case .mill:
            context.fill(shape([(0.36, 0.86), (0.42, 0.4), (0.58, 0.4), (0.64, 0.86)]), with: .color(Self.wall))
            context.fill(shape([(0.4, 0.42), (0.5, 0.28), (0.6, 0.42)]), with: .color(Self.roof))
            for (x, y) in [(0.78, 0.14), (0.78, 0.62), (0.22, 0.62), (0.22, 0.14)] {
                line((0.5, 0.38), (x, y), Self.timber, 0.07)
            }
        case .sawmill:
            context.fill(Path(box(0.14, 0.42, 0.44, 0.38)), with: .color(Self.timber))
            context.fill(shape([(0.08, 0.44), (0.36, 0.24), (0.64, 0.44)]), with: .color(Self.stone))
            for (x, y) in [(0.7, 0.72), (0.86, 0.72), (0.78, 0.58)] {
                context.fill(Path(ellipseIn: box(x - 0.08, y - 0.08, 0.16, 0.16)), with: .color(Self.crop))
                context.stroke(Path(ellipseIn: box(x - 0.08, y - 0.08, 0.16, 0.16)), with: .color(Self.timber),
                               lineWidth: u * 0.03)
            }
        case .quarry:
            context.fill(shape([(0.12, 0.84), (0.12, 0.62), (0.34, 0.62), (0.34, 0.46), (0.56, 0.46), (0.56, 0.84)]),
                         with: .color(Self.wall))
            context.stroke(shape([(0.12, 0.84), (0.12, 0.62), (0.34, 0.62), (0.34, 0.46), (0.56, 0.46),
                                  (0.56, 0.84)]), with: .color(Self.stone), lineWidth: u * 0.04)
            line((0.86, 0.82), (0.66, 0.3), Self.timber, 0.07)
            line((0.52, 0.34), (0.8, 0.22), Theme.block, 0.08)
        case .fishery:
            for x in [0.3, 0.5, 0.7] { line((x, 0.6), (x, 0.86), Self.timber, 0.06) }
            context.fill(Path(box(0.24, 0.42, 0.52, 0.22)), with: .color(Self.wall))
            context.fill(shape([(0.18, 0.44), (0.5, 0.22), (0.82, 0.44)]), with: .color(Self.water))
            line((0.16, 0.9), (0.38, 0.9), Self.water, 0.05)
            line((0.6, 0.9), (0.84, 0.9), Self.water, 0.05)
        case .market:
            for x in [0.2, 0.8] { line((x, 0.4), (x, 0.84), Self.timber, 0.07) }
            context.fill(Path(box(0.2, 0.64, 0.6, 0.12)), with: .color(Self.timber))
            for number in 0..<4 {
                let x = 0.12 + Double(number) * 0.19
                context.fill(shape([(x, 0.46), (x + 0.04, 0.24), (x + 0.23, 0.24), (x + 0.19, 0.46)]),
                             with: .color(number.isMultiple(of: 2) ? Self.roof : Self.wall))
            }
            for x in [0.36, 0.5, 0.64] {
                context.fill(Path(ellipseIn: box(x - 0.06, 0.54, 0.12, 0.12)), with: .color(Self.crop))
            }
        }
    }

    func drawBuildings(_ buildings: [Building?], _ context: inout GraphicsContext) {
        for point in IsletState.size.points {
            if let building = buildings[IsletState.size.index(point)] { draw(building, in: rect(point), &context) }
        }
    }

    /// A obra como ficaria em `cursor`, a área que ela enxerga e a conta.
    func drawPreview(
        _ building: Building, at cursor: GridPoint, in state: IsletState, _ context: inout GraphicsContext
    ) {
        let value = IsletRules.value(of: building, at: cursor, in: state)
        let cell = rect(cursor)
        let reach = CGFloat(IsletRules.reach) * unit
        context.stroke(Path(roundedRect: cell.insetBy(dx: -reach, dy: -reach), cornerRadius: unit * 0.3),
                       with: .color(Theme.selection.opacity(0.7)),
                       style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        var ghost = context
        ghost.opacity = 0.8
        draw(building, in: cell, &ghost)
        context.stroke(Path(roundedRect: cell, cornerRadius: unit * 0.2), with: .color(Theme.selection),
                       lineWidth: 2)
        // Cada parcela no pé da sua casa, e o total no pé da casa apontada: assim não se cobrem.
        for part in value.parts {
            let other = rect(part.point)
            tag(part.points, at: CGPoint(x: other.midX, y: other.maxY - unit * 0.18), &context)
        }
        tag(value.total, at: CGPoint(x: cell.midX, y: min(cell.maxY, size.height - unit * 0.3)), scale: 1.5,
            &context)
    }

    /// Um número sobre uma casa, verde se soma e vermelho se tira.
    func tag(_ points: Int, at center: CGPoint, scale: CGFloat = 1, _ context: inout GraphicsContext) {
        let text = context.resolve(
            Text(points > 0 ? "+\(points)" : tally(points))
                .font(.system(size: max(10, unit * 0.3) * scale, weight: .bold, design: .rounded))
                .foregroundStyle(points < 0 ? Theme.error : Theme.ink))
        let size = text.measure(in: CGSize(width: 200, height: 100))
        context.fill(
            Path(roundedRect: CGRect(x: center.x - size.width / 2 - 4, y: center.y - size.height / 2 - 1,
                                     width: size.width + 8, height: size.height + 2),
                 cornerRadius: size.height / 2),
            with: .color(Theme.cell))
        context.draw(text, at: center)
    }
}

/// Uma obra sozinha, para os botões da mão.
struct BuildingIcon: View {
    let building: Building

    var body: some View {
        Canvas { context, size in
            IsletDrawing(unit: size.width).draw(
                building, in: CGRect(origin: .zero, size: size), &context)
        }
        .frame(width: 30, height: 30)
    }
}
