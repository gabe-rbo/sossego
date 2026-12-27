/// Um ponto do desenho do mapa, na escala em que os lugares foram escritos.
public struct MapPoint: Hashable, Sendable {
    public var x: Double
    public var y: Double
    public init(_ x: Double, _ y: Double) { (self.x, self.y) = (x, y) }
}

/// O desenho de um mapa: de poucos pontos escritos à mão saem terras de contorno irregular, quem encosta em quem, onde
/// fica a tropa de cada terra e que terra está debaixo do ponteiro. Só usa soma, produto, divisão e raiz, que dão o
/// mesmo resultado em qualquer máquina.
public struct WorldShape: Sendable {
    /// Pontos por unidade da escala do mapa.
    static let detail = 4

    public let width: Double
    public let height: Double
    let columns: Int
    let rows: Int
    /// A terra de cada ponto, ou -1 no mar.
    let labels: [Int8]
    /// Pares de terras que encostam, a menor antes.
    public let touching: [[Int]]
    /// O lugar mais folgado de cada terra, para a tropa.
    public let centers: [MapPoint]
    /// Distância desse lugar até a divisa mais próxima.
    public let clearance: [Double]
    /// Os contornos de cada terra, já arredondados.
    public let outlines: [[[MapPoint]]]
    /// Os contornos de cada região, que passam pelos mesmos pontos.
    public let regionOutlines: [[[MapPoint]]]

    struct Site {
        var x: Double, y: Double
        /// Até onde a terra avança sobre o mar.
        var reach: Double
        var region: Int
        /// Cercada de mar: a terra recua onde chegaria perto de outra região.
        var isIsland: Bool
    }

    init(width: Int, height: Int, sites: [Site], seed: UInt64) {
        let detail = Self.detail, columns = width * detail, rows = height * detail
        var labels = [Int8](repeating: -1, count: columns * rows), nearest = labels
        let bend = Noise(seed: seed), coast = Noise(seed: seed &+ 77)
        for row in 1..<(rows - 1) {
            for column in 1..<(columns - 1) {
                let x = (Double(column) + 0.5) / Double(detail), y = (Double(row) + 0.5) / Double(detail)
                // Entorta as divisas, que sem isso seriam retas.
                let px = x + 3.4 * bend.at(x / 7, y / 7) + 1.3 * bend.at(x / 2.6 + 40, y / 2.6)
                let py = y + 3.4 * bend.at(x / 7 + 90, y / 7) + 1.3 * bend.at(x / 2.6, y / 2.6 + 70)
                var best = -1, least = Double.infinity
                for (index, site) in sites.enumerated() {
                    let dx = px - site.x, dy = py - site.y, distance = dx * dx + dy * dy
                    if distance < least { (best, least) = (index, distance) }
                }
                nearest[row * columns + column] = Int8(best)
                // Perto da borda do papel a terra recua, para nenhum contorno sair cortado reto.
                let margin = min(x, y, Double(width) - x, Double(height) - y)
                let reach = sites[best].reach * (1 + 0.28 * coast.at(x / 4, y / 4)) * min(1, 0.55 + margin * 0.3)
                if least < reach * reach { labels[row * columns + column] = Int8(best) }
            }
        }
        Self.keepLargestPieces(&labels, columns, count: sites.count)
        Self.closeCracks(&labels, columns, rows, nearest, sites)
        Self.openStraits(&labels, columns, rows, sites)
        Self.keepLargestPieces(&labels, columns, count: sites.count)
        Self.fillPuddles(&labels, columns)
        self.width = Double(width)
        self.height = Double(height)
        self.columns = columns
        self.rows = rows
        self.labels = labels
        touching = Self.contacts(labels, columns, count: sites.count)
        (centers, clearance) = Self.roomiest(labels, columns, rows, count: sites.count)
        outlines = Self.trace(labels, columns, rows, groups: Array(sites.indices))
        regionOutlines = Self.trace(labels, columns, rows, groups: sites.map(\.region))
    }

    /// A terra em um ponto, ou `nil` no mar.
    public func territory(at point: MapPoint) -> Int? {
        let column = Int((point.x * Double(Self.detail)).rounded(.down)), row = Int((point.y * Double(Self.detail)).rounded(.down))
        guard (0..<columns).contains(column), (0..<rows).contains(row) else { return nil }
        let label = labels[row * columns + column]
        return label < 0 ? nil : Int(label)
    }

    // MARK: Contas

    /// O ruído deixa ilhotas soltas: cada terra fica com o maior pedaço, e o resto vira mar.
    private static func keepLargestPieces(_ labels: inout [Int8], _ columns: Int, count: Int) {
        var piece = [Int](repeating: -1, count: labels.count)
        var sizes: [(label: Int, size: Int)] = []
        for start in labels.indices where labels[start] >= 0 && piece[start] < 0 {
            var stack = [start], size = 0
            piece[start] = sizes.count
            while let place = stack.popLast() {
                size += 1
                for next in [place - 1, place + 1, place - columns, place + columns] where labels[next] == labels[start] && piece[next] < 0 {
                    piece[next] = sizes.count
                    stack.append(next)
                }
            }
            sizes.append((Int(labels[start]), size))
        }
        var largest = [Int](repeating: -1, count: count)
        for (index, piece) in sizes.enumerated() where largest[piece.label] < 0 || piece.size > sizes[largest[piece.label]].size {
            largest[piece.label] = index
        }
        for place in labels.indices where piece[place] >= 0 && largest[Int(labels[place])] != piece[place] { labels[place] = -1 }
    }

    /// Fecha as frestas de mar estreitas demais para parecerem mar: engorda a terra e emagrece de volta.
    private static func closeCracks(_ labels: inout [Int8], _ columns: Int, _ rows: Int, _ nearest: [Int8], _ sites: [Site]) {
        let reach = 3
        let disc = (-reach...reach).flatMap { dy in (-reach...reach).filter { $0 * $0 + dy * dy <= reach * reach }.map { dy * columns + $0 } }
        var fat = [Bool](repeating: false, count: labels.count)
        let inside = (reach..<(rows - reach)).flatMap { row in (row * columns + reach)..<((row + 1) * columns - reach) }
        for place in inside where labels[place] >= 0 { for step in disc { fat[place + step] = true } }
        let cracks = inside.filter { place in
            guard labels[place] < 0, disc.allSatisfy({ fat[place + $0] }) else { return false }
            // Entre duas regiões, a fresta fica: quem decide se elas encostam é o mapa.
            return disc.allSatisfy { labels[place + $0] < 0 || sites[Int(labels[place + $0])].region == sites[Int(nearest[place])].region }
        }
        for place in cracks { labels[place] = nearest[place] }
    }

    private static func openStraits(_ labels: inout [Int8], _ columns: Int, _ rows: Int, _ sites: [Site]) {
        let reach = 6, old = labels
        for row in reach..<(rows - reach) {
            for column in reach..<(columns - reach) {
                let place = row * columns + column
                guard old[place] >= 0, sites[Int(old[place])].isIsland else { continue }
                let region = sites[Int(old[place])].region
                search: for dy in -reach...reach {
                    for dx in -reach...reach where dx * dx + dy * dy <= reach * reach {
                        let other = old[place + dy * columns + dx]
                        if other >= 0, sites[Int(other)].region != region {
                            labels[place] = -1
                            break search
                        }
                    }
                }
            }
        }
    }

    /// Poças pequenas demais para serem um lago viram terra.
    private static func fillPuddles(_ labels: inout [Int8], _ columns: Int) {
        var seen = [Bool](repeating: false, count: labels.count)
        for start in labels.indices where labels[start] < 0 && !seen[start] {
            var stack = [start], pool: [Int] = [], shore: [Int8: Int] = [:]
            seen[start] = true
            while let place = stack.popLast() {
                pool.append(place)
                for next in [place - 1, place + 1, place - columns, place + columns] where labels.indices.contains(next) {
                    if labels[next] >= 0 { shore[labels[next], default: 0] += 1 } else if !seen[next] {
                        seen[next] = true
                        stack.append(next)
                    }
                }
            }
            guard pool.count < 5 * detail * detail, let owner = shore.max(by: { ($0.value, $1.key) < ($1.value, $0.key) })?.key else { continue }
            for place in pool { labels[place] = owner }
        }
    }

    /// Pares de terras que quase encostam sem serem vizinhas, ou que mal se tocam: no mapa, daria para confundir.
    func doubtful(neighbors: [[Int]]) -> [[Int]] {
        let reach = Self.detail, count = centers.count
        var near = [Int](repeating: 0, count: count * count)
        for row in reach..<(rows - reach) {
            for column in reach..<(columns - reach) {
                let mine = Int(labels[row * columns + column])
                guard mine >= 0 else { continue }
                for dy in -reach...reach {
                    for dx in -reach...reach where dx * dx + dy * dy <= reach * reach {
                        let other = Int(labels[(row + dy) * columns + column + dx])
                        if other > mine, !neighbors[mine].contains(other) { near[mine * count + other] += 1 }
                    }
                }
            }
        }
        return near.indices.filter { near[$0] > 0 }.map { [$0 / count, $0 % count, near[$0]] }
    }

    /// Só conta como divisa um contato que se vê no mapa.
    private static func contacts(_ labels: [Int8], _ columns: Int, count: Int) -> [[Int]] {
        var length = [Int](repeating: 0, count: count * count)
        for place in 0..<(labels.count - columns) where labels[place] >= 0 {
            for next in [place + 1, place + columns] where labels[next] >= 0 && labels[next] != labels[place] {
                let a = Int(min(labels[place], labels[next])), b = Int(max(labels[place], labels[next]))
                length[a * count + b] += 1
            }
        }
        return length.indices.filter { length[$0] >= 2 * detail }.map { [$0 / count, $0 % count] }
    }

    private static func roomiest(_ labels: [Int8], _ columns: Int, _ rows: Int, count: Int) -> ([MapPoint], [Double]) {
        // Distância até outra terra ou o mar, em passos de 5 (lado) e 7 (canto).
        var distance = labels.map { $0 < 0 ? 0 : 9_999 }
        func relax(_ place: Int, _ others: [(Int, Int)]) {
            guard labels[place] >= 0 else { return }
            for (step, cost) in others {
                let from = labels[place + step] == labels[place] ? distance[place + step] : 0
                distance[place] = min(distance[place], from + cost)
            }
        }
        for row in 1..<(rows - 1) {
            for column in 1..<(columns - 1) { relax(row * columns + column, [(-1, 5), (-columns, 5), (-columns - 1, 7), (-columns + 1, 7)]) }
        }
        for row in (1..<(rows - 1)).reversed() {
            for column in (1..<(columns - 1)).reversed() { relax(row * columns + column, [(1, 5), (columns, 5), (columns + 1, 7), (columns - 1, 7)]) }
        }
        var best = [Int](repeating: -1, count: count)
        for place in labels.indices where labels[place] >= 0 {
            let label = Int(labels[place])
            if best[label] < 0 || distance[place] > distance[best[label]] { best[label] = place }
        }
        return (best.map { MapPoint((Double($0 % columns) + 0.5) / Double(detail), (Double($0 / columns) + 0.5) / Double(detail)) },
                best.map { Double(distance[$0]) / Double(5 * detail) })
    }

    /// Segue a beirada de cada terra com ela sempre à direita e arredonda o serrilhado. Onde três terras se encontram,
    /// o ponto fica parado, para os contornos vizinhos continuarem encaixados.
    private static func trace(_ labels: [Int8], _ columns: Int, _ rows: Int, groups: [Int]) -> [[[MapPoint]]] {
        let stride = columns + 1
        func label(_ column: Int, _ row: Int) -> Int8 { labels[row * columns + column] }
        func group(_ column: Int, _ row: Int) -> Int { label(column, row) < 0 ? -1 : groups[Int(label(column, row))] }
        func isFixed(_ corner: Int) -> Bool {
            let column = corner % stride, row = corner / stride
            guard column > 0, row > 0, column < columns, row < rows else { return true }
            return Set([label(column - 1, row - 1), label(column, row - 1), label(column - 1, row), label(column, row)]).count > 2
        }
        var next = [[Int: [Int]]](repeating: [:], count: groups.max()! + 1)
        for row in 1..<(rows - 1) {
            for column in 1..<(columns - 1) {
                let mine = group(column, row)
                guard mine >= 0 else { continue }
                let corner = row * stride + column
                func add(_ a: Int, _ b: Int) { next[mine][a, default: []].append(b) }
                if group(column, row - 1) != mine { add(corner, corner + 1) }
                if group(column + 1, row) != mine { add(corner + 1, corner + 1 + stride) }
                if group(column, row + 1) != mine { add(corner + 1 + stride, corner + stride) }
                if group(column - 1, row) != mine { add(corner + stride, corner) }
            }
        }
        return next.map { edges in
            var edges = edges, loops: [[MapPoint]] = []
            for start in edges.keys.sorted() {
                while var corner = edges[start]?.popLast() {
                    var loop = [start]
                    while corner != start {
                        loop.append(corner)
                        guard let following = edges[corner]?.popLast() else { break }
                        corner = following
                    }
                    let fixed = loop.map(isFixed)
                    var points = loop.map { MapPoint(Double($0 % stride) / Double(detail), Double($0 / stride) / Double(detail)) }
                    for _ in 0..<4 {
                        let old = points
                        for index in old.indices where !fixed[index] {
                            let a = old[index == 0 ? old.count - 1 : index - 1], b = old[index == old.count - 1 ? 0 : index + 1]
                            points[index] = MapPoint((a.x + 2 * old[index].x + b.x) / 4, (a.y + 2 * old[index].y + b.y) / 4)
                        }
                    }
                    loops.append(points)
                }
            }
            return loops
        }
    }
}

/// Ruído suave entre -1 e 1.
private struct Noise {
    let seed: UInt64

    private func corner(_ x: Int, _ y: Int) -> Double {
        var z = seed &+ UInt64(bitPattern: Int64(x)) &* 0x9E37_79B9_7F4A_7C15 &+ UInt64(bitPattern: Int64(y)) &* 0xC2B2_AE3D_27D4_EB4F
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 40) / 8_388_608 - 1
    }

    func at(_ x: Double, _ y: Double) -> Double {
        let left = x.rounded(.down), top = y.rounded(.down), column = Int(left), row = Int(top)
        func ease(_ t: Double) -> Double { t * t * (3 - 2 * t) }
        let across = ease(x - left), down = ease(y - top)
        let above = corner(column, row) * (1 - across) + corner(column + 1, row) * across
        let below = corner(column, row + 1) * (1 - across) + corner(column + 1, row + 1) * across
        return above * (1 - down) + below * down
    }
}
