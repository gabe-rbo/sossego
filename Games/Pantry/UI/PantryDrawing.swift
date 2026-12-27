import PantryRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Desenha a despensa. Cada camada é refeita só quando o que ela mostra muda.
struct PantryDrawing {
    let unit: CGFloat

    static let floor = Color(light: 0xF6EEDC, dark: 0x2A2723)
    static let wood = Color(light: 0x8A5A3B, dark: 0x6E4A33)
    static let grain = Color(light: 0xA9744F, dark: 0x8C6045)
    static let crumb = Color(light: 0xB98A3E, dark: 0xD9B36A)
    static let cheese = Color(light: 0xF2C02E, dark: 0xF7CF55)
    static let mouse = Color(light: 0x7C8088, dark: 0xC3C7CE)
    static let pink = Color(light: 0xE48E97, dark: 0xF2A7AE)
    static let scared = Color(light: 0x9DBBD6, dark: 0x6F93B5)
    static let coats: [Color] = [
        Color(light: 0xD9812E, dark: 0xEE9A48),
        Color(light: 0x4E545E, dark: 0x8A93A3),
        Color(light: 0x9A5433, dark: 0xC47A55),
        Color(light: 0x2F2B2E, dark: 0xE9E4DC),
    ]

    var size: CGSize {
        CGSize(width: unit * CGFloat(PantryMaze.size.columns), height: unit * CGFloat(PantryMaze.size.rows))
    }

    /// As cores dos bichos, resolvidas uma vez por quadro e não a cada preenchimento.
    struct Inks {
        let mouse, pink, scared, light, dark: GraphicsContext.Shading
        let coats: [GraphicsContext.Shading]

        init(_ context: GraphicsContext) {
            mouse = context.resolve(.color(PantryDrawing.mouse))
            pink = context.resolve(.color(PantryDrawing.pink))
            scared = context.resolve(.color(PantryDrawing.scared))
            light = context.resolve(.color(Theme.cell))
            dark = context.resolve(.color(Theme.block))
            coats = PantryDrawing.coats.map { context.resolve(.color($0)) }
        }
    }

    private func rect(_ point: GridPoint) -> CGRect {
        CGRect(x: CGFloat(point.column) * unit, y: CGFloat(point.row) * unit, width: unit, height: unit)
    }

    private func oval(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height))
    }

    /// Chão, estantes de madeira, bocas das tocas e o cesto.
    func drawShelves(_ maze: PantryMaze, _ context: inout GraphicsContext) {
        context.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: unit * 0.4),
                     with: .color(Self.floor))
        var shelves = Path()
        var grain = Path()
        let gap = unit * 0.14
        for point in PantryMaze.size.points where !maze.isFloor(point) {
            let cell = rect(point)
            func isShelf(_ other: GridPoint) -> Bool { PantryMaze.size.contains(other) && !maze.isFloor(other) }
            func joins(_ direction: GridDirection) -> Bool { isShelf(point.moved(direction)) }
            // O miolo, um braço para cada vizinha e os cantos só onde o bloco é cheio: sem dentes nas quinas.
            let core = cell.insetBy(dx: gap, dy: gap)
            shelves.addRect(core)
            if joins(.left) { shelves.addRect(CGRect(x: cell.minX, y: core.minY, width: gap, height: core.height)) }
            if joins(.right) { shelves.addRect(CGRect(x: core.maxX, y: core.minY, width: gap, height: core.height)) }
            if joins(.up) { shelves.addRect(CGRect(x: core.minX, y: cell.minY, width: core.width, height: gap)) }
            if joins(.down) { shelves.addRect(CGRect(x: core.minX, y: core.maxY, width: core.width, height: gap)) }
            for (vertical, horizontal) in [(GridDirection.up, GridDirection.left), (.up, .right),
                                           (.down, .left), (.down, .right)]
            where joins(vertical) && joins(horizontal) && isShelf(point.moved(vertical).moved(horizontal)) {
                shelves.addRect(CGRect(x: horizontal == .left ? cell.minX : core.maxX,
                                       y: vertical == .up ? cell.minY : core.maxY, width: gap, height: gap))
            }
            let minX = cell.minX + (joins(.left) ? 0 : gap), maxX = cell.maxX - (joins(.right) ? 0 : gap)
            let minY = cell.minY + (joins(.up) ? 0 : gap), maxY = cell.maxY - (joins(.down) ? 0 : gap)
            // Um veio por casa, deitado ou em pé, como a tábua.
            if joins(.left) || joins(.right) {
                grain.move(to: CGPoint(x: minX + unit * 0.12, y: cell.midY))
                grain.addLine(to: CGPoint(x: maxX - unit * 0.12, y: cell.midY))
            } else {
                grain.move(to: CGPoint(x: cell.midX, y: minY + unit * 0.12))
                grain.addLine(to: CGPoint(x: cell.midX, y: maxY - unit * 0.12))
            }
        }
        context.fill(shelves, with: .color(Self.wood))
        context.stroke(grain, with: .color(Self.grain),
                       style: StrokeStyle(lineWidth: max(1, unit * 0.08), lineCap: .round))
        // As bocas de um par têm o mesmo número de marcas.
        var mouths = maze.holes.keys.sorted()
        var number = 0
        while let mouth = mouths.first {
            number += 1
            for end in [mouth, maze.holes[mouth]!] {
                let cell = rect(end)
                var arch = Path()
                arch.addArc(center: CGPoint(x: cell.midX, y: cell.midY + unit * 0.06), radius: unit * 0.38,
                            startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                arch.addLine(to: CGPoint(x: cell.midX + unit * 0.38, y: cell.maxY - unit * 0.1))
                arch.addLine(to: CGPoint(x: cell.midX - unit * 0.38, y: cell.maxY - unit * 0.1))
                arch.closeSubpath()
                context.fill(arch, with: .color(Theme.block))
                for mark in 0..<number {
                    let x = cell.midX + (CGFloat(mark) - CGFloat(number - 1) / 2) * unit * 0.22
                    context.fill(oval(x, cell.midY - unit * 0.08, unit * 0.12, unit * 0.12),
                                 with: .color(Self.cheese))
                }
                mouths.removeAll { $0 == end }
            }
        }
        // O cesto, largo o bastante para os quatro.
        let basket = Path(roundedRect: rect(maze.basket).insetBy(dx: -unit * 1.9, dy: unit * 0.02),
                          cornerRadius: unit * 0.45)
        context.fill(basket, with: .color(Self.grain.opacity(0.25)))
        context.stroke(basket, with: .color(Self.grain), lineWidth: max(1.5, unit * 0.1))
    }

    /// Farelos, sininhos e o queijo.
    func drawFood(
        crumbs: [Bool], bells: [GridPoint], cheese: GridPoint?, _ context: inout GraphicsContext
    ) {
        var dots = Path()
        for point in PantryMaze.size.points where crumbs[PantryMaze.size.index(point)] {
            let cell = rect(point)
            dots.addRoundedRect(
                in: CGRect(x: cell.midX - unit * 0.09, y: cell.midY - unit * 0.08,
                           width: unit * 0.18, height: unit * 0.16),
                cornerSize: CGSize(width: unit * 0.05, height: unit * 0.05))
        }
        context.fill(dots, with: .color(Self.crumb))
        for bell in bells {
            let cell = rect(bell)
            var body = Path()
            body.move(to: CGPoint(x: cell.midX - unit * 0.34, y: cell.midY + unit * 0.2))
            body.addCurve(to: CGPoint(x: cell.midX + unit * 0.34, y: cell.midY + unit * 0.2),
                          control1: CGPoint(x: cell.midX - unit * 0.24, y: cell.midY - unit * 0.52),
                          control2: CGPoint(x: cell.midX + unit * 0.24, y: cell.midY - unit * 0.52))
            body.closeSubpath()
            context.fill(body, with: .color(Theme.selection))
            context.fill(oval(cell.midX, cell.midY + unit * 0.3, unit * 0.18, unit * 0.18),
                         with: .color(Theme.selection))
        }
        if let cheese {
            let cell = rect(cheese)
            var wedge = Path()
            wedge.move(to: CGPoint(x: cell.minX + unit * 0.12, y: cell.maxY - unit * 0.2))
            wedge.addLine(to: CGPoint(x: cell.maxX - unit * 0.12, y: cell.maxY - unit * 0.2))
            wedge.addLine(to: CGPoint(x: cell.maxX - unit * 0.12, y: cell.minY + unit * 0.2))
            wedge.closeSubpath()
            context.fill(wedge, with: .color(Self.cheese))
            context.fill(oval(cell.midX + unit * 0.12, cell.midY + unit * 0.08, unit * 0.14, unit * 0.14),
                         with: .color(Self.floor))
        }
    }

    // MARK: Bichos

    private func point(_ walker: Walker, ahead: Double) -> CGPoint {
        let (x, y) = walker.position
        let next = walker.cell.moved(walker.heading)
        let extra = min(ahead, Double(Walker.unit - walker.step))
        let scale = unit / CGFloat(Walker.unit)
        return CGPoint(x: (CGFloat(x) + CGFloat(extra) * CGFloat(next.column - walker.cell.column)) * scale + unit / 2,
                       y: (CGFloat(y) + CGFloat(extra) * CGFloat(next.row - walker.cell.row)) * scale + unit / 2)
    }

    /// O camundongo, de lado para onde vai.
    func drawMouse(
        at center: CGPoint, heading: GridDirection, inks: Inks? = nil, _ context: inout GraphicsContext
    ) {
        let inks = inks ?? Inks(context)
        var drawing = context
        drawing.translateBy(x: center.x, y: center.y)
        switch heading {
        case .right: break
        case .left: drawing.scaleBy(x: -1, y: 1)
        case .down: drawing.rotate(by: .degrees(90))
        case .up: drawing.rotate(by: .degrees(-90))
        }
        let body = inks.mouse, pink = inks.pink
        var tail = Path()
        tail.move(to: CGPoint(x: -unit * 0.3, y: 0))
        tail.addCurve(to: CGPoint(x: -unit * 0.66, y: unit * 0.16),
                      control1: CGPoint(x: -unit * 0.46, y: -unit * 0.18),
                      control2: CGPoint(x: -unit * 0.54, y: unit * 0.22))
        drawing.stroke(tail, with: pink, style: StrokeStyle(lineWidth: unit * 0.09, lineCap: .round))
        drawing.fill(oval(-unit * 0.04, 0, unit * 0.72, unit * 0.52), with: body)
        var head = Path()
        head.move(to: CGPoint(x: unit * 0.12, y: -unit * 0.24))
        head.addLine(to: CGPoint(x: unit * 0.46, y: 0))
        head.addLine(to: CGPoint(x: unit * 0.12, y: unit * 0.24))
        head.closeSubpath()
        drawing.fill(head, with: body)
        for side in [-1.0, 1.0] {
            drawing.fill(oval(unit * 0.08, side * unit * 0.26, unit * 0.3, unit * 0.3), with: body)
            drawing.fill(oval(unit * 0.08, side * unit * 0.26, unit * 0.16, unit * 0.16), with: pink)
        }
        drawing.fill(oval(unit * 0.46, 0, unit * 0.12, unit * 0.12), with: pink)
        drawing.fill(oval(unit * 0.24, -unit * 0.08, unit * 0.09, unit * 0.09), with: inks.dark)
    }

    /// Um gato de frente. Cada um tem a sua pelagem e a sua marca.
    func drawCat(
        kind: PantryCat.Kind, at center: CGPoint, isScared: Bool, isNapping: Bool, inks: Inks? = nil,
        _ context: inout GraphicsContext
    ) {
        let inks = inks ?? Inks(context)
        let coat = isScared ? inks.scared : inks.coats[kind.rawValue]
        let light = inks.light, dark = inks.dark
        let x = center.x, y = center.y
        var head = oval(x, y + unit * 0.06, unit * 0.82, unit * 0.72)
        for side in [-1.0, 1.0] {
            var ear = Path()
            ear.move(to: CGPoint(x: x + side * unit * 0.4, y: y - unit * 0.02))
            ear.addLine(to: CGPoint(x: x + side * unit * 0.34, y: y - unit * 0.46))
            ear.addLine(to: CGPoint(x: x + side * unit * 0.08, y: y - unit * 0.26))
            ear.closeSubpath()
            head.addPath(ear)
        }
        context.fill(head, with: coat)
        // Focinho claro, listras ou mancha.
        context.fill(oval(x, y + unit * 0.22, unit * 0.34, unit * 0.24), with: light)
        var marks = Path()
        switch kind {
        case .mingau:
            for offset in [-0.12, 0, 0.12] {
                marks.move(to: CGPoint(x: x + unit * offset, y: y - unit * 0.28))
                marks.addLine(to: CGPoint(x: x + unit * offset, y: y - unit * 0.16))
            }
        case .fumaca:
            marks.move(to: CGPoint(x: x - unit * 0.16, y: y - unit * 0.22))
            marks.addLine(to: CGPoint(x: x + unit * 0.16, y: y - unit * 0.22))
        case .canela:
            marks.addEllipse(in: CGRect(x: x - unit * 0.07, y: y - unit * 0.27,
                                        width: unit * 0.14, height: unit * 0.14))
        case .pingo:
            marks.move(to: CGPoint(x: x, y: y - unit * 0.28))
            marks.addLine(to: CGPoint(x: x, y: y - unit * 0.14))
            marks.move(to: CGPoint(x: x - unit * 0.08, y: y - unit * 0.21))
            marks.addLine(to: CGPoint(x: x + unit * 0.08, y: y - unit * 0.21))
        }
        context.stroke(marks, with: light, style: StrokeStyle(lineWidth: unit * 0.07, lineCap: .round))
        for side in [-1.0, 1.0] {
            let eye = CGPoint(x: x + side * unit * 0.18, y: y)
            if isNapping {
                var lid = Path()
                lid.move(to: CGPoint(x: eye.x - unit * 0.09, y: eye.y))
                lid.addQuadCurve(to: CGPoint(x: eye.x + unit * 0.09, y: eye.y),
                                 control: CGPoint(x: eye.x, y: eye.y + unit * 0.1))
                context.stroke(lid, with: light, lineWidth: max(1, unit * 0.05))
            } else {
                context.fill(oval(eye.x, eye.y, unit * 0.2, unit * 0.2), with: light)
                context.fill(oval(eye.x, eye.y, unit * (isScared ? 0.07 : 0.11), unit * (isScared ? 0.07 : 0.16)),
                             with: dark)
            }
        }
        context.fill(oval(x, y + unit * 0.18, unit * 0.1, unit * 0.07), with: dark)
    }

    /// Os bichos, adiantados a fração do próximo passo.
    func drawCreatures(_ state: PantryState, progress: Double, _ context: inout GraphicsContext) {
        let mouseAhead = state.mouse.isMoving && state.ready == 0 ? Double(PantryRules.mouseSpeed) * progress : 0
        let inks = Inks(context)
        drawMouse(at: point(state.mouse, ahead: mouseAhead), heading: state.mouse.heading, inks: inks, &context)
        for cat in state.cats {
            var center = point(cat.walker, ahead: state.ready == 0
                ? Double(PantryRules.speed(of: cat, in: state)) * progress : 0)
            // No cesto, esperam lado a lado.
            if cat.waiting > 0 { center.x += CGFloat(cat.kind.rawValue * 2 - 3) * unit * 0.55 }
            // Perto do fim, o susto pisca.
            let isScared = cat.scared > 0 && (cat.scared > 90 || cat.scared / 10 % 2 == 0)
            drawCat(kind: cat.kind, at: center, isScared: isScared, isNapping: cat.nap > 0, inks: inks, &context)
        }
    }
}

/// Estantes: mudam só com a fase ou o tamanho.
struct PantryShelves: View, Equatable {
    let level: Int
    let unit: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    nonisolated static func == (a: Self, b: Self) -> Bool { a.level == b.level && a.unit == b.unit }

    var body: some View {
        Canvas { context, _ in PantryDrawing(unit: unit).drawShelves(PantryMaze.forLevel(level), &context) }
            .id(colorScheme)
    }
}

/// A comida: muda só quando alguma é apanhada ou aparece.
struct PantryFood: View, Equatable {
    let crumbs: [Bool]
    let bells: [GridPoint]
    let cheese: GridPoint?
    let unit: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.unit == b.unit && a.cheese == b.cheese && a.bells == b.bells && a.crumbs == b.crumbs
    }

    var body: some View {
        Canvas { context, _ in
            PantryDrawing(unit: unit).drawFood(crumbs: crumbs, bells: bells, cheese: cheese, &context)
        }
        .id(colorScheme)
    }
}
