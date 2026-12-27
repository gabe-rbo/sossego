import ArcadeKit
import SwiftUI
import VaivemRules

/// Uma construção parada. Enquanto surge, quem a desenha é `SignalsDrawing`, com o tamanho mudando.
enum Building: Equatable {
    case home(kind: Int, cell: Int, side: Int?)
    case shop(kind: Int, cells: [Int])

    private static let settling = 60

    static func all(_ state: VaivemState, settled: Bool) -> [(building: Building, age: Int)] {
        func isWanted(_ openedAt: Int) -> Bool { (state.clock - openedAt > settling) == settled }
        return state.shops.filter { isWanted($0.openedAt) }.map { (.shop(kind: $0.kind, cells: $0.cells), state.clock - $0.openedAt) }
            + state.homes.filter { isWanted($0.openedAt) }.map { home in
                (.home(kind: home.kind, cell: home.cell, side: (0..<6).first { state.isLinked(home.cell, $0) }), state.clock - home.openedAt)
            }
    }

    static func center(of cells: [Int]) -> Vector { cells.reduce(Vector(0, 0)) { $0 + Hex.position($1) } * (1 / Double(cells.count)) }

    func draw(in context: GraphicsContext, camera: Camera, pop: Double = 1) {
        switch self {
        case .home(let kind, let cell, let side): Self.drawHome(kind, cell, side, pop, context, camera)
        case .shop(let kind, let cells): Self.drawShop(kind, cells, pop, context, camera)
        }
    }

    /// Telhado de duas águas, com a figura da cor em cima.
    private static func drawHome(_ kind: Int, _ cell: Int, _ side: Int?, _ pop: Double, _ context: GraphicsContext, _ camera: Camera) {
        let place = Hex.position(cell), unit = camera.unit * pop, center = camera.point(place), color = Palette.kind(kind)
        var house = context
        house.translateBy(x: center.x, y: center.y)
        // A cumeeira fica atravessada à rua.
        let way = Hex.ways[side ?? 0]
        house.rotate(by: .radians(atan2(way.y, way.x)))
        let box = CGRect(x: -0.33 * unit, y: -0.36 * unit, width: 0.66 * unit, height: 0.72 * unit)
        house.fill(Path(roundedRect: box.offsetBy(dx: 0.04 * unit, dy: 0.05 * unit), cornerRadius: 0.09 * unit), with: .color(.black.opacity(0.2)))
        house.fill(Path(roundedRect: box, cornerRadius: 0.09 * unit), with: .color(Palette.wall))
        let roof = box.insetBy(dx: 0.035 * unit, dy: 0.035 * unit)
        house.fill(Path(roundedRect: roof, cornerRadius: 0.06 * unit), with: .color(color))
        house.fill(Path(CGRect(x: 0, y: roof.minY, width: roof.maxX, height: roof.height)), with: .color(.white.opacity(0.16)))
        house.stroke(Path { $0.move(to: CGPoint(x: 0, y: roof.minY)); $0.addLine(to: CGPoint(x: 0, y: roof.maxY)) },
                     with: .color(.white.opacity(0.5)), lineWidth: max(0.7, 0.03 * unit))
        symbol(kind, at: center, size: 0.42 * unit, color: .white, context)
    }

    /// Três casas sob um toldo listrado, com um letreiro redondo.
    private static func drawShop(_ kind: Int, _ cells: [Int], _ pop: Double, _ context: GraphicsContext, _ camera: Camera) {
        let middle = center(of: cells), unit = camera.unit * pop, color = Palette.kind(kind)
        let places = cells.map { middle + (Hex.position($0) - middle) * pop }
        let outline = camera.path(places, closed: true)
        func slab(_ width: Double, _ color: Color, shift: Double = 0) {
            var layer = context
            layer.translateBy(x: shift * unit, y: shift * unit * 1.4)
            layer.stroke(outline, with: .color(color), style: StrokeStyle(lineWidth: width * unit, lineCap: .round, lineJoin: .round))
            layer.fill(outline, with: .color(color))
        }
        slab(0.86, .black.opacity(0.18), shift: 0.06)
        slab(0.84, Palette.wall)
        slab(0.74, color)
        var stripes = context
        stripes.clip(to: outline.strokedPath(StrokeStyle(lineWidth: 0.74 * unit, lineCap: .round, lineJoin: .round)).union(outline))
        var lines = Path()
        for step in -5...5 { lines.addPath(camera.path([middle + Vector(Double(step) * 0.3, -1.4), middle + Vector(Double(step) * 0.3, 1.4)])) }
        stripes.stroke(lines, with: .color(.white.opacity(0.2)), lineWidth: 0.15 * unit)
    }

    static func symbol(_ kind: Int, at center: CGPoint, size: CGFloat, color: Color, _ context: GraphicsContext) {
        var image = context.resolve(Image(systemName: Trade.symbol(kind)))
        image.shading = .color(color)
        let scale = size / max(image.size.width, image.size.height, 1)
        context.draw(image, in: CGRect(x: center.x - image.size.width * scale / 2, y: center.y - image.size.height * scale / 2,
                                       width: image.size.width * scale, height: image.size.height * scale))
    }
}

struct BuildingsView: View, Equatable {
    let buildings: [Building]
    let camera: Camera

    var body: some View {
        Canvas { context, _ in for building in buildings { building.draw(in: context, camera: camera) } }
            .accessibilityHidden(true)
    }
}

/// Letreiros e caixas à espera. Mudam poucas vezes por segundo.
struct OrdersView: View, Equatable {
    struct Stack: Equatable {
        var kind: Int
        var middle: Vector
        /// Se a parte larga do prédio fica em cima. Aí as caixas vão para cima e o letreiro para baixo.
        var isWideOnTop: Bool
        var orders: Int
    }

    let stacks: [Stack]
    let camera: Camera

    init(_ state: VaivemState, camera: Camera) {
        self.camera = camera
        stacks = state.shops.filter { state.clock - $0.openedAt > 20 }.map {
            let middle = Building.center(of: $0.cells)
            return Stack(kind: $0.kind, middle: middle, isWideOnTop: $0.cells.filter { Hex.position($0).y < middle.y }.count == 2, orders: $0.orders)
        }
    }

    var body: some View {
        Canvas { context, _ in draw(in: context) }
            .accessibilityHidden(true)
    }

    func draw(in context: GraphicsContext) {
        let unit = camera.unit
        for stack in stacks {
            let down = stack.isWideOnTop ? -1.0 : 1, sign = stack.middle - Vector(0, 0.36 * down)
            context.fill(camera.circle(sign, 0.31), with: .color(Palette.wall))
            Building.symbol(stack.kind, at: camera.point(sign), size: 0.38 * unit, color: Palette.kind(stack.kind), context)
            guard stack.orders > 0 else { continue }
            // Até sete caixas cabem na prateleira; as que passam ficam em vermelho, em uma fileira só. Se não
            // couberem, a última dá lugar ao número das que faltam mostrar.
            let capacity = Shop.capacity, late = max(0, stack.orders - capacity), extra = late > 4 ? 3 : late
            var normal = Path(), over = Path(), tape = Path()
            for index in 0..<min(stack.orders, capacity + extra) {
                let row = index < 4 ? 0 : index < capacity ? 1 : 2
                let slot = index < 4 ? index : index < capacity ? index - 4 : index - capacity
                let count = row == 0 ? min(4, stack.orders) : row == 1 ? min(3, stack.orders - 4) : late > 4 ? 5 : extra
                let place = stack.middle + Vector((Double(slot) - Double(count - 1) / 2) * 0.27, (stack.isWideOnTop ? -0.16 : 0.13) + Double(row) * 0.27 * down)
                let corner = camera.point(place - Vector(0.115, 0.115))
                let box = CGRect(x: corner.x, y: corner.y, width: 0.23 * unit, height: 0.23 * unit)
                if row < 2 { normal.addRoundedRect(in: box, cornerSize: CGSize(width: 0.04 * unit, height: 0.04 * unit)) } else {
                    over.addRoundedRect(in: box, cornerSize: CGSize(width: 0.04 * unit, height: 0.04 * unit))
                }
                tape.addRect(CGRect(x: box.midX - 0.025 * unit, y: box.minY, width: 0.05 * unit, height: box.height))
            }
            for (path, color) in [(normal, Palette.crateLight), (over, Palette.danger)] {
                context.fill(path, with: .color(color))
                context.stroke(path, with: .color(.black.opacity(0.45)), lineWidth: max(0.6, 0.03 * unit))
            }
            context.fill(tape, with: .color(.white.opacity(0.75)))
            if late > 4 {
                // Ocupa o lugar de duas caixas.
                let place = camera.point(stack.middle + Vector(1.5 * 0.27, (stack.isWideOnTop ? -0.16 : 0.13) + 2 * 0.27 * down))
                let badge = CGRect(x: place.x - 0.25 * unit, y: place.y - 0.14 * unit, width: 0.5 * unit, height: 0.28 * unit)
                context.fill(Path(roundedRect: badge, cornerRadius: 0.14 * unit), with: .color(Palette.danger))
                context.draw(Text("+\(late - 3)").font(.system(size: 0.23 * unit, weight: .bold, design: .rounded)).foregroundStyle(.white), at: place)
            }
        }
    }
}
