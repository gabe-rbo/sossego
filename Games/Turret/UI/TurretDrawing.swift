import SuiteUI
import SwiftUI
import TurretRules

/// A torre é desenhada aberta: as colunas do meio são a volta inteira, e de cada lado aparece, apagada, a
/// coluna que vem do outro lado.
struct TurretDrawing {
    let width: Int
    let unit: CGFloat

    static let stones: [Color] = [
        Color(light: 0xC79A62, dark: 0xB98D58),
        Color(light: 0xB7805A, dark: 0xA8734F),
        Color(light: 0xD5B583, dark: 0xC4A273),
        Color(light: 0xA98F6C, dark: 0x93795A),
        Color(light: 0xC2A98B, dark: 0xAB9275),
    ]

    var size: CGSize {
        CGSize(width: unit * CGFloat(width + 2), height: unit * (CGFloat(TurretState.height) + 0.4))
    }

    /// Canto da casa. A coluna -1 é a apagada da esquerda.
    private func corner(_ column: Int, _ row: Int) -> CGPoint {
        CGPoint(x: CGFloat(column + 1) * unit, y: CGFloat(row) * unit)
    }

    /// O céu, as marcas da volta e o alicerce.
    func drawTower(_ context: inout GraphicsContext) {
        let inner = CGRect(x: unit, y: 0, width: CGFloat(width) * unit, height: CGFloat(TurretState.height) * unit)
        context.fill(Path(inner), with: .color(Theme.cell))
        var dots = Path()
        for column in 0...width {
            for row in 1..<TurretState.height {
                let point = corner(column, row)
                dots.addEllipse(in: CGRect(x: point.x - 1, y: point.y - 1, width: 2, height: 2))
            }
        }
        context.fill(dots, with: .color(Theme.line))
        var edges = Path()
        for x in [inner.minX, inner.maxX] {
            edges.move(to: CGPoint(x: x, y: 0))
            edges.addLine(to: CGPoint(x: x, y: inner.maxY))
        }
        context.stroke(edges, with: .color(Theme.faintInk),
                       style: StrokeStyle(lineWidth: 1, dash: [unit * 0.2, unit * 0.2]))
        context.fill(Path(CGRect(x: 0, y: inner.maxY, width: size.width, height: unit * 0.4)),
                     with: .color(Theme.faintInk))
    }

    /// Desenha as casas dadas, mais as cópias apagadas das bordas.
    func draw(_ cells: [(column: Int, row: Int, cell: TurretCell)], _ context: inout GraphicsContext) {
        var fills = Array(repeating: Path(), count: Self.stones.count)
        var faded = fills
        var light = Path(), shade = Path()
        let gap = max(1, unit * 0.05), edge = max(1, unit * 0.09)
        for (column, row, cell) in cells where row >= 0 {
            var copies = [column]
            if column == 0 { copies.append(width) }
            if column == width - 1 { copies.append(-1) }
            for copy in copies {
                let origin = corner(copy, row)
                let links = cell.links
                let minX = origin.x + (links.contains(.left) ? 0 : gap)
                let maxX = origin.x + unit - (links.contains(.right) ? 0 : gap)
                let minY = origin.y + (links.contains(.up) ? 0 : gap)
                let maxY = origin.y + unit - (links.contains(.down) ? 0 : gap)
                let rect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
                let tone = cell.stone % Self.stones.count
                if copy == column {
                    fills[tone].addRect(rect)
                    // Luz em cima e sombra embaixo, só na borda da pedra: a pedra parece uma só.
                    if !links.contains(.up) {
                        light.addRect(CGRect(x: minX, y: minY, width: rect.width, height: edge))
                    }
                    if !links.contains(.down) {
                        shade.addRect(CGRect(x: minX, y: maxY - edge, width: rect.width, height: edge))
                    }
                } else {
                    faded[tone].addRect(rect)
                }
            }
        }
        for (index, color) in Self.stones.enumerated() {
            context.fill(fills[index], with: .color(color))
            context.fill(faded[index], with: .color(color.opacity(0.3)))
        }
        context.fill(light, with: .color(.white.opacity(0.28)))
        context.fill(shade, with: .color(.black.opacity(0.22)))
    }

    static func cells(of pile: [TurretCell?], width: Int) -> [(column: Int, row: Int, cell: TurretCell)] {
        pile.indices.compactMap { index in pile[index].map { (index % width, index / width, $0) } }
    }

    /// As casas da pedra que desce, ligadas como ficarão ao assentar.
    static func cells(of stone: TurretStone, number: Int, width: Int)
        -> [(column: Int, row: Int, cell: TurretCell)]
    {
        let shape = Set(stone.cells)
        return stone.cells.map { offset in
            var links: TurretCell.Links = []
            if shape.contains(TurretOffset(offset.x, offset.y - 1)) { links.insert(.up) }
            if shape.contains(TurretOffset(offset.x + 1, offset.y)) { links.insert(.right) }
            if shape.contains(TurretOffset(offset.x, offset.y + 1)) { links.insert(.down) }
            if shape.contains(TurretOffset(offset.x - 1, offset.y)) { links.insert(.left) }
            let column = ((stone.x + offset.x) % width + width) % width
            return (column, stone.y + offset.y, TurretCell(stone: number, links: links))
        }
    }

    /// Fios de prumo nas duas beiras da pedra, até o primeiro apoio de cada coluna.
    func drawPlumbLines(of stone: TurretStone, pile: [TurretCell?], _ context: inout GraphicsContext) {
        var lines = Path()
        for (x, side) in [(0, 0.0), (stone.width - 1, 1.0)] {
            guard let bottom = stone.cells.filter({ $0.x == x }).map(\.y).max() else { continue }
            let column = (stone.x + x) % width
            var row = max(0, stone.y + bottom + 1)
            let top = row
            while row < TurretState.height, pile[row * width + column] == nil { row += 1 }
            guard row > top else { continue }
            let lineX = corner(column, 0).x + unit * side
            lines.move(to: CGPoint(x: lineX, y: CGFloat(top) * unit))
            lines.addLine(to: CGPoint(x: lineX, y: CGFloat(row) * unit))
        }
        context.stroke(lines, with: .color(Theme.selection.opacity(0.6)),
                       style: StrokeStyle(lineWidth: 1.5, dash: [2, 4]))
    }
}

/// Fundo parado.
struct TurretSky: View, Equatable {
    let width: Int
    let unit: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    nonisolated static func == (a: Self, b: Self) -> Bool { a.width == b.width && a.unit == b.unit }

    var body: some View {
        Canvas { context, _ in TurretDrawing(width: width, unit: unit).drawTower(&context) }.id(colorScheme)
    }
}

/// O que já assentou: muda uma vez por pedra.
struct TurretPile: View, Equatable {
    let pile: [TurretCell?]
    let width: Int
    let unit: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.width == b.width && a.unit == b.unit && a.pile == b.pile
    }

    var body: some View {
        Canvas { context, _ in
            TurretDrawing(width: width, unit: unit)
                .draw(TurretDrawing.cells(of: pile, width: width), &context)
        }
        .id(colorScheme)
    }
}

/// A pedra que desce e os fios de prumo: muda só quando a pedra anda.
struct TurretFalling: View, Equatable {
    let stone: TurretStone
    let number: Int
    let pile: [TurretCell?]
    let width: Int
    let unit: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.stone == b.stone && a.number == b.number && a.unit == b.unit && a.pile == b.pile
    }

    var body: some View {
        Canvas { context, _ in
            let drawing = TurretDrawing(width: width, unit: unit)
            drawing.drawPlumbLines(of: stone, pile: pile, &context)
            drawing.draw(TurretDrawing.cells(of: stone, number: number, width: width), &context)
        }
        .id(colorScheme)
    }
}
