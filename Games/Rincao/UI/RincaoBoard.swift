import RincaoRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Um lugar do mapa que pode ser clicado.
enum Spot: Hashable {
    case corner(Int), edge(Int), tile(Int)
}

/// Do mapa para a tela. O mapa mede a meia largura e a meia altura de um hexágono.
struct BoardFrame {
    let terrain: Terrain
    let side: CGFloat
    private let origin: CGPoint

    /// Beira do rio em volta dos terrenos, em lados de hexágono.
    private static let margin: CGFloat = 0.95

    init(_ terrain: Terrain, in size: CGSize) {
        self.terrain = terrain
        let xs = terrain.corners.map(\.x), ys = terrain.corners.map(\.y)
        let half = CGFloat(3).squareRoot() / 2
        let width = CGFloat(xs.max()! - xs.min()!) * half, height = CGFloat(ys.max()! - ys.min()!) / 2
        side = min(size.width / (width + 2 * Self.margin), size.height / (height + 2 * Self.margin))
        origin = CGPoint(x: size.width / 2 - CGFloat(xs.max()! + xs.min()!) / 2 * half * side,
                         y: size.height / 2 - CGFloat(ys.max()! + ys.min()!) / 4 * side)
    }

    func point(_ point: Terrain.Point) -> CGPoint {
        CGPoint(x: origin.x + CGFloat(point.x) * CGFloat(3).squareRoot() / 2 * side, y: origin.y + CGFloat(point.y) / 2 * side)
    }

    func corner(_ index: Int) -> CGPoint { point(terrain.corners[index]) }
    func tile(_ index: Int) -> CGPoint { point(terrain.tiles[index]) }

    func middle(ofEdge edge: Int) -> CGPoint {
        let (a, b) = (corner(terrain.ends[edge][0]), corner(terrain.ends[edge][1]))
        return CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
    }

    func place(_ spot: Spot) -> CGPoint {
        switch spot {
        case .corner(let index): corner(index)
        case .edge(let index): middle(ofEdge: index)
        case .tile(let index): tile(index)
        }
    }

    /// O lugar permitido mais perto do ponteiro, se estiver ao alcance.
    func nearest(_ location: CGPoint, of spots: Set<Spot>) -> Spot? {
        func distance(_ spot: Spot) -> CGFloat {
            let place = place(spot)
            return hypot(place.x - location.x, place.y - location.y)
        }
        func reach(_ spot: Spot) -> CGFloat { if case .tile = spot { side * 0.87 } else { side * 0.42 } }
        return spots.filter { distance($0) <= reach($0) }.min { distance($0) < distance($1) }
    }

    /// Para onde aponta o porto daquela beira: para longe da terra.
    func outward(_ edge: Int) -> CGVector {
        let pair = terrain.ends[edge], middle = middle(ofEdge: edge)
        let land = terrain.cornersOfTile.firstIndex { ring in
            (0..<6).contains { ring[$0] == pair[0] } && (0..<6).contains { ring[$0] == pair[1] }
        }!
        let center = tile(land), length = hypot(middle.x - center.x, middle.y - center.y)
        return CGVector(dx: (middle.x - center.x) / length, dy: (middle.y - center.y) / length)
    }
}

/// O vale visto de cima. O fundo só é refeito quando muda o tamanho ou o mapa.
struct RincaoBoard: View {
    let table: RincaoTable
    /// Onde dá para agir agora.
    let spots: Set<Spot>
    /// O lugar escolhido pelo teclado.
    let cursor: Spot?
    /// O terreno já escolhido para o Saci, enquanto falta dizer de quem tirar.
    let marked: Int?
    let act: (Spot) -> Void

    @State private var hovered: Spot?

    var body: some View {
        GeometryReader { space in
            let frame = BoardFrame(table.terrain, in: space.size)
            ZStack {
                Ground(lands: table.lands, numbers: table.numbers, ports: table.ports, map: table.options.map).equatable()
                Canvas { context, _ in draw(context, frame) }
            }
            .contentShape(.rect)
            .onContinuousHover { phase in
                let next: Spot? = if case .active(let location) = phase { frame.nearest(location, of: spots) } else { nil }
                if next != hovered { hovered = next }
            }
            .gesture(SpatialTapGesture().onEnded { tap in
                if let spot = frame.nearest(tap.location, of: spots) { act(spot) }
            })
            .help(help)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mapa do vale")
        .accessibilityValue(summary)
        .accessibilityActions {
            ForEach(Array(spots).sorted { order($0) < order($1) }.prefix(40), id: \.self) { spot in
                Button(name(spot)) { act(spot) }
            }
        }
    }

    private func order(_ spot: Spot) -> Int {
        switch spot {
        case .corner(let index): index
        case .edge(let index): 100 + index
        case .tile(let index): 300 + index
        }
    }

    private var help: String { hovered.map(name) ?? "" }

    /// O que há naquele lugar, em palavras.
    func name(_ spot: Spot) -> String { Self.describe(spot, table) }

    static func describe(_ spot: Spot, _ table: RincaoTable) -> String {
        let terrain = table.terrain
        func land(_ tile: Int) -> String { table.lands[tile].map { "\($0.land) \(table.numbers[tile])" } ?? "Lajedo" }
        func around(_ corner: Int) -> String {
            let tiles = terrain.tilesOfCorner[corner]
            return (0..<3).filter { tiles[$0] >= 0 }.map { land(tiles[$0]) }.joined(separator: ", ")
        }
        switch spot {
        case .tile(let tile):
            let neighbors = table.neighbors(ofTile: tile).map(RincaoText.name)
            return land(tile) + (neighbors.isEmpty ? "" : ". " + neighbors.joined(separator: ", "))
        case .corner(let corner):
            let port = table.ports.first { terrain.ends[$0.edge][0] == corner || terrain.ends[$0.edge][1] == corner }
            return around(corner) + (port.map { ". Porto: \($0.good.map { "2 por 1 de \($0.name)" } ?? "3 por 1")" } ?? "")
        case .edge(let edge): return "Estrada entre \(around(terrain.ends[edge][0])) e \(around(terrain.ends[edge][1]))"
        }
    }

    private var summary: String {
        table.seats.map { "\(RincaoText.name($0)): \(RincaoText.points(table.points($0)))" }.joined(separator: ". ")
            + (cursor.map { ". Escolhido: \(name($0))" } ?? "")
    }

    private func draw(_ context: GraphicsContext, _ frame: BoardFrame) {
        let terrain = table.terrain, side = frame.side, turn = table.turn
        let rolled = table.hasRolled ? table.dice.reduce(0, +) : 0
        for tile in table.lands.indices where table.numbers[tile] > 0 {
            RincaoStyle.drawNumber(context, table.numbers[tile], center: frame.tile(tile), side: side,
                                   isLit: table.numbers[tile] == rolled && tile != table.saci)
        }
        for case .tile(let tile) in spots {
            let shape = RincaoStyle.hexagon(frame.tile(tile), side * 0.9), isChosen = isChosen(.tile(tile))
            if isChosen { context.fill(shape, with: .color(.white.opacity(0.35))) }
            context.stroke(shape, with: .color(isChosen ? Theme.selection : .white.opacity(0.75)), lineWidth: side * (isChosen ? 0.1 : 0.05))
        }
        if let marked {
            context.stroke(RincaoStyle.hexagon(frame.tile(marked), side * 0.9), with: .color(Theme.selection), lineWidth: side * 0.1)
        }
        for edge in terrain.ends.indices {
            let (a, b) = (frame.corner(terrain.ends[edge][0]), frame.corner(terrain.ends[edge][1]))
            if let owner = table.owner(ofEdge: edge) {
                RincaoStyle.drawRoad(context, a, b, player: owner, side: side)
            } else if spots.contains(.edge(edge)) {
                if isChosen(.edge(edge)) {
                    RincaoStyle.drawRoad(context, a, b, player: turn, side: side, opacity: 0.8)
                    halo(context, frame.middle(ofEdge: edge), side * 0.34, side)
                } else {
                    var path = Path()
                    path.move(to: CGPoint(x: a.x + (b.x - a.x) * 0.28, y: a.y + (b.y - a.y) * 0.28))
                    path.addLine(to: CGPoint(x: a.x + (b.x - a.x) * 0.72, y: a.y + (b.y - a.y) * 0.72))
                    context.stroke(path, with: .color(RincaoStyle.ink.opacity(0.75)), style: StrokeStyle(lineWidth: side * 0.17, lineCap: .round))
                    context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: side * 0.1, lineCap: .round))
                }
            }
        }
        // Ao lado do número, que continua à vista.
        let isBeside = table.numbers[table.saci] > 0
        RincaoStyle.drawSaci(context, center: CGPoint(x: frame.tile(table.saci).x + (isBeside ? side * 0.57 : 0), y: frame.tile(table.saci).y),
                             side: isBeside ? side * 0.82 : side)
        for corner in terrain.corners.indices {
            let center = frame.corner(corner), spot = Spot.corner(corner)
            if let owner = table.owner(ofCorner: corner) {
                RincaoStyle.drawBuilding(context, isTown: table.isTown(corner), center: center, player: owner, side: side)
                if spots.contains(spot) { halo(context, center, side * 0.44, side, isStrong: isChosen(spot)) }
            } else if spots.contains(spot) {
                if isChosen(spot) {
                    RincaoStyle.drawBuilding(context, isTown: false, center: center, player: turn, side: side, opacity: 0.85)
                    halo(context, center, side * 0.42, side)
                } else {
                    let dot = circle(center, side * 0.14)
                    context.fill(dot, with: .color(.white))
                    context.stroke(dot, with: .color(RincaoStyle.ink.opacity(0.75)), lineWidth: side * 0.04)
                }
            }
        }
    }

    private func isChosen(_ spot: Spot) -> Bool { spots.contains(spot) && (hovered ?? cursor) == spot }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
    }

    private func halo(_ context: GraphicsContext, _ center: CGPoint, _ radius: CGFloat, _ side: CGFloat, isStrong: Bool = true) {
        context.stroke(circle(center, radius), with: .color(.white.opacity(0.9)), lineWidth: side * 0.11)
        context.stroke(circle(center, radius), with: .color(isStrong ? Theme.selection : RincaoStyle.ink.opacity(0.7)), lineWidth: side * (isStrong ? 0.07 : 0.03))
    }
}

/// Rio, terrenos e portos: não mudam durante a partida.
struct Ground: View, Equatable {
    let lands: [Good?]
    let numbers: [Int]
    let ports: [Harbor]
    let map: RincaoMap

    var body: some View {
        Canvas { context, size in
            let frame = BoardFrame(map.terrain, in: size), side = frame.side
            drawRiver(context, frame)
            for port in ports { drawPort(context, port, frame) }
            for tile in lands.indices {
                RincaoStyle.drawLand(context, lands[tile], center: frame.tile(tile), side: side, seed: tile * 7 + numbers[tile])
            }
        }
        .accessibilityHidden(true)
    }

    private func drawRiver(_ context: GraphicsContext, _ frame: BoardFrame) {
        let side = frame.side
        var land = Path()
        for place in map.terrain.tiles + map.terrain.lakes { land.addPath(RincaoStyle.hexagon(frame.point(place), side)) }
        // Água, areia da margem e terra, uma por cima da outra, com as curvas arredondadas.
        for (width, color) in [(1.42, RincaoStyle.ripple), (1.12, RincaoStyle.river), (0.26, RincaoStyle.bank)] {
            context.stroke(land, with: .color(color), style: StrokeStyle(lineWidth: side * width, lineCap: .round, lineJoin: .round))
        }
        context.fill(land, with: .color(RincaoStyle.bank))
        for lake in map.terrain.lakes {
            let center = frame.point(lake)
            context.fill(RincaoStyle.hexagon(center, side * 0.93), with: .color(RincaoStyle.river))
            for (x, y, width) in [(-0.3, -0.25, 0.5), (0.2, 0.05, 0.6), (-0.15, 0.35, 0.45)] {
                var wave = Path()
                wave.move(to: CGPoint(x: center.x + (x - width / 2) * side, y: center.y + y * side))
                wave.addQuadCurve(to: CGPoint(x: center.x + (x + width / 2) * side, y: center.y + y * side),
                                  control: CGPoint(x: center.x + x * side, y: center.y + (y - 0.14) * side))
                context.stroke(wave, with: .color(RincaoStyle.ripple), style: StrokeStyle(lineWidth: side * 0.05, lineCap: .round))
            }
        }
    }

    /// Dois pranchões saem dos cantos até uma placa com o que o porto troca.
    private func drawPort(_ context: GraphicsContext, _ port: Harbor, _ frame: BoardFrame) {
        let side = frame.side, away = frame.outward(port.edge), middle = frame.middle(ofEdge: port.edge)
        let sign = CGPoint(x: middle.x + away.dx * side * 0.5, y: middle.y + away.dy * side * 0.5)
        for end in 0..<2 {
            let corner = frame.corner(map.terrain.ends[port.edge][end])
            var plank = Path()
            plank.move(to: corner)
            plank.addLine(to: CGPoint(x: corner.x + (sign.x - corner.x) * 0.72, y: corner.y + (sign.y - corner.y) * 0.72))
            context.stroke(plank, with: .color(RincaoStyle.ink), style: StrokeStyle(lineWidth: side * 0.15, lineCap: .round))
            context.stroke(plank, with: .color(RincaoStyle.wood), style: StrokeStyle(lineWidth: side * 0.09, lineCap: .round))
        }
        let radius = side * 0.36
        let plate = Path(ellipseIn: CGRect(x: sign.x - radius, y: sign.y - radius, width: 2 * radius, height: 2 * radius))
        context.fill(plate, with: .color(RincaoStyle.paper))
        context.stroke(plate, with: .color(RincaoStyle.wood), lineWidth: side * 0.05)
        func write(_ text: String, _ size: CGFloat, _ y: CGFloat) {
            context.draw(Text(text).font(.system(size: max(10, side * size), weight: .bold, design: .rounded)).foregroundStyle(RincaoStyle.ink),
                         at: CGPoint(x: sign.x, y: sign.y + y * side))
        }
        if let good = port.good {
            RincaoStyle.drawGood(context, good, in: CGRect(x: sign.x - side * 0.14, y: sign.y - side * 0.31, width: side * 0.28, height: side * 0.28))
            write("2:1", 0.22, 0.13)
        } else {
            write("3:1", 0.27, 0)
        }
    }
}
