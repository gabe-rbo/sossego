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
        let full = City.all.map(\.name), short = City.all.map(\.shortName)
        let wide = full.map(measure), narrow = short.map(measure)
        let size = min(12, max(6.5, min(width / 54, height / 44)))
        var best: MutiraoLayout?, least = Double.infinity
        // Com os nomes inteiros, depois encurtados; por último, outros sorteios.
        search: for (names, widths, seed) in [(full, wide, 7), (short, narrow, 7), (short, narrow, 8), (short, narrow, 9), (short, narrow, 10), (short, narrow, 11), (short, narrow, 12)] as [([String], [Double], UInt64)] {
            for radius in Set([size, max(6, size * 0.9), max(6, size * 0.8)]).sorted(by: >) {
                let layout = MutiraoLayout(width, height, radius, names, widths, seed)
                // Não basta caber os nomes: até quatro peças também têm de caber em qualquer cidade.
                let bad = layout.clash > 0 ? 1000 + layout.clash : layout.hiddenByGroups
                if bad < least { (best, least) = (layout, bad) }
                if bad == 0 || Task.isCancelled { break search }
            }
        }
        self = best!
    }

    private init(_ width: Double, _ height: Double, _ radius: Double, _ names: [String], _ widths: [Double], _ seed: UInt64) {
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
            // Embaixo, em cima, à direita e à esquerda, encostado na cidade ou um pouco afastado, deslizando ao longo dela.
            for (away, extra) in [0, 0.25, 0.6, 1].enumerated() {
                let extra = extra * radius, more = Double(away) * 4
                for (step, part) in [0.5, 0.4, 0.6, 0.3, 0.7, 0.2, 0.8, 0.08, 0.92, 0, 1].enumerated() {
                    found.append((-wide * part, radius * 1.55 + extra, Double(step) + more))
                    found.append((-wide * part, -radius * 0.87 - line - extra, 6 + Double(step) + more))
                    found.append((radius * 1.12 + extra, -line * part, 5 + Double(step) + more))
                    found.append((-radius * 1.12 - wide - extra, -line * part, 5 + Double(step) + more))
                }
            }
            return found.compactMap { spot in
                let box = Box(x: place.x + spot.x, y: place.y + spot.y, width: wide, height: line)
                guard box.x >= 1, box.y >= 1, box.x + wide <= width - 1, box.y + line <= height - 1 else { return nil }
                var cost = spot.cost + marks.reduce(0) { $0 + Self.price($1.shared(box)) }
                // Mais perto de outra cidade que da sua, o nome engana.
                let own = box.distance(place)
                if points.indices.contains(where: { $0 != index && box.distance(points[$0]) < own + 1 }) { cost += 30 }
                for link in Atlas.links { cost += box.length(of: points[link.0.rawValue], points[link.1.rawValue]) * 0.25 }
                return (box, cost)
            }
        }
        let chosen = Self.settle(spots.map { $0.map(\.box) }, spots.map { $0.map(\.cost) }, seed)
        boxes = chosen.enumerated().map { spots[$0].isEmpty ? Box(x: points[$0].x, y: points[$0].y, width: 0, height: 0) : spots[$0][$1].box }
        let boxes = boxes
        clash = boxes.indices.reduce(0) { sum, one in
            sum + marks.reduce(0) { $0 + $1.shared(boxes[one]) } + boxes[..<one].reduce(0) { $0 + $1.shared(boxes[one]) }
                + (spots[one].isEmpty ? 1000 : 0)
        }
    }

    /// Cobrir um pouco já é ruim; cobrir muito é pior.
    private static func price(_ shared: Double) -> Double { shared > 0 ? 60 + shared * 8 : 0 }

    /// A cidade e a fileira de casos embaixo dela.
    private static func mark(_ place: (x: Double, y: Double), _ radius: Double) -> Box {
        Box(x: place.x - radius * 1.1, y: place.y - radius * 0.85, width: radius * 2.2, height: radius * 2.4)
    }

    public func mark(_ city: City) -> Box { Self.mark(points[city.rawValue], radius) }

    /// Escolhe um lugar por nome. Cada um vai para o melhor que os outros deixam; quando empaca, um nome sorteado sai do lugar e a
    /// busca continua. O sorteio é sempre o mesmo, para o mapa não mudar de um quadro para o outro.
    private static func settle(_ boxes: [[Box]], _ costs: [[Double]], _ seed: UInt64) -> [Int] {
        let all = boxes.indices, gap = 1.5
        // Até onde chegam os lugares de cada nome: quem está longe nunca se toca.
        let reach = boxes.map { spots -> Box in
            let left = spots.map(\.x).min() ?? 0, top = spots.map(\.y).min() ?? 0
            let right = spots.map { $0.x + $0.width }.max() ?? 0, bottom = spots.map { $0.y + $0.height }.max() ?? 0
            return Box(x: left - gap, y: top - gap, width: right - left + 2 * gap, height: bottom - top + 2 * gap)
        }
        // Quanto custa cada par de lugares de dois nomes que podem se tocar. Para cada lugar do outro, uma linha com todos os
        // lugares deste, para somar linhas inteiras de uma vez.
        var values: [Double] = [], clashes = Array(repeating: [(other: Int, start: Int)](), count: all.count)
        for one in all {
            for other in all where other != one && reach[one].shared(reach[other]) > 0 {
                let start = values.count
                var touches = false
                for b in boxes[other] {
                    let roomy = Box(x: b.x - gap, y: b.y - gap / 2, width: b.width + 2 * gap, height: b.height + gap)
                    for a in boxes[one] {
                        let near = roomy.shared(a)
                        if near > 0 { touches = true }
                        values.append(near > 0 ? min(30, near * 8) + price(a.shared(b)) : 0)
                    }
                }
                if touches { clashes[one].append((other, start)) } else { values.removeSubrange(start...) }
            }
        }
        func cost(_ one: Int, _ chosen: [Int]) -> Double {
            clashes[one].reduce(costs[one][chosen[one]]) { $0 + values[$1.start + chosen[$1.other] * boxes[one].count + chosen[one]] }
        }
        func total(_ chosen: [Int]) -> Double {
            all.reduce(0) { sum, one in
                guard !boxes[one].isEmpty else { return sum }
                return sum + (cost(one, chosen) + costs[one][chosen[one]]) / 2
            }
        }
        func descend(_ chosen: inout [Int], from start: [Int]) {
            var waiting = start, steps = 0, isWaiting = Array(repeating: false, count: all.count)
            for one in start { isWaiting[one] = true }
            while let one = waiting.popLast(), steps < 400 {
                steps += 1
                isWaiting[one] = false
                guard !boxes[one].isEmpty else { continue }
                var sums = costs[one]
                values.withUnsafeBufferPointer { values in
                    sums.withUnsafeMutableBufferPointer { sums in
                        for clash in clashes[one] {
                            let row = clash.start + chosen[clash.other] * sums.count
                            for spot in 0..<sums.count { sums[spot] += values[row + spot] }
                        }
                    }
                }
                var best = chosen[one]
                for spot in sums.indices where sums[spot] < sums[best] - 1e-9 { best = spot }
                guard best != chosen[one] else { continue }
                chosen[one] = best
                for clash in clashes[one] where !isWaiting[clash.other] {
                    isWaiting[clash.other] = true
                    waiting.append(clash.other)
                }
            }
        }
        var best = Array(repeating: 0, count: all.count)
        descend(&best, from: Array(all))
        var least = total(best), random = SeededGenerator(seed: seed)
        for round in 0..<400 {
            // Mexe em quem está pior acomodado, ou em um vizinho dele.
            let worst = all.filter { !boxes[$0].isEmpty && cost($0, best) > 12 }
            // Sem nada por cima de nada, basta arrumar um pouco mais.
            if round >= 60, worst.allSatisfy({ cost($0, best) < 60 }) { break }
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

    /// Uma peça: o centro e o tamanho.
    public struct Pawn: Sendable, Equatable {
        public let x: Double, y: Double, side: Double
        /// Em qual grupo da cidade ela está: quase sempre há um só.
        public var group = 0

        var box: Box { Box(x: x - side / 2, y: y - side / 2, width: side, height: side) }
    }

    /// Acima disto, a peça ganha um traço até a cidade dela.
    public var leadLength: Double { radius * 2.8 }

    /// A peça de cada lugar. As de uma mesma cidade ficam juntas e perto dela, onde não cobrem nome, cidade nem outra peça.
    public func pawns(_ places: [City]) -> [Pawn] {
        var order = City.all.filter(places.contains), best: [Pawn] = [], least = Double.infinity
        for _ in order.indices {
            let (pawns, cost, worst) = placed(places, order)
            if cost < least { (best, least) = (pawns, cost) }
            // Quem ficou sem lugar livre escolhe primeiro na próxima tentativa.
            guard let worst, worst != order[0] else { break }
            order.removeAll { $0 == worst }
            order.insert(worst, at: 0)
        }
        return best
    }

    /// Acomoda uma cidade de cada vez, nesta ordem, e diz qual não achou lugar livre.
    private func placed(_ places: [City], _ order: [City]) -> (pawns: [Pawn], cost: Double, worst: City?) {
        var pawns = places.map { Pawn(x: points[$0.rawValue].x, y: points[$0.rawValue].y, side: 0) }, taken: [Box] = []
        var cost = 0.0, worst: City?
        for city in order {
            let seats = places.indices.filter { places[$0] == city }
            // Todas juntas; se o lugar livre é longe, um pouco menores ou em mais de um grupo.
            var best = group(seats.count, at: city, taken, side: radius * 1.9)
            if best.cost > radius * 2 {
                let small = group(seats.count, at: city, taken, side: radius * 1.65)
                if small.cost + radius * 2 < best.cost { best = (small.pawns, small.cost + radius * 2) }
            }
            // Primeiro em passos largos; onde nada serviu, em passos finos.
            for (parts, fine) in [(2, 1), (3, 1), (4, 1), (1, 3), (2, 3), (3, 3), (4, 3)]
                where parts <= seats.count && best.cost > (parts == 2 && fine == 1 ? radius * 3 : 400) {
                for side in [radius * 1.9, radius * 1.65] {
                    var pawns: [Pawn] = [], cost = radius * 3 * Double(parts - 1)
                    for part in 0..<parts {
                        let count = (seats.count + part) / parts
                        let found = group(count, at: city, taken + pawns.map(\.box), side: side, near: pawns, fine: fine)
                        pawns += found.pawns.map { Pawn(x: $0.x, y: $0.y, side: $0.side, group: part) }
                        cost += found.cost
                    }
                    if cost < best.cost { best = (pawns, cost) }
                }
            }
            cost += best.cost
            if best.cost > 400 { worst = worst ?? city }
            for (seat, pawn) in zip(seats, best.pawns) {
                pawns[seat] = pawn
                taken.append(pawn.box)
            }
        }
        return (pawns, cost, worst)
    }

    private func group(_ count: Int, at city: City, _ taken: [Box], side: Double, near: [Pawn] = [], fine: Int = 1) -> (pawns: [Pawn], cost: Double) {
        var best: (pawns: [Pawn], cost: Double) = ([], .infinity)
        for columns in 1...count where count % columns == 0 || columns == 2 {
            if let found = settle(count, columns, side, at: city, taken, near, under: best.cost, fine: fine) { best = found }
        }
        return best
    }

    /// O melhor lugar para um grupo com tantas colunas, se custar menos que `least`.
    private func settle(
        _ count: Int, _ columns: Int, _ side: Double, at city: City, _ taken: [Box], _ near: [Pawn],
        under least: Double, fine: Int
    ) -> (pawns: [Pawn], cost: Double)? {
        let rows = (count + columns - 1) / columns, width = side * Double(columns), height = side * Double(rows)
        // Um bloco fica mais junto que uma fila.
        let point = points[city.rawValue], shape = Double(max(rows, columns) - 1) * radius
        var least = least, best: Box?
        for angle in 0..<48 * fine {
            let turn = Double(angle) / Double(48 * fine) * 2 * Double.pi, x = sin(turn), y = -cos(turn)
            for step in 0..<48 * fine {
                // Encostada na cidade, e daí cada vez mais longe.
                let reach = Double(step) * 0.25 / Double(fine), base = shape + reach * radius * 2 + Double(min(angle, 48 * fine - angle)) * 0.2 / Double(fine)
                guard base < least else { break }
                let across = width / 2 + radius * (0.7 + reach), down = height / 2 + radius * (0.7 + reach)
                let far = 1 / max(abs(x) / across, abs(y) / down)
                let box = Box(x: point.x + x * far - width / 2, y: point.y + y * far - height / 2, width: width, height: height)
                guard box.x >= 0, box.y >= 0, box.x + width <= self.width, box.y + height <= self.height else { break }
                let hidden = covered(box) + taken.reduce(0) { $0 + $1.shared(box) }
                var cost = base + (hidden > 0 ? 1000 + hidden * 1000 : 0)
                // Mais perto de outra cidade que da sua, a peça engana.
                let own = box.distance(point)
                if points.indices.contains(where: { $0 != city.rawValue && box.distance(points[$0]) < own + radius * 0.5 }) { cost += radius * 8 }
                guard cost < least else { continue }
                // O traço até a cidade também não risca um nome.
                if box.distance(point) + side > leadLength {
                    let pawns = Self.pawns(count, columns, side, in: box)
                    if pawns.allSatisfy({ distance($0, city) > leadLength }) {
                        let scratched = lead(pawns, city, near).scratched
                        if scratched > 0 { cost += 500 + scratched }
                    }
                }
                if cost < least { (least, best) = (cost, box) }
            }
        }
        return best.map { (Self.pawns(count, columns, side, in: $0), least) }
    }

    private static func pawns(_ count: Int, _ columns: Int, _ side: Double, in box: Box) -> [Pawn] {
        (0..<count).map { Pawn(x: box.x + side * (Double($0 % columns) + 0.5), y: box.y + side * (Double($0 / columns) + 0.5), side: side) }
    }

    private func distance(_ pawn: Pawn, _ city: City) -> Double {
        hypot(pawn.x - points[city.rawValue].x, pawn.y - points[city.rawValue].y)
    }

    /// O traço que liga um grupo à cidade, ou a uma peça dela que já está no mapa, riscando o mínimo de nomes.
    private func lead(_ group: [Pawn], _ city: City, _ near: [Pawn]) -> (from: (x: Double, y: Double), pawn: Pawn, scratched: Double) {
        var best: (from: (x: Double, y: Double), pawn: Pawn, scratched: Double)?, least = (Double.infinity, Double.infinity)
        let homes = [points[city.rawValue]] + near.map { (x: $0.x, y: $0.y) }
        for (index, from) in homes.enumerated() {
            for pawn in group {
                let scratched = boxes.reduce(0) { $0 + $1.length(of: from, (pawn.x, pawn.y)) }
                // Sem riscar nada, melhor sair da própria cidade.
                let cost = (scratched, hypot(pawn.x - from.x, pawn.y - from.y) + (index == 0 ? 0 : 1000))
                if cost < least { (best, least) = ((from, pawn, scratched), cost) }
            }
        }
        return best!
    }

    /// Os traços das cidades até as peças que ficaram longe, um por grupo.
    public func leads(_ places: [City], _ pawns: [Pawn]) -> [(from: (x: Double, y: Double), pawn: Pawn)] {
        Set(places).flatMap { city in
            let here = places.indices.filter { places[$0] == city }.map { pawns[$0] }
            return (0..<4).compactMap { number -> (from: (x: Double, y: Double), pawn: Pawn)? in
                let group = here.filter { $0.group == number }
                guard !group.isEmpty, group.allSatisfy({ distance($0, city) > leadLength }) else { return nil }
                let lead = lead(group, city, here.filter { $0.group < number })
                return (lead.from, lead.pawn)
            }
        }
    }

    /// O que um grupo de uma a quatro peças cobriria, somando todas as cidades.
    private var hiddenByGroups: Double {
        City.all.reduce(0) { sum, city in
            sum + (1...4).reduce(0) { $0 + hidden(Array(repeating: city, count: $1)) }
        }
    }

    /// O que as peças cobrem de nomes, cidades e outras peças, com os traços que riscam nomes. Zero em toda janela.
    public func hidden(_ places: [City]) -> Double {
        let pawns = pawns(places)
        var total = 0.0
        for (index, pawn) in pawns.enumerated() {
            total += covered(pawn.box)
            for other in pawns[..<index] { total += other.box.shared(pawn.box) }
        }
        return total + leads(places, pawns).reduce(0) { sum, lead in
            sum + boxes.reduce(0) { $0 + $1.length(of: lead.from, (lead.pawn.x, lead.pawn.y)) }
        }
    }

    /// Quanto uma peça aqui cobre dos nomes e das cidades.
    public func covered(_ box: Box) -> Double {
        boxes.reduce(0) { $0 + $1.shared(box) } + City.all.reduce(0) { $0 + mark($1).shared(box) }
    }
}
