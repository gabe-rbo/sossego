import AlvaraRules
import PlanKit
import SuiteUI
import SwiftUI

/// O que a cidade tem de parado. Muda com as obras e, no máximo, uma vez por dia da cidade.
struct Layout: Equatable {
    let ground: [Ground]
    let blocks: [Block]
    let levels: [UInt8]

    init(ground: [Ground], blocks: [Block], levels: [UInt8]) { (self.ground, self.blocks, self.levels) = (ground, blocks, levels) }
    init(_ state: AlvaraState) { self.init(ground: state.ground, blocks: state.blocks, levels: state.levels) }

    /// Lados por onde a rua continua: leste, sul, oeste e norte.
    func roads(_ cell: Int) -> [Bool] {
        let (x, y) = Land.position(cell)
        return [(1, 0), (0, 1), (-1, 0), (0, -1)].map { Land.cell(x + $0.0, y + $0.1).map { blocks[$0].isRoad } ?? false }
    }
}

struct TownView: View, Equatable {
    let layout: Layout
    let camera: Camera

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Palette.outside))
            Self.draw(layout, camera, camera.columns(size), camera.rows(size), context, size)
        }
    }

    static func draw(_ layout: Layout, _ camera: Camera, _ columns: Range<Int>, _ rows: Range<Int>, _ context: GraphicsContext, _ size: CGSize) {
        guard !columns.isEmpty, !rows.isEmpty else { return }
        let side = camera.cell, corner = camera.rect(0).origin
        let field = CGRect(x: corner.x, y: corner.y, width: side * CGFloat(Land.width), height: side * CGFloat(Land.height))
        // A margem da água não passa do mapa.
        var context = context
        context.clip(to: Path(field))
        context.fill(Path(field), with: .color(Palette.grass))
        let cells = rows.flatMap { row in columns.map { row * Land.width + $0 } }

        // Uma forma por cor, em vez de uma por casa: a cidade inteira custa poucas pinturas.
        var water = Path(), shore = Path(), waves = Path()
        for cell in cells where layout.ground[cell] == .water {
            let rect = camera.rect(cell)
            water.addRect(rect.insetBy(dx: -0.3, dy: -0.3))
            shore.addRoundedRect(in: rect.insetBy(dx: -side * 0.14, dy: -side * 0.14), cornerSize: CGSize(width: side * 0.3, height: side * 0.3))
            if side >= 14, (cell * 7 + cell / Land.width * 3) % 5 == 0 {
                waves.move(to: CGPoint(x: rect.minX + side * 0.2, y: rect.midY))
                waves.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.midY), control: CGPoint(x: rect.minX + side * 0.35, y: rect.midY - side * 0.14))
                waves.addQuadCurve(to: CGPoint(x: rect.maxX - side * 0.2, y: rect.midY), control: CGPoint(x: rect.maxX - side * 0.35, y: rect.midY - side * 0.14))
            }
        }
        context.fill(shore, with: .color(Palette.shore))
        context.fill(water, with: .color(Palette.water))
        context.stroke(waves, with: .color(Palette.wave), style: .init(lineWidth: max(1, side * 0.05), lineCap: .round))

        if side >= 16 {
            var lines = Path()
            for cell in cells where layout.ground[cell] != .water && layout.blocks[cell] == .empty {
                let rect = camera.rect(cell)
                lines.move(to: CGPoint(x: rect.maxX, y: rect.minY))
                lines.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                lines.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            }
            context.stroke(lines, with: .color(Palette.grid), lineWidth: 1)
        }
        RoadArt.draw(cells.filter { layout.blocks[$0].isRoad }, layout, camera, context)

        var shadows = Path(), trunks = Path(), crowns = Path()
        for cell in cells where layout.ground[cell] == .woods && layout.blocks[cell] == .empty {
            let rect = camera.rect(cell)
            for (index, spot) in [(0.28, 0.24), (0.7, 0.42), (0.36, 0.74)].enumerated() {
                func jitter(_ salt: Int) -> CGFloat { CGFloat(CarsDrawing.hash(cell, index * 3 + salt) % 100) / 100 - 0.5 }
                let x = rect.minX + side * (spot.0 + jitter(0) * 0.3), y = rect.minY + side * (spot.1 + jitter(1) * 0.26)
                let radius = side * (0.21 + jitter(2) * 0.09)
                shadows.addEllipse(in: CGRect(x: x - radius + side * 0.05, y: y - radius + side * 0.06, width: radius * 2, height: radius * 2))
                trunks.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                crowns.addEllipse(in: CGRect(x: x - radius * 0.75, y: y - radius * 0.8, width: radius * 1.1, height: radius * 1.1))
            }
        }
        context.fill(shadows, with: .color(Palette.shadow))
        context.fill(trunks, with: .color(Palette.tree))
        context.fill(crowns, with: .color(Palette.treeLight))

        for cell in cells where layout.blocks[cell] != .empty && !layout.blocks[cell].isRoad {
            BuildingArt.draw(layout.blocks[cell], level: Int(layout.levels[cell]), variant: cell * 31 % 7, in: camera.rect(cell), context)
        }
    }
}

enum RoadArt {
    /// Todas as ruas de uma vez, camada por camada, para não haver emenda entre uma casa e outra.
    static func draw(_ cells: [Int], _ layout: Layout, _ camera: Camera, _ context: GraphicsContext) {
        let side = camera.cell
        var sidewalks = Path(), bridges = Path(), roads = Path(), beds = Path(), dashes = Path()
        for cell in cells {
            let isAvenue = layout.blocks[cell] == .avenue, sides = layout.roads(cell), center = camera.center(cell)
            let half = side * (isAvenue ? 0.42 : 0.31), edge = side * 0.07
            if layout.ground[cell] == .water { add(half + edge, center, sides, side, to: &bridges) } else { add(half + edge, center, sides, side, to: &sidewalks) }
            add(half, center, sides, side, to: &roads)
            guard side >= 13 else { continue }
            // No cruzamento e na curva não há faixa.
            let count = sides.count(where: \.self), start = count > 2 || (count == 2 && sides[0] != sides[2]) ? side * 0.32 : 0
            for (index, isOpen) in sides.enumerated() where isOpen {
                let (dx, dy): (CGFloat, CGFloat) = [(1, 0), (0, 1), (-1, 0), (0, -1)][index]
                func line(_ from: CGFloat, _ to: CGFloat, in path: inout Path) {
                    path.move(to: CGPoint(x: center.x + dx * from * side, y: center.y + dy * from * side))
                    path.addLine(to: CGPoint(x: center.x + dx * to * side, y: center.y + dy * to * side))
                }
                if isAvenue {
                    line(start / side, 0.505, in: &beds)
                } else {
                    // Dois traços por casa, que caem sempre longe da divisa.
                    if start == 0 { line(0.17, 0.33, in: &dashes) } else { line(0.36, 0.46, in: &dashes) }
                }
            }
        }
        context.fill(sidewalks, with: .color(Palette.sidewalk))
        context.fill(bridges, with: .color(Palette.bridge))
        context.fill(roads, with: .color(Palette.road))
        context.stroke(beds, with: .color(Palette.tree), lineWidth: side * 0.13)
        context.stroke(dashes, with: .color(Palette.roadMark), lineWidth: max(1, side * 0.045))
    }

    private static func add(_ half: CGFloat, _ center: CGPoint, _ sides: [Bool], _ side: CGFloat, to path: inout Path) {
        path.addRoundedRect(in: CGRect(x: center.x - half, y: center.y - half, width: half * 2, height: half * 2), cornerSize: CGSize(width: half * 0.5, height: half * 0.5))
        let reach = side / 2 + 0.5
        for (index, isOpen) in sides.enumerated() where isOpen {
            let arm = switch index {
            case 0: CGRect(x: center.x, y: center.y - half, width: reach, height: half * 2)
            case 1: CGRect(x: center.x - half, y: center.y, width: half * 2, height: reach)
            case 2: CGRect(x: center.x - reach, y: center.y - half, width: reach, height: half * 2)
            default: CGRect(x: center.x - half, y: center.y - reach, width: half * 2, height: reach)
            }
            path.addRect(arm)
        }
    }
}

/// Um lote ou uma obra, visto de cima, com a luz vindo do noroeste.
enum BuildingArt {
    static func icon(_ block: Block) -> String {
        switch block {
        case .empty: "xmark"
        case .street: "road.lanes"
        case .avenue: "road.lanes.curved.right"
        case .homes: "house.fill"
        case .shops: "cart.fill"
        case .works: "gearshape.2.fill"
        case .tower: "drop.fill"
        case .coal: "bolt.fill"
        case .solar: "sun.max.fill"
        case .park: "tree.fill"
        case .school: "book.closed.fill"
        case .clinic: "cross.fill"
        }
    }

    static func draw(_ block: Block, level: Int, variant: Int, in rect: CGRect, _ context: GraphicsContext) {
        let side = rect.width
        func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
            CGRect(x: rect.minX + x * side, y: rect.minY + y * side, width: width * side, height: height * side)
        }
        func fill(_ rect: CGRect, _ color: Color, corner: CGFloat = 0) {
            context.fill(Path(roundedRect: rect, cornerRadius: corner * side), with: .color(color))
        }
        func shade(_ rect: CGRect, height: CGFloat) {
            fill(rect.offsetBy(dx: height * side, dy: height * side), Palette.shadow, corner: 0.03)
        }
        /// Telhado de duas águas.
        func gable(_ rect: CGRect, alongX: Bool, _ light: Color, _ dark: Color) {
            fill(rect, light, corner: 0.02)
            fill(alongX ? CGRect(x: rect.minX, y: rect.midY, width: rect.width, height: rect.height / 2)
                : CGRect(x: rect.midX, y: rect.minY, width: rect.width / 2, height: rect.height), dark, corner: 0.02)
        }
        func symbol(_ name: String, _ color: Color, scale: CGFloat, at point: CGPoint? = nil) {
            context.draw(Text(Image(systemName: name)).font(.system(size: side * scale, weight: .semibold)).foregroundStyle(color), at: point ?? CGPoint(x: rect.midX, y: rect.midY))
        }

        if block.isZone, level == 0 {
            let lot = rect.insetBy(dx: side * 0.07, dy: side * 0.07)
            fill(lot, Palette.lot, corner: 0.08)
            context.stroke(Path(roundedRect: lot, cornerRadius: side * 0.08), with: .color(Palette.lotEdge), style: .init(lineWidth: max(1, side * 0.04), dash: [side * 0.12, side * 0.08]))
            symbol(icon(block), Palette.lotEdge, scale: 0.36)
            return
        }
        switch block {
        case .homes:
            fill(rect.insetBy(dx: side * 0.03, dy: side * 0.03), Palette.yard, corner: 0.06)
            if level == 1 {
                let flips = variant % 2 == 0
                for (house, alongX) in flips ? [(box(0.12, 0.12, 0.4, 0.3), true), (box(0.5, 0.52, 0.3, 0.38), false)] : [(box(0.52, 0.12, 0.34, 0.36), false), (box(0.12, 0.54, 0.44, 0.3), true)] {
                    shade(house, height: 0.045)
                    gable(house, alongX: alongX, Palette.clay, Palette.clayDark)
                }
                let tree = flips ? box(0.64, 0.16, 0.2, 0.2) : box(0.18, 0.18, 0.2, 0.2)
                context.fill(Path(ellipseIn: tree), with: .color(Palette.tree))
            } else if level == 2 {
                let house = variant % 2 == 0 ? box(0.12, 0.14, 0.7, 0.62) : box(0.14, 0.12, 0.62, 0.7)
                shade(house, height: 0.08)
                gable(house, alongX: variant % 2 == 0, Palette.clay, Palette.clayDark)
                fill(box(0.24, 0.24, 0.16, 0.14), Palette.slab, corner: 0.02)
                fill(box(0.5, 0.56, 0.2, 0.12), Palette.slab, corner: 0.02)
            } else {
                let tower = box(0.1, 0.08, 0.66, 0.7)
                shade(tower, height: 0.15)
                fill(tower, Palette.slabEdge, corner: 0.04)
                fill(tower.insetBy(dx: side * 0.05, dy: side * 0.05), Palette.slab, corner: 0.02)
                fill(box(0.2, 0.18, 0.2, 0.18), Palette.clay, corner: 0.02)
                fill(box(0.46, 0.5, 0.2, 0.16), Palette.civicEdge, corner: 0.03)
            }
        case .shops:
            fill(rect.insetBy(dx: side * 0.03, dy: side * 0.03), Palette.paved, corner: 0.05)
            let shop = [CGRect.zero, box(0.12, 0.2, 0.7, 0.5), box(0.1, 0.12, 0.74, 0.66), box(0.1, 0.08, 0.68, 0.7)][level]
            shade(shop, height: [0, 0.05, 0.09, 0.16][level])
            fill(shop, Palette.plum, corner: 0.04)
            if level < 3 {
                // Toldo listrado na frente.
                let awning = CGRect(x: shop.minX, y: shop.maxY - side * 0.18, width: shop.width, height: side * 0.18)
                for index in 0..<3 {
                    let stripe = shop.width / 6
                    fill(CGRect(x: awning.minX + stripe * CGFloat(index * 2), y: awning.minY, width: stripe, height: awning.height), Palette.plumLight)
                }
                if level == 2 { fill(CGRect(x: shop.minX + side * 0.1, y: shop.minY + side * 0.1, width: side * 0.2, height: side * 0.16), Palette.plumLight, corner: 0.02) }
            } else {
                fill(shop.insetBy(dx: side * 0.07, dy: side * 0.07), Palette.plumLight, corner: 0.03)
                symbol("cart.fill", Palette.plum, scale: 0.3, at: CGPoint(x: shop.midX, y: shop.midY))
            }
        case .works:
            fill(rect.insetBy(dx: side * 0.02, dy: side * 0.02), Palette.paved, corner: 0.03)
            let hall = [CGRect.zero, box(0.12, 0.24, 0.56, 0.54), box(0.1, 0.12, 0.72, 0.68), box(0.06, 0.06, 0.82, 0.8)][level]
            shade(hall, height: 0.05 + 0.02 * CGFloat(level))
            fill(hall, Palette.zinc, corner: 0.02)
            // Telhado em dentes de serra.
            let teeth = level + 1, width = hall.width / CGFloat(teeth)
            for index in 0..<teeth { fill(CGRect(x: hall.minX + width * (CGFloat(index) + 0.55), y: hall.minY, width: width * 0.45, height: hall.height), Palette.zincDark) }
            for index in 0..<level {
                let chimney = CGRect(x: hall.maxX - side * (0.18 + 0.2 * CGFloat(index)), y: hall.minY + side * 0.05, width: side * 0.13, height: side * 0.13)
                context.fill(Path(ellipseIn: chimney), with: .color(Palette.ochre))
            }
        case .park:
            fill(rect.insetBy(dx: side * 0.02, dy: side * 0.02), Palette.treeLight, corner: 0.1)
            var path = Path()
            path.move(to: CGPoint(x: rect.minX + side * 0.1, y: rect.maxY - side * 0.1))
            path.addLine(to: CGPoint(x: rect.maxX - side * 0.1, y: rect.minY + side * 0.1))
            context.stroke(path, with: .color(Palette.shore), lineWidth: side * 0.11)
            for spot in [box(0.12, 0.12, 0.34, 0.34), box(0.56, 0.54, 0.34, 0.34)] {
                context.fill(Path(ellipseIn: spot.offsetBy(dx: side * 0.04, dy: side * 0.05)), with: .color(Palette.shadow))
                context.fill(Path(ellipseIn: spot), with: .color(Palette.tree))
            }
            context.fill(Path(ellipseIn: box(0.4, 0.4, 0.2, 0.2)), with: .color(Palette.water))
        case .tower, .coal, .solar, .school, .clinic:
            let body = rect.insetBy(dx: side * 0.08, dy: side * 0.08)
            fill(rect.insetBy(dx: side * 0.02, dy: side * 0.02), Palette.paved, corner: 0.05)
            shade(body, height: 0.06)
            fill(body, Palette.civic, corner: 0.14)
            context.stroke(Path(roundedRect: body, cornerRadius: side * 0.14), with: .color(Palette.civicEdge), lineWidth: max(1, side * 0.06))
            symbol(icon(block), Palette.civicInk, scale: 0.44)
        default: break
        }
    }
}

/// Um selo sobre cada lote ou obra que está com problema.
struct TroubleView: View, Equatable {
    struct Sign: Equatable {
        let cell: Int
        let symbol: String
    }

    let signs: [Sign]
    let camera: Camera

    init(_ state: AlvaraState, camera: Camera) {
        self.camera = camera
        signs = state.blocks.indices.compactMap { cell in
            guard state.blocks[cell] != .empty, !state.blocks[cell].isRoad else { return nil }
            if let reason = state.survey.outage(cell, in: state) ?? state.survey.trouble(cell, in: state) { return Sign(cell: cell, symbol: Words.symbol(reason)) }
            // Um lote vazio só ganha selo pelo básico, que o jogador resolve com uma obra.
            guard let reason = state.survey.blocker(cell, in: state), state.levels[cell] == 0, [.noRoad, .noPower, .noWater].contains(reason) else { return nil }
            return Sign(cell: cell, symbol: Words.symbol(reason))
        }
    }

    var body: some View {
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size), side = min(20, max(8, camera.cell * 0.5))
            for sign in signs {
                let rect = camera.rect(sign.cell)
                guard rect.intersects(bounds) else { continue }
                let badge = CGRect(x: rect.maxX - side * 0.85, y: rect.minY - side * 0.15, width: side, height: side)
                context.fill(Path(ellipseIn: badge.insetBy(dx: -1, dy: -1)), with: .color(.white))
                context.fill(Path(ellipseIn: badge), with: .color(Palette.warning))
                context.draw(
                    Text(Image(systemName: sign.symbol)).font(.system(size: side * 0.55, weight: .bold)).foregroundStyle(.white),
                    at: CGPoint(x: badge.midX, y: badge.midY))
            }
        }
        .allowsHitTesting(false)
    }
}

/// Carros nas ruas, tantos quanto o trânsito pede. São só desenho: a conta é a da vistoria.
struct CarsDrawing {
    let state: AlvaraState
    let camera: Camera
    let time: Double

    func draw(in context: GraphicsContext, size: CGSize) {
        let side = camera.cell
        guard side >= 13 else { return }
        var light = Path(), dark = Path()
        let blocks = state.blocks, traffic = state.survey.traffic
        // Um carro segue reto pela rua: ele é a casa de onde saiu mais o tempo, e aparece onde há movimento.
        let shift = Int(time.rounded(.down)), part = time - time.rounded(.down)
        for row in camera.rows(size) {
            for column in camera.columns(size) {
                let cell = row * Land.width + column
                guard blocks[cell].isRoad, traffic[cell] > 0 else { continue }
                let lane = side * (blocks[cell] == .avenue ? 0.24 : 0.15), center = camera.center(cell)
                for way in 0..<4 {
                    let (dx, dy) = [(1, 0), (0, 1), (-1, 0), (0, -1)][way]
                    guard let next = Land.cell(column + dx, row + dy), blocks[next].isRoad else { continue }
                    let along = dx != 0 ? column * dx : row * dy, line = dx != 0 ? row : column + 100
                    let car = Self.hash(line * 4 + way, along - shift)
                    guard car % 100 < min(70, 6 + traffic[cell] / 2) else { continue }
                    let x = center.x + CGFloat(dx) * side * part - CGFloat(dy) * lane, y = center.y + CGFloat(dy) * side * part + CGFloat(dx) * lane
                    let long = side * 0.2, wide = side * 0.12
                    let rect = dx != 0 ? CGRect(x: x - long / 2, y: y - wide / 2, width: long, height: wide) : CGRect(x: x - wide / 2, y: y - long / 2, width: wide, height: long)
                    if car & 256 == 0 { light.addRect(rect) } else { dark.addRect(rect) }
                }
            }
        }
        context.fill(light, with: .color(Palette.hex(0xF7F3EA)))
        context.fill(dark, with: .color(Palette.hex(0xB5432E)))
    }

    static func hash(_ a: Int, _ b: Int) -> Int {
        var value = UInt64(truncatingIfNeeded: a &* 0x9E3779B1 &+ b &* 0x85EBCA77)
        value = (value ^ (value >> 29)) &* 0xBF58476D1CE4E5B9
        return Int(value >> 40)
    }
}
