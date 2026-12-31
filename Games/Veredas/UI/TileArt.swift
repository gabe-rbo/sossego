import SuiteCore
import SwiftUI
import VeredasRules

/// O desenho de um tipo de peça em um quadrado de lado 1, sem giro: contornos, árvores e os pontos em que cabe uma
/// bandeirinha. Calculado uma vez por tipo.
struct TileArt: Sendable {
    struct Tree: Sendable {
        let center: CGPoint
        let radius: CGFloat
        let isIpe: Bool
    }

    let forests: [Path]
    let trees: [Tree]
    /// Trilhas, na ordem de `Tile.segments`.
    let trails: [Path]
    /// Trilhas de uma borda só que acabam em um rancho.
    let ranches: [CGPoint]
    let hasCrossing: Bool
    /// A trilha que passa por cima de outra ou do rio.
    let bridge: Int?
    let river: Path?
    /// A nascente ou a lagoa.
    let pond: (center: CGPoint, radius: CGFloat)?
    let garden: (center: CGPoint, radius: CGFloat)?
    let hasLookout: Bool
    /// Onde fica a bandeirinha de cada trecho.
    let spots: [CGPoint]

    static let all = Tile.all.indices.map { TileArt(kind: $0) }

    static let lookoutRadius: CGFloat = 0.17
    static let trailWidth: CGFloat = 0.09
    static let riverWidth: CGFloat = 0.15
    private static let middles = [CGPoint(x: 0.5, y: 0), CGPoint(x: 1, y: 0.5), CGPoint(x: 0.5, y: 1), CGPoint(x: 0, y: 0.5)]
    private static let corners = [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 0), CGPoint(x: 1, y: 1), CGPoint(x: 0, y: 1)]
    private static let center = CGPoint(x: 0.5, y: 0.5)

    private init(kind: Int) {
        let tile = Tile.all[kind]
        let forestSegments = tile.segments.filter { $0.landmark == .forest }
        let trailSegments = tile.segments.filter { $0.landmark == .trail }
        forests = forestSegments.map { Self.forest($0) }
        hasLookout = tile.hasLookout
        // No rio, só a trilha que sai de uma margem e chega à outra precisa de ponte.
        let crossesRiver = tile.river == 0b0101 && trailSegments.contains { $0.reaches(1) }
        bridge = crossesRiver ? 0 : trailSegments.count == 2 && trailSegments.allSatisfy { $0.edges.nonzeroBitCount == 2 } ? 1 : nil
        hasCrossing = tile.junctions.contains { group in group.count { tile.segments[$0].landmark == .trail } > 2 }

        var ranches: [CGPoint] = []
        func line(_ ends: [Int]) -> Path {
            var path = Path()
            path.move(to: Self.middles[ends[0]])
            if ends.count == 1 {
                path.addLine(to: Self.center)
            } else if ends[1] - ends[0] == 2 {
                path.addLine(to: Self.middles[ends[1]])
            } else {
                path.addCurve(to: Self.middles[ends[1]], control1: Self.mix(Self.middles[ends[0]], Self.center, 0.7),
                              control2: Self.mix(Self.middles[ends[1]], Self.center, 0.7))
            }
            return path
        }
        trails = trailSegments.map { segment in
            let ends = (0..<4).filter(segment.reaches)
            // Do outro lado da ponte, a trilha acaba na mata.
            if ends.count == 1, crossesRiver { return line([ends[0], (ends[0] + 2) % 4].sorted()) }
            if ends.count == 1, tile.junctions.isEmpty, !tile.hasLookout { ranches.append(Self.center) }
            return line(ends)
        }
        self.ranches = ranches
        let river = tile.river == 0 ? nil : line((0..<4).filter { tile.river & (1 << $0) != 0 })
        self.river = river
        pond = tile.river.nonzeroBitCount == 1 ? (Self.center, kind == Tile.spring ? 0.13 : 0.25) : nil

        let layout = Self.spots(tile: tile, forests: forests, trails: trails, river: river, pond: pond?.radius,
                                hasRanch: !ranches.isEmpty)
        let spots = layout.spots
        garden = layout.garden
        self.spots = spots
        var random = SeededGenerator(seed: UInt64(kind) &* 7919 &+ 3)
        var trees: [Tree] = []
        for (index, forest) in forests.map(Self.enlarged).enumerated() {
            var own: [Tree] = []
            for _ in 0..<260 {
                let point = CGPoint(x: CGFloat(random.int(below: 1000)) / 1000, y: CGFloat(random.int(below: 1000)) / 1000)
                let radius = 0.05 + CGFloat(random.int(below: 25)) / 1000
                let isInside = (0..<8).allSatisfy { step in
                    let angle = Double(step) * .pi / 4
                    let edge = CGPoint(x: point.x + cos(angle) * radius * 1.15, y: point.y + sin(angle) * radius * 1.15)
                    return forest.contains(Self.enlarged(edge)) && (0.01...0.99).contains(edge.x) && (0.01...0.99).contains(edge.y)
                }
                guard isInside, own.allSatisfy({ Self.distance($0.center, point) > ($0.radius + radius) * 0.92 })
                else { continue }
                own.append(Tree(center: point, radius: radius, isIpe: false))
            }
            // Os ipês ficam longe da bandeirinha, para não sumirem embaixo dela.
            let far = own.indices.sorted { Self.distance(own[$0].center, spots[index]) > Self.distance(own[$1].center, spots[index]) }
            for pick in far.prefix(forestSegments[index].ipes) {
                own[pick] = Tree(center: own[pick].center, radius: 0.085, isIpe: true)
            }
            trees += own
        }
        self.trees = trees.filter { !$0.isIpe } + trees.filter(\.isIpe)
    }

    /// `Path.contains` troca curvas por retas em desenhos pequenos demais, então pergunta em um maior.
    private static let zoom: CGFloat = 400
    private static func enlarged(_ path: Path) -> Path { path.applying(CGAffineTransform(scaleX: zoom, y: zoom)) }
    private static func enlarged(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x * zoom, y: point.y * zoom) }

    private static func mix(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }

    private static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    /// Segue as bordas da mata e, nas outras, faz uma curva para dentro da peça.
    private static func forest(_ segment: Tile.Segment) -> Path {
        var path = Path()
        guard segment.edges != 15 else { return Path(CGRect(x: 0, y: 0, width: 1, height: 1)) }
        // Começa na borda da mata que vem logo depois de uma que não é.
        let first = (0..<4).first { segment.reaches($0) && !segment.reaches(($0 + 3) % 4) }!
        path.move(to: corners[first])
        var edge = first
        while edge < first + 4 {
            if segment.reaches(edge % 4) {
                path.addLine(to: corners[(edge + 1) % 4])
                edge += 1
                continue
            }
            var run = 1
            while edge + run < first + 4, !segment.reaches((edge + run) % 4) { run += 1 }
            let start = corners[edge % 4], end = corners[(edge + run) % 4]
            if run == 2 {
                let away = corners[(edge + 1) % 4]
                path.addQuadCurve(to: end, control: CGPoint(x: 0.5 + (0.5 - away.x) * 0.26, y: 0.5 + (0.5 - away.y) * 0.26))
            } else {
                // Da borda em que a curva se apoia para o meio da peça.
                let base = run == 1 ? middles[edge % 4] : middles[first]
                let inward = CGPoint(x: (0.5 - base.x) * 2 * 0.36, y: (0.5 - base.y) * 2 * 0.36)
                func control(_ corner: CGPoint) -> CGPoint {
                    let along = mix(corner, base, 0.76)
                    return CGPoint(x: along.x + inward.x, y: along.y + inward.y)
                }
                path.addCurve(to: end, control1: control(start), control2: control(end))
            }
            edge += run
        }
        path.closeSubpath()
        return path
    }

    /// O ponto mais folgado de cada trecho, achado em um desenho de 32 por 32 casas.
    private static func spots(tile: Tile, forests: [Path], trails: [Path], river: Path?, pond: CGFloat?, hasRanch: Bool)
        -> (spots: [CGPoint], garden: (center: CGPoint, radius: CGFloat)?) {
        let side = 32
        func point(_ index: Int) -> CGPoint {
            CGPoint(x: (CGFloat(index % side) + 0.5) / CGFloat(side), y: (CGFloat(index / side) + 0.5) / CGFloat(side))
        }
        let forests = forests.map(enlarged)
        let bands = trails.map { enlarged($0).strokedPath(StrokeStyle(lineWidth: trailWidth * 1.3 * zoom)) }
            + (river.map { [enlarged($0).strokedPath(StrokeStyle(lineWidth: riverWidth * 1.3 * zoom))] } ?? [])
        // -1: campo ainda sem dono; -2: nada.
        var labels = (0..<side * side).map { index -> Int in
            let point = point(index)
            if tile.hasLookout, distance(point, center) < lookoutRadius { return -2 }
            if let forest = forests.firstIndex(where: { $0.contains(enlarged(point)) }) { return forest }
            if bands.contains(where: { $0.contains(enlarged(point)) }) { return -2 }
            if !tile.junctions.isEmpty, forests.isEmpty || trails.count > 2, distance(point, center) < 0.1 { return -2 }
            if hasRanch, distance(point, center) < 0.12 { return -2 }
            if let pond, distance(point, center) < pond * 1.1 { return -2 }
            return -1
        }
        for (index, segment) in tile.segments.enumerated() where segment.landmark == .meadow {
            var stack: [Int] = []
            for half in 0..<8 where segment.halves & (1 << half) != 0 {
                let along = half % 2 == 0 ? side / 4 : side * 3 / 4
                stack.append([along, along * side + side - 1, (side - 1) * side + side - 1 - along,
                              (side - 1 - along) * side][half / 2])
            }
            while let cell = stack.popLast() {
                guard labels[cell] == -1 else { continue }
                labels[cell] = index
                if cell % side > 0 { stack.append(cell - 1) }
                if cell % side < side - 1 { stack.append(cell + 1) }
                if cell >= side { stack.append(cell - side) }
                if cell < side * (side - 1) { stack.append(cell + side) }
            }
        }
        /// A casa mais longe de tudo o que não é do trecho, e a que distância.
        func roomiest(_ index: Int) -> (room: Double, point: CGPoint) {
            let own = labels.indices.filter { labels[$0] == index }
            var best = (room: -1.0, point: center)
            for cell in own where cell % 2 == 0 {
                let here = point(cell)
                var room = min(here.x, here.y, 1 - here.x, 1 - here.y) + 0.02
                for other in labels.indices where labels[other] != index {
                    room = min(room, distance(here, point(other)))
                    if room <= best.room { break }
                }
                if room > best.room { best = (room, here) }
            }
            return best
        }
        var garden: (center: CGPoint, radius: CGFloat)?
        if tile.hasGarden {
            // No campo mais folgado; a bandeirinha do campo vai para o que sobrar dele.
            let best = tile.segments.indices.filter { tile.segments[$0].landmark == .meadow }.map(roomiest)
                .max { $0.room < $1.room }!
            garden = (best.point, min(0.14, best.room * 0.8))
            for cell in labels.indices where distance(point(cell), best.point) < garden!.radius * 1.15 { labels[cell] = -2 }
        }
        let spots = tile.segments.enumerated().map { index, segment -> CGPoint in
            switch segment.landmark {
            case .lookout: return center
            case .garden: return garden!.center
            case .trail:
                let ends = (0..<4).filter(segment.reaches)
                // Longe do meio, onde outra trilha pode passar.
                if ends.count == 1 { return mix(middles[ends[0]], center, 0.42) }
                if ends[1] - ends[0] == 2 { return mix(middles[ends[0]], center, trails.count == 2 || river != nil ? 0.45 : 1) }
                return mix(mix(middles[ends[0]], middles[ends[1]], 0.5), center, 0.52)
            case .forest, .meadow:
                return roomiest(index).point
            }
        }
        return (spots, garden)
    }

    /// O ponto de um trecho depois de girar a peça.
    func spot(_ segment: Int, rotation: Int) -> CGPoint {
        (0..<rotation).reduce(spots[segment]) { point, _ in CGPoint(x: 1 - point.y, y: point.x) }
    }
}
