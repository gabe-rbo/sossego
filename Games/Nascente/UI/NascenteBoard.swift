import NascenteRules
import SuiteUI
import SwiftUI

/// Onde cada casa fica na tela.
struct HexFrame {
    let grid: HexGrid
    /// O lado do hexágono.
    let unit: CGFloat
    private let origin: CGPoint

    init(_ grid: HexGrid, in size: CGSize) {
        self.grid = grid
        let wide = sqrt(3) * (CGFloat(grid.width) + 0.5), tall = 1.5 * CGFloat(grid.height) + 0.5
        unit = max(1, min((size.width - 8) / wide, (size.height - 8) / tall))
        origin = CGPoint(x: (size.width - unit * wide) / 2, y: (size.height - unit * tall) / 2)
    }

    func center(_ tile: Int) -> CGPoint {
        let row = tile / grid.width, column = tile % grid.width
        return CGPoint(x: origin.x + unit * sqrt(3) * (CGFloat(column) + (row % 2 == 1 ? 1 : 0.5)), y: origin.y + unit * (1 + 1.5 * CGFloat(row)))
    }

    /// O canto `index`, a partir do de cima, no sentido do relógio. O lado `n` vai do canto `n` ao seguinte.
    func corner(_ center: CGPoint, _ index: Int, _ scale: CGFloat = 1) -> CGPoint {
        let angle = CGFloat.pi / 3 * CGFloat(index) - .pi / 2
        return CGPoint(x: center.x + unit * scale * cos(angle), y: center.y + unit * scale * sin(angle))
    }

    func hex(_ tile: Int, _ scale: CGFloat = 1) -> Path {
        let center = center(tile)
        var path = Path()
        path.addLines((0..<6).map { corner(center, $0, scale) })
        path.closeSubpath()
        return path
    }

    func tile(at point: CGPoint) -> Int? {
        let near = (0..<grid.count).min { distance(point, $0) < distance(point, $1) }
        return near.flatMap { hex($0).contains(point) ? $0 : nil }
    }

    private func distance(_ point: CGPoint, _ tile: Int) -> CGFloat {
        let center = center(tile)
        return hypot(point.x - center.x, point.y - center.y)
    }
}

/// O que destacar no mapa.
struct Highlights: Equatable {
    var selected: Int?
    /// Onde a tropa escolhida pode parar.
    var reach: Set<Int> = []
    /// Quem ela pode atacar.
    var targets: Set<Int> = []
    /// Tropas próprias que ainda podem agir.
    var ready: Set<Int> = []
    /// Casas próprias que já dá para trabalhar.
    var workable: Set<Int> = []
}

/// Só o que muda com obras e fronteiras: o desenho mais pesado não se refaz a cada passo.
private struct Land: View, Equatable {
    let grid: NascenteOptions.Size
    let terrain: [Terrain], goods: [Goods], works: [Work?], roads: TileSet, owner: [Int8], villages: [Village]

    var body: some View {
        Canvas { context, size in
            let frame = HexFrame(grid.grid, in: size), map = grid.grid, sites = Set(villages.map(\.tile))
            for tile in terrain.indices { context.fill(frame.hex(tile, 0.985), with: .color(NascenteStyle.ground(terrain[tile]))) }
            for tile in terrain.indices where roads.contains(tile) { drawRoad(context, frame, tile, sites) }
            for tile in terrain.indices { NascenteStyle.drawLand(context, terrain[tile], goods[tile], works[tile], at: frame.center(tile), unit: frame.unit) }
            for tile in terrain.indices where owner[tile] >= 0 {
                let color = NascenteStyle.people(Int(owner[tile])), center = frame.center(tile)
                context.fill(frame.hex(tile), with: .color(color.opacity(0.13)))
                for side in 0..<6 where map.neighbor(tile, side: side).map({ owner[$0] != owner[tile] }) ?? true {
                    var line = Path()
                    line.move(to: frame.corner(center, side, 0.93))
                    line.addLine(to: frame.corner(center, side + 1, 0.93))
                    context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: max(1.5, frame.unit * 0.12), lineCap: .round))
                }
            }
        }
    }

    private func drawRoad(_ context: GraphicsContext, _ frame: HexFrame, _ tile: Int, _ sites: Set<Int>) {
        let center = frame.center(tile), style = StrokeStyle(lineWidth: frame.unit * 0.24, lineCap: .round)
        var path = Path()
        for next in grid.grid.neighbors[tile] where roads.contains(next) || sites.contains(next) {
            let other = frame.center(next)
            path.move(to: center)
            // Entre duas estradas cada casa desenha a sua metade; até a vila, o caminho todo.
            path.addLine(to: sites.contains(next) ? CGPoint(x: center.x + (other.x - center.x) * 0.62, y: center.y + (other.y - center.y) * 0.62) : CGPoint(x: (center.x + other.x) / 2, y: (center.y + other.y) / 2))
        }
        if path.isEmpty { path.addEllipse(in: CGRect(x: center.x - 1, y: center.y - 1, width: 2, height: 2)) }
        context.stroke(path, with: .color(NascenteStyle.road), style: style)
    }
}

struct NascenteBoard: View {
    let state: NascenteState
    let highlights: Highlights
    let cursor: Int?
    @Binding var hovered: Int?
    /// O ataque que acabou de acontecer à vista.
    let strike: Strike?
    /// O que aconteceria atacando a casa apontada.
    let forecast: (Int) -> Strike?
    let describe: (Int) -> String
    let act: (Int) -> Void

    var body: some View {
        GeometryReader { space in
            let frame = HexFrame(state.grid, in: space.size)
            ZStack {
                Land(grid: state.options.size, terrain: state.terrain, goods: state.goods, works: state.works, roads: state.roads, owner: state.owner, villages: state.villages).equatable()
                Canvas { context, size in draw(context, frame, size) }
            }
            .contentShape(.rect)
            .onContinuousHover { phase in
                let next = if case .active(let location) = phase { frame.tile(at: location) } else { nil as Int? }
                if next != hovered { hovered = next }
            }
            .gesture(SpatialTapGesture().onEnded { tap in if let tile = frame.tile(at: tap.location) { act(tile) } })
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mapa")
        .accessibilityChildren {
            ForEach(state.terrain.indices.filter { state.terrain[$0] != .unknown }, id: \.self) { tile in
                Button(describe(tile)) { act(tile) }
            }
        }
    }

    private func draw(_ context: GraphicsContext, _ frame: HexFrame, _ size: CGSize) {
        let unit = frame.unit, pointed = hovered ?? cursor
        for tile in highlights.reach {
            context.fill(frame.hex(tile, 0.9), with: .color(.white.opacity(0.28)))
            context.stroke(frame.hex(tile, 0.86), with: .color(NascenteStyle.people(0).opacity(0.8)), style: StrokeStyle(lineWidth: max(1, unit * 0.07), dash: [unit * 0.2, unit * 0.16]))
        }
        for tile in highlights.workable where !highlights.reach.contains(tile) {
            let center = frame.center(tile), spot = CGPoint(x: center.x + unit * 0.5, y: center.y - unit * 0.46), radius = max(4, unit * 0.24)
            context.fill(Path(ellipseIn: CGRect(x: spot.x - radius, y: spot.y - radius, width: 2 * radius, height: 2 * radius)), with: .color(NascenteStyle.people(0)))
            NascenteStyle.drawSymbol(context, "plus", at: spot, size: radius * 1.15, color: NascenteStyle.onPeople)
        }
        for tile in highlights.targets { context.stroke(frame.hex(tile, 0.88), with: .color(NascenteStyle.target), lineWidth: max(2, unit * 0.15)) }
        for village in state.villages { NascenteStyle.drawVillage(context, village, at: frame.center(village.tile), unit: unit, isOccupied: state.troop(at: village.tile) != nil) }
        for troop in state.troops {
            let isHome = state.village(at: troop.tile) != nil
            var center = frame.center(troop.tile)
            if isHome { center = CGPoint(x: center.x + unit * 0.24, y: center.y + unit * 0.24) }
            let radius = unit * (isHome ? 0.44 : 0.56)
            if highlights.ready.contains(troop.tile) {
                context.stroke(NascenteStyle.token(troop.owner, center, radius + max(2, unit * 0.13)), with: .color(NascenteStyle.people(troop.owner)), lineWidth: max(1, unit * 0.07))
            }
            NascenteStyle.drawTroop(context, troop, at: center, radius: radius, isSpent: troop.owner == 0 && state.turn == 0 && state.phase == .act && !highlights.ready.contains(troop.tile))
        }
        if let selected = highlights.selected {
            context.stroke(frame.hex(selected, 0.94), with: .color(.white), lineWidth: max(3, unit * 0.22))
            context.stroke(frame.hex(selected, 0.94), with: .color(Theme.selection), lineWidth: max(2, unit * 0.13))
        }
        if let strike { drawStrike(context, frame, strike) }
        if let pointed {
            context.stroke(frame.hex(pointed, 0.9), with: .color(NascenteStyle.ink.opacity(0.8)), lineWidth: max(1.2, unit * 0.08))
            if let result = forecast(pointed) {
                let answer = result.answer > 0 ? ", leva \(result.answer)" : ""
                drawPlate(context, result.killsDefender ? "derruba" : "tira \(result.damage)\(answer)", above: frame.center(pointed), unit: unit, size: size)
            }
        }
    }

    private func drawStrike(_ context: GraphicsContext, _ frame: HexFrame, _ strike: Strike) {
        let a = frame.center(strike.from), b = frame.center(strike.to), length = hypot(b.x - a.x, b.y - a.y), unit = frame.unit
        guard length > 0 else { return }
        let (dx, dy) = ((b.x - a.x) / length, (b.y - a.y) / length)
        let start = CGPoint(x: a.x + dx * unit * 0.62, y: a.y + dy * unit * 0.62), end = CGPoint(x: b.x - dx * unit * 0.6, y: b.y - dy * unit * 0.6)
        var line = Path(), head = Path()
        line.move(to: start)
        line.addLine(to: end)
        head.addLines([end, CGPoint(x: end.x - (dx + dy * 0.7) * unit * 0.35, y: end.y - (dy - dx * 0.7) * unit * 0.35), CGPoint(x: end.x - (dx - dy * 0.7) * unit * 0.35, y: end.y - (dy + dx * 0.7) * unit * 0.35)])
        head.closeSubpath()
        for (color, width) in [(Color.white, unit * 0.3), (NascenteStyle.people(strike.attacker), unit * 0.16)] {
            context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
            context.stroke(head, with: .color(color), style: StrokeStyle(lineWidth: width * 0.8, lineJoin: .round))
        }
        context.fill(head, with: .color(NascenteStyle.people(strike.attacker)))
        drawLoss(context, strike.damage, at: b, unit)
        if strike.answer > 0 { drawLoss(context, strike.answer, at: a, unit) }
    }

    private func drawLoss(_ context: GraphicsContext, _ loss: Int, at center: CGPoint, _ unit: CGFloat) {
        let spot = CGPoint(x: center.x + unit * 0.62, y: center.y - unit * 0.62), radius = max(10, unit * 0.46)
        context.fill(Path(ellipseIn: CGRect(x: spot.x - radius, y: spot.y - radius, width: 2 * radius, height: 2 * radius)), with: .color(Color(light: 0xB3261A, dark: 0xB3261A)))
        context.draw(Text("−\(loss)").font(.system(size: max(10, radius), weight: .bold, design: .rounded)).foregroundStyle(.white), at: spot)
    }

    private func drawPlate(_ context: GraphicsContext, _ text: String, above center: CGPoint, unit: CGFloat, size: CGSize) {
        let label = context.resolve(Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(NascenteStyle.ink)), extent = label.measure(in: size)
        let width = extent.width + 12, height = extent.height + 5
        let y = center.y - unit * 1.05 - height < 2 ? center.y + unit * 1.05 : center.y - unit * 1.05 - height
        let box = CGRect(x: min(max(2, center.x - width / 2), size.width - width - 2), y: y, width: width, height: height)
        context.fill(Path(roundedRect: box, cornerRadius: 5), with: .color(NascenteStyle.panel))
        context.stroke(Path(roundedRect: box, cornerRadius: 5), with: .color(NascenteStyle.ink.opacity(0.35)), lineWidth: 1)
        context.draw(label, at: CGPoint(x: box.midX, y: box.midY))
    }
}
