import Foundation
import SuiteCore

/// Onde cada coisa cabe no mapa, medido em pontos da tela: nenhum nome toca outro nome, uma cidade ou os casos dela, e as
/// peças ficam onde não cobrem nada. Os testes conferem isso em todos os tamanhos da janela.
public struct MutiraoLayout: Sendable {
    public struct Box: Sendable, Equatable {
        public var x: Double, y: Double, width: Double, height: Double

        public var midX: Double { x + width / 2 }
        public var midY: Double { y + height / 2 }

        public func shared(_ other: Box) -> Double {
            let across = min(x + width, other.x + other.width) - max(x, other.x), down = min(y + height, other.y + other.height) - max(y, other.y)
            // Encostar não é cobrir.
            return across > 1e-6 && down > 1e-6 ? across * down : 0
        }

        func distance(_ point: (x: Double, y: Double)) -> Double {
            let across = max(0, x - point.x, point.x - x - width), down = max(0, y - point.y, point.y - y - height)
            return (across * across + down * down).squareRoot()
        }

        /// Quanto de um trecho reto passa por dentro.
        func length(of a: (x: Double, y: Double), _ b: (x: Double, y: Double)) -> Double {
            var start = 0.0, end = 1.0
            for (from, change, low, high) in [(a.x, b.x - a.x, x, x + width), (a.y, b.y - a.y, y, y + height)] {
                if abs(change) < 1e-9 {
                    if from < low || from > high { return 0 }
                } else {
                    let one = (low - from) / change, two = (high - from) / change
                    start = max(start, min(one, two))
                    end = min(end, max(one, two))
                }
            }
            return start < end ? (end - start) * hypot(b.x - a.x, b.y - a.y) : 0
        }
    }

    public static let smallestFont = 10.0

    public let width: Double, height: Double
    /// Metade do tamanho de uma cidade.
    public let radius: Double
    public let fontSize: Double
    /// O que fica livre dos lados e em cima da terra.
    public let margin: (x: Double, y: Double)
    public let points: [(x: Double, y: Double)]
    /// O nome mostrado e o lugar dele. No mapa baixo os nomes compostos encurtam: "P. Alegre".
    public let names: [String]
    public let boxes: [Box]
    /// O que os nomes cobrem uns dos outros e das cidades. Zero, a não ser em um mapa menor que o da menor janela.
    public let clash: Double

    /// `measure` diz a largura de um texto na letra dos nomes, de 10 pontos.
    public init(width: Double, height: Double, measure: (String) -> Double) {
        let full = City.all.map(\.name), short = full.map { name in
            let parts = name.split(separator: " ")
            return parts.count == 2 ? "\(parts[0].prefix(1)). \(parts[1])" : name
        }
        let wide = full.map(measure), narrow = short.map(measure)
        let size = min(12, max(6.5, min(width / 54, height / 44)))
        var best: MutiraoLayout?
        search: for (names, widths) in [(full, wide), (short, narrow)] {
            for radius in [size, max(6, size * 0.9), max(6, size * 0.8)] {
                let layout = MutiraoLayout(width, height, radius, names, widths)
                if best.map({ layout.clash < $0.clash }) ?? true { best = layout }
                if layout.clash == 0 { break search }
            }
        }
        self = best!
    }

    private init(_ width: Double, _ height: Double, _ radius: Double, _ names: [String], _ widths: [Double]) {
        (self.width, self.height, self.radius, self.names) = (width, height, radius, names)
        fontSize = max(Self.smallestFont, radius * 0.86)
        // A costa passa um pouco das cidades da ponta.
        let left = max(radius * 2.6, width * 0.045), top = radius * 1.9
        margin = (left, top)
        let points = City.all.map { city in
            (x: left + (width - 2 * left) * city.position.x, y: top + (height - 2 * top - radius) * city.position.y)
        }
        self.points = points
        let marks = points.map { Self.mark($0, radius) }, scale = fontSize / 10, line = fontSize * 1.2
        let spots = points.indices.map { index -> [(box: Box, cost: Double)] in
            let place = points[index], wide = widths[index] * scale + 1
            var found: [(x: Double, y: Double, cost: Double)] = []
            for (step, part) in [0.5, 0.35, 0.65, 0.2, 0.8, 0.08, 0.92].enumerated() {
                found.append((-wide * part, radius * 1.55, Double(step) * 2))
                found.append((-wide * part, -radius - line, 6 + Double(step) * 2))
            }
            for (step, part) in [0.5, 0.35, 0.65, 0.2, 0.8, 0, 1].enumerated() {
                found.append((radius * 1.2, -line * part, 5 + Double(step) * 2))
                found.append((-radius * 1.2 - wide, -line * part, 5 + Double(step) * 2))
            }
            return found.compactMap { spot in
                let box = Box(x: place.x + spot.x, y: place.y + spot.y, width: wide, height: line)
                guard box.x >= 1, box.y >= 1, box.x + wide <= width - 1, box.y + line <= height - 1 else { return nil }
                var cost = spot.cost + marks.indices.reduce(0) { $0 + marks[$1].shared(box) } * 8
                // Mais perto de outra cidade que da sua, o nome engana.
                let own = box.distance(place)
                if points.indices.contains(where: { $0 != index && box.distance(points[$0]) < own + 1 }) { cost += 30 }
                for link in Atlas.links { cost += box.length(of: points[link.0.rawValue], points[link.1.rawValue]) * 0.25 }
                return (box, cost)
            }
        }
        let chosen = Self.settle(spots.map { $0.map(\.box) }, spots.map { $0.map(\.cost) })
        boxes = chosen.enumerated().map { spots[$0].isEmpty ? Box(x: points[$0].x, y: points[$0].y, width: 0, height: 0) : spots[$0][$1].box }
        let boxes = boxes
        clash = boxes.indices.reduce(0) { sum, one in
            sum + marks.reduce(0) { $0 + $1.shared(boxes[one]) } + boxes[..<one].reduce(0) { $0 + $1.shared(boxes[one]) }
                + (spots[one].isEmpty ? 1000 : 0)
        }
    }

    /// A cidade e a fileira de casos embaixo dela.
    private static func mark(_ place: (x: Double, y: Double), _ radius: Double) -> Box {
        Box(x: place.x - radius * 1.1, y: place.y - radius * 0.85, width: radius * 2.2, height: radius * 2.4)
    }

    public func mark(_ city: City) -> Box { Self.mark(points[city.rawValue], radius) }

    /// Escolhe um lugar por nome. Cada um vai para o melhor que os outros deixam; quando empaca, um nome sorteado sai do lugar e a
    /// busca continua. O sorteio é sempre o mesmo, para o mapa não mudar de um quadro para o outro.
    private static func settle(_ boxes: [[Box]], _ costs: [[Double]]) -> [Int] {
        let all = boxes.indices, gap = 1.5
        // Quanto custa cada par de lugares de dois nomes que podem se tocar.
        var clashes = Array(repeating: [(other: Int, table: [Double])](), count: all.count)
        for one in all {
            for other in all where other != one {
                var table: [Double] = [], touches = false
                table.reserveCapacity(boxes[one].count * boxes[other].count)
                for a in boxes[one] {
                    let roomy = Box(x: a.x - gap, y: a.y - gap / 2, width: a.width + 2 * gap, height: a.height + gap)
                    for b in boxes[other] {
                        let shared = roomy.shared(b)
                        if shared > 0 { touches = true }
                        table.append(shared * 8)
                    }
                }
                if touches { clashes[one].append((other, table)) }
            }
        }
        func cost(_ one: Int, _ spot: Int, _ chosen: [Int]) -> Double {
            clashes[one].reduce(costs[one][spot]) { $0 + $1.table[spot * boxes[$1.other].count + chosen[$1.other]] }
        }
        func descend(_ chosen: inout [Int], from start: [Int]) {
            var waiting = start, steps = 0
            while let one = waiting.popLast(), steps < 600 {
                steps += 1
                guard !boxes[one].isEmpty else { continue }
                var best = chosen[one], least = cost(one, best, chosen) - 1e-9
                for spot in boxes[one].indices {
                    let now = cost(one, spot, chosen)
                    if now < least { (best, least) = (spot, now) }
                }
                if best != chosen[one] {
                    chosen[one] = best
                    waiting += clashes[one].map(\.other)
                }
            }
        }
        func total(_ chosen: [Int]) -> Double {
            all.reduce(0) { sum, one in
                guard !boxes[one].isEmpty else { return sum }
                return sum + costs[one][chosen[one]] + (cost(one, chosen[one], chosen) - costs[one][chosen[one]]) / 2
            }
        }
        var best = Array(repeating: 0, count: all.count)
        descend(&best, from: Array(all))
        var least = total(best), random = SeededGenerator(seed: 7)
        for round in 0..<240 {
            // Mexe em quem está pior acomodado, ou em um vizinho dele.
            let worst = all.filter { !boxes[$0].isEmpty && cost($0, best[$0], best) > 12 }
            // Sem nada por cima de nada, basta arrumar um pouco mais.
            if round >= 60, all.allSatisfy({ cost($0, best[$0], best) < 60 }) { break }
            guard var one = random.element(of: worst) else { break }
            if random.int(below: 2) == 0, let near = random.element(of: clashes[one].map(\.other)) { one = near }
            var next = best
            next[one] = random.int(below: boxes[one].count)
            descend(&next, from: clashes[one].map(\.other))
            let now = total(next)
            if now < least { (best, least) = (next, now) }
        }
        return best
    }

    // MARK: Peças

    /// O lado de uma peça.
    public var pawnSide: Double { radius * 1.9 }

    /// O centro da peça de cada lugar. As de uma mesma cidade ficam juntas, onde menos cobrem nomes e cidades.
    public func pawns(_ places: [City]) -> [(x: Double, y: Double)] {
        var centers = Array(repeating: (x: 0.0, y: 0.0), count: places.count), taken: [Box] = []
        let side = pawnSide, step = radius * 1.8
        for city in City.all {
            let seats = places.indices.filter { places[$0] == city }
            guard !seats.isEmpty else { continue }
            let point = points[city.rawValue], count = seats.count
            var best: (box: Box, columns: Int)?, least = Double.infinity
            for columns in 1...count where count % columns == 0 || columns == 2 {
                let rows = (count + columns - 1) / columns
                let width = step * Double(columns - 1) + side, height = step * Double(rows - 1) + side
                for angle in 0..<36 {
                    for reach in [0.0, 0.5, 1, 1.6, 2.2, 3, 4, 5, 6.5, 8] {
                        // A peça encosta na cidade; `reach` afasta.
                        let turn = Double(angle) / 36 * 2 * Double.pi, x = sin(turn), y = -cos(turn)
                        let across = width / 2 + radius * (0.7 + reach), down = height / 2 + radius * (0.7 + reach)
                        let far = 1 / max(abs(x) / across, abs(y) / down)
                        let box = Box(x: point.x + x * far - width / 2, y: point.y + y * far - height / 2, width: width, height: height)
                        guard box.x >= 0, box.y >= 0, box.x + width <= self.width, box.y + height <= self.height else { continue }
                        var cost = reach * radius * 2 + Double(min(angle, 36 - angle)) * 0.3 + covered(box, by: city) * 30
                        cost += taken.reduce(0) { $0 + $1.shared(box) } * 6 + mark(city).shared(box)
                        if cost < least { (best, least) = ((box, columns), cost) }
                    }
                }
            }
            guard let best else { continue }
            taken.append(best.box)
            for (index, seat) in seats.enumerated() {
                centers[seat] = (best.box.x + side / 2 + step * Double(index % best.columns), best.box.y + side / 2 + step * Double(index / best.columns))
            }
        }
        return centers
    }

    /// Quanto uma peça nesta cidade cobre dos nomes e das outras cidades.
    public func covered(_ box: Box, by city: City) -> Double {
        boxes.reduce(0) { $0 + $1.shared(box) } + City.all.reduce(0) { $1 == city ? $0 : $0 + mark($1).shared(box) }
    }
}
