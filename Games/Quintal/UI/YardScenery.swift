import QuintalRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Medidas do desenho: o campo e a cerca em volta.
enum Layout {
    /// Largura da cerca, em casas.
    static let fence = 0.8
    static let columns = Double(Field.columns) + fence * 2
    static let rows = Double(Field.rows) + fence * 2
}

/// Grama, cerca, portões e canteiros. Não muda durante a partida, então só é desenhado uma vez.
struct YardScenery: View, Equatable {
    let yard: Yard
    let crossings: [Field.Crossing]
    let unit: CGFloat

    var body: some View {
        Canvas { context, _ in YardDrawing(yard: yard, crossings: crossings, unit: unit).draw(context) }
            .frame(width: unit * Layout.columns, height: unit * Layout.rows)
            .accessibilityHidden(true)
    }
}

struct YardDrawing {
    let yard: Yard
    let crossings: [Field.Crossing]
    let unit: CGFloat

    private static let grass = Color(light: 0xA9D184, dark: 0x3C5B3C)
    private static let stripe = Color(light: 0x9FC97A, dark: 0x375437)
    private static let blade = Color(light: 0x83B262, dark: 0x4C6F48)
    private static let earth = Color(light: 0xE4CFA0, dark: 0x7F6E4E)
    private static let rail = Color(light: 0xF6F1E6, dark: 0x9A958A)
    private static let railShade = Color(light: 0xCDC3AE, dark: 0x5D594F)
    private static let border = Color(light: 0x7FAE5E, dark: 0x2A422C)

    func draw(_ context: GraphicsContext) {
        var context = context
        let whole = CGRect(x: 0, y: 0, width: Layout.columns * unit, height: Layout.rows * unit)
        context.clip(to: Path(roundedRect: whole, cornerRadius: unit * 0.6))
        context.fill(Path(whole), with: .color(Self.border))
        context.translateBy(x: Layout.fence * unit, y: Layout.fence * unit)
        let (columns, rows) = (Double(Field.columns), Double(Field.rows))
        context.fill(Path(CGRect(x: 0, y: 0, width: columns * unit, height: rows * unit)), with: .color(Self.grass))
        // O xadrez da grama aparada mostra as casas sem riscar uma grade.
        var tiles = Path()
        for row in 0..<Field.rows {
            for column in 0..<Field.columns where (row + column).isMultiple(of: 2) {
                tiles.addRect(CGRect(x: Double(column) * unit, y: Double(row) * unit, width: unit, height: unit))
            }
        }
        context.fill(tiles, with: .color(Self.stripe))
        var random = SeededGenerator(seed: 5)
        var blades = Path()
        for _ in 0..<150 {
            let x = Double(random.int(below: 2400)) / 100 * unit, y = Double(random.int(below: 1800)) / 100 * unit
            blades.move(to: CGPoint(x: x, y: y))
            blades.addLine(to: CGPoint(x: x - unit * 0.06, y: y - unit * 0.16))
            blades.move(to: CGPoint(x: x, y: y))
            blades.addLine(to: CGPoint(x: x + unit * 0.07, y: y - unit * 0.13))
        }
        context.stroke(blades, with: .color(Self.blade), style: StrokeStyle(lineWidth: unit * 0.04, lineCap: .round))
        let pen = Pen(context: context, unit: unit)
        drawFence(pen)
        for crossing in crossings { drawGates(pen, crossing) }
        for (index, corner) in yard.obstacles.enumerated() {
            obstacle(pen.turned(0, at: Double(corner.column) + 1, Double(corner.row) + 1), index)
        }
    }

    private func drawFence(_ pen: Pen) {
        let (columns, rows) = (Double(Field.columns), Double(Field.rows))
        let middle = Layout.fence * 0.5
        for y in [-middle, rows + middle] {
            pen.line([(-middle, y + 0.08), (columns + middle, y + 0.08)], 0.16, Self.railShade)
            pen.line([(-middle, y), (columns + middle, y)], 0.14, Self.rail)
        }
        for x in [-middle, columns + middle] {
            pen.line([(x + 0.06, -middle), (x + 0.06, rows + middle)], 0.16, Self.railShade)
            pen.line([(x, -middle), (x, rows + middle)], 0.14, Self.rail)
        }
        func post(_ x: Double, _ y: Double) {
            pen.box(x + 0.04, y + 0.06, 0.36, 0.36, Self.railShade, round: 0.1)
            pen.box(x, y, 0.34, 0.34, Self.rail, round: 0.1)
        }
        for step in 0...12 { for y in [-middle, rows + middle] { post(Double(step) * (columns + middle * 2) / 12 - middle, y) } }
        for step in 1..<9 { for x in [-middle, columns + middle] { post(x, Double(step) * (rows + middle * 2) / 9 - middle) } }
    }

    /// Terra batida nas passagens, com setas para onde os bichos vão.
    private func drawGates(_ pen: Pen, _ crossing: Field.Crossing) {
        let (columns, rows) = (Double(Field.columns), Double(Field.rows))
        let depth = Layout.fence + 0.75
        let gates: [(x: Double, y: Double, width: Double, height: Double, turn: Double)] = crossing == .across
            ? [(depth / 2 - Layout.fence, 9, depth, 4, 0), (columns + Layout.fence - depth / 2, 9, depth, 4, 0)]
            : [(12, depth / 2 - Layout.fence, 4, depth, 90), (12, rows + Layout.fence - depth / 2, 4, depth, 90)]
        for gate in gates {
            pen.box(gate.x, gate.y, gate.width, gate.height, Self.earth, round: 0.25)
            for shift in [-1.0, 0, 1] {
                let mark = crossing == .across ? pen.turned(gate.turn, at: gate.x, gate.y + shift * 1.2)
                    : pen.turned(gate.turn, at: gate.x + shift * 1.2, gate.y)
                mark.line([(-0.12, -0.2), (0.1, 0), (-0.12, 0.2)], 0.11, Self.railShade)
            }
        }
    }

    private func obstacle(_ pen: Pen, _ index: Int) {
        switch yard {
        case .open: break
        case .stones:
            pen.oval(0.06, 0.12, 1.8, 1.6, .black.opacity(0.2))
            for stone in [(-0.28, -0.1, 1.2, 1.1, 0x8D959C), (0.42, 0.22, 0.95, 0.85, 0x9EA6AD), (0.3, -0.5, 0.7, 0.6, 0xAEB5BB)] {
                let turn = pen.turned(Double(index * 37 % 50) - 25, at: stone.0, stone.1)
                turn.oval(0, 0.04, stone.2, stone.3, Ink.hex(0x6F777E))
                turn.oval(0, -0.02, stone.2 * 0.94, stone.3 * 0.88, Ink.hex(UInt32(stone.4)))
                turn.oval(-0.14, -0.16, stone.2 * 0.4, stone.3 * 0.24, .white.opacity(0.28))
            }
        case .garden:
            pen.box(0, 0, 1.98, 1.98, Ink.hex(0x8A6A4C), round: 0.12)
            pen.box(0, 0, 1.8, 1.8, Ink.soil, round: 0.1)
            for row in [-0.5, 0.5] {
                for column in [-0.55, 0, 0.55] {
                    let isLettuce = index.isMultiple(of: 2)
                    let plant = pen.turned(Double(index * 31) + column * 90, at: column, row)
                    for step in 0..<6 {
                        let leaf = plant.turned(Double(step) * 60)
                        leaf.oval(0.13, 0, 0.3, 0.2, step.isMultiple(of: 2) ? Ink.leaf : Ink.darkLeaf)
                    }
                    plant.oval(0, 0, 0.22, 0.22, isLettuce ? Ink.paleLeaf : Ink.red)
                }
            }
        case .well:
            // Os quatro blocos formam um poço só, desenhado junto com o último.
            guard index == 3 else { return }
            let center = pen.turned(0, at: -1, -1)
            center.box(0, 0, 3.96, 3.96, Self.earth, round: 0.4)
            center.oval(0.06, 0.12, 3.5, 3.5, .black.opacity(0.22))
            center.oval(0, 0, 3.4, 3.4, Ink.hex(0x7C848B))
            for step in 0..<14 {
                let brick = center.turned(Double(step) * 360 / 14)
                brick.box(1.42, 0, 0.46, 0.6, Ink.hex(step.isMultiple(of: 2) ? 0xB6BDC3 : 0xA2AAB1), round: 0.12)
            }
            center.oval(0, 0, 2.3, 2.3, Ink.hex(0x24465A))
            center.oval(0, 0.06, 2.1, 2.0, Ink.hex(0x3B7894))
            center.oval(-0.35, -0.3, 0.7, 0.28, .white.opacity(0.35))
            center.line([(-1.75, 0), (1.75, 0)], 0.2, Ink.darkWood)
            center.line([(-1.75, -0.03), (1.75, -0.03)], 0.1, Ink.wood)
            center.oval(0.35, 0.1, 0.6, 0.6, Ink.darkWood)
            center.oval(0.35, 0.08, 0.46, 0.46, Ink.water)
        }
    }
}

/// As paredes: caixotes e as torres que não giram. Só é refeito quando alguém constrói, melhora ou vende.
struct TowerBeds: View, Equatable {
    struct Bed: Equatable {
        var kind: TowerKind
        var level: Int
        var corner: GridPoint
    }

    let beds: [Bed]
    let unit: CGFloat

    init(_ towers: [Tower], unit: CGFloat) {
        beds = towers.map { Bed(kind: $0.kind, level: $0.level, corner: $0.corner) }
        self.unit = unit
    }

    var body: some View {
        Canvas { context, _ in
            for bed in beds {
                var local = context
                local.translateBy(x: (Double(bed.corner.column) + 1 + Layout.fence) * unit, y: (Double(bed.corner.row) + 1 + Layout.fence) * unit)
                let pen = Pen(context: local, unit: unit)
                TowerArt.base(bed.kind, level: bed.level, with: pen)
                if bed.kind == .jackfruit || bed.kind == .popsicle || bed.kind == .herb {
                    TowerArt.head(bed.kind, level: bed.level, with: pen)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
