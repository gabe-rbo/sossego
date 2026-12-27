import SuiteCore

/// Um ponto do papel, em quadradinhos: `x` para a direita e `y` para baixo.
public struct MapPoint: Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    fileprivate func toward(_ other: MapPoint, _ share: Double) -> MapPoint {
        MapPoint(x: x + (other.x - x) * share, y: y + (other.y - y) * share)
    }
}

/// Os contornos arredondados das regiões.
///
/// As fronteiras são cortadas nos pontos em que três regiões se encontram, e cada trecho é suavizado uma vez só. Como
/// as duas regiões usam o mesmo trecho, elas se encaixam sem folga nem sobra.
public struct MapOutline: Equatable, Sendable {
    /// Um trecho de fronteira entre duas regiões; `nil` do lado de fora do papel.
    public struct Border: Equatable, Sendable {
        public let regions: [Int?]
        public let points: [MapPoint]
    }

    public let borders: [Border]
    /// Por região: um contorno fechado e, se ela cerca outras, um a mais para cada buraco. Preencha com a regra par-ímpar.
    public let rings: [[[MapPoint]]]
    /// Por região, o lugar mais folgado para escrever nela e a distância dali até a fronteira.
    public let centers: [(point: MapPoint, room: Double)]

    public static func == (a: Self, b: Self) -> Bool { a.borders == b.borders }

    public init(of board: MapBoard) {
        let size = board.size
        let corners = GridSize(rows: size.rows + 1, columns: size.columns + 1)
        /// As regiões dos dois lados do traço que sai de um canto, ou `nil` se não há fronteira ali.
        func sides(_ corner: GridPoint, _ direction: GridDirection) -> [Int?]? {
            guard corners.contains(corner.moved(direction)) else { return nil }
            let start = min(corner, corner.moved(direction))
            let (a, b) = direction == .left || direction == .right
                ? (GridPoint(start.row - 1, start.column), start) : (GridPoint(start.row, start.column - 1), start)
            let (first, second) = (board.region(at: a), board.region(at: b))
            guard first != second else { return nil }
            return [first, second].sorted { ($0 ?? -1) < ($1 ?? -1) }
        }
        func exits(_ corner: GridPoint) -> [GridDirection] { GridDirection.allCases.filter { sides(corner, $0) != nil } }

        // MARK: Trechos
        struct Step: Hashable { let from: GridPoint, direction: GridDirection }
        var walked: Set<Step> = []
        var arcs: [(regions: [Int?], corners: [GridPoint])] = []
        func walk(from start: GridPoint, _ first: GridDirection) {
            guard !walked.contains(Step(from: start, direction: first)) else { return }
            var path = [start], direction = first
            while true {
                let corner = path.last!, next = corner.moved(direction)
                walked.insert(Step(from: corner, direction: direction))
                walked.insert(Step(from: next, direction: direction.opposite))
                path.append(next)
                let ways = exits(next)
                if next == start || ways.count != 2 { break }
                direction = ways.first { $0 != direction.opposite }!
            }
            arcs.append((sides(start, first)!, path))
        }
        // Primeiro os trechos entre encontros; o que sobra são voltas inteiras.
        for corner in corners.points where exits(corner).count > 2 { exits(corner).forEach { walk(from: corner, $0) } }
        for corner in corners.points where exits(corner).count == 2 { exits(corner).forEach { walk(from: corner, $0) } }

        borders = arcs.map { arc in
            Border(regions: arc.regions, points: Self.smooth(arc.corners, isRing: arc.corners.first == arc.corners.last
                && exits(arc.corners[0]).count == 2))
        }

        // MARK: Contornos fechados
        var rings = Array(repeating: [[MapPoint]](), count: board.regionCount)
        for region in 0..<board.regionCount {
            var left = arcs.indices.filter { arcs[$0].regions.contains(region) }
            while let first = left.popLast() {
                var ring = borders[first].points, end = arcs[first].corners.last!
                while end != arcs[first].corners[0],
                      let position = left.firstIndex(where: { arcs[$0].corners[0] == end || arcs[$0].corners.last == end }) {
                    let next = left.remove(at: position)
                    let isForward = arcs[next].corners[0] == end
                    ring += (isForward ? borders[next].points : borders[next].points.reversed()).dropFirst()
                    end = isForward ? arcs[next].corners.last! : arcs[next].corners[0]
                }
                ring.removeLast()
                rings[region].append(ring)
            }
        }
        self.rings = rings
        centers = (0..<board.regionCount).map { Self.center(of: $0, board) }
    }

    /// A região para onde uma seta leva: a mais próxima daquele lado, medida entre os centros.
    ///
    /// Se nenhuma está bem naquela direção, serve a que se desvia menos. Assim nenhuma região fica fora de alcance.
    public func region(from region: Int, _ direction: GridDirection) -> Int? {
        let start = centers[region].point
        func reach(_ other: Int) -> (ahead: Double, aside: Double) {
            let x = centers[other].point.x - start.x, y = centers[other].point.y - start.y
            return switch direction {
            case .up: (-y, abs(x))
            case .down: (y, abs(x))
            case .left: (-x, abs(y))
            case .right: (x, abs(y))
            }
        }
        let ahead = centers.indices.filter { reach($0).ahead > 0 }
        let aligned = ahead.filter { reach($0).aside <= reach($0).ahead }
        return (aligned.isEmpty ? ahead : aligned)
            .min { reach($0).ahead + 2 * reach($0).aside < reach($1).ahead + 2 * reach($1).aside }
    }

    /// Liga os pontos médios dos traços, o que transforma escadas em diagonais, e depois corta as quinas duas vezes.
    /// As pontas ficam no lugar, para que os trechos vizinhos se encontrem.
    private static func smooth(_ corners: [GridPoint], isRing: Bool) -> [MapPoint] {
        let raw = corners.map { MapPoint(x: Double($0.column), y: Double($0.row)) }
        var points = zip(raw, raw.dropFirst()).map { $0.toward($1, 0.5) }
        if isRing { points.append(points[0]) } else { points = [raw[0]] + points + [raw.last!] }
        for _ in 0..<2 {
            var next: [MapPoint] = isRing ? [] : [points[0]]
            for (a, b) in zip(points, points.dropFirst()) { next += [a.toward(b, 0.25), a.toward(b, 0.75)] }
            next.append(isRing ? next[0] : points.last!)
            points = next
        }
        return points
    }

    /// Procura em meios quadradinhos o ponto mais longe de tudo o que não é da região.
    private static func center(of region: Int, _ board: MapBoard) -> (point: MapPoint, room: Double) {
        let size = board.size
        let own = size.points.filter { board.region(at: $0) == region }
        let around = Set(own.flatMap { cell in
            (-1...1).flatMap { row in (-1...1).map { GridPoint(cell.row + row, cell.column + $0) } }
        }).filter { board.region(at: $0) != region }
        let middle = MapPoint(
            x: own.reduce(0) { $0 + Double($1.column) + 0.5 } / Double(own.count),
            y: own.reduce(0) { $0 + Double($1.row) + 0.5 } / Double(own.count))
        func distance(_ p: MapPoint, _ q: MapPoint) -> Double { ((p.x - q.x) * (p.x - q.x) + (p.y - q.y) * (p.y - q.y)).squareRoot() }
        var best: (point: MapPoint, room: Double, offset: Double)?
        for cell in own {
            for (dx, dy) in [(0.5, 0.5), (1, 0.5), (0.5, 1), (1, 1)] {
                let point = MapPoint(x: Double(cell.column) + dx, y: Double(cell.row) + dy)
                let room = around.map { other in
                    distance(point, MapPoint(
                        x: min(max(point.x, Double(other.column)), Double(other.column + 1)),
                        y: min(max(point.y, Double(other.row)), Double(other.row + 1))))
                }.min() ?? 1
                let offset = distance(point, middle)
                if best == nil || (-room, offset) < (-best!.room, best!.offset) { best = (point, room, offset) }
            }
        }
        return (best!.point, best!.room)
    }
}
