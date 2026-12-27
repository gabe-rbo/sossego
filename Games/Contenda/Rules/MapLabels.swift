/// Onde cada nome e cada tropa cabem no mapa, medidos: o nome fica inteiro dentro da terra dele, sem tocar divisa, costa
/// nem a peça, e o nome da região fica inteiro no mar. As contas são em pontos da tela, a partir do canto do mapa.
public struct MapLabels: Sendable, Equatable {
    public struct Box: Sendable, Equatable {
        public var x: Double, y: Double
        public var width: Double, height: Double

        public init(center: MapPoint, width: Double, height: Double) {
            (self.width, self.height) = (width, height)
            (x, y) = (center.x - width / 2, center.y - height / 2)
        }

        public var center: MapPoint { MapPoint(x + width / 2, y + height / 2) }

        public func overlaps(_ other: Box, gap: Double = 0) -> Bool {
            x < other.x + other.width + gap && other.x < x + width + gap && y < other.y + other.height + gap && other.y < y + height + gap
        }
    }

    public struct Name: Sendable, Equatable {
        /// Uma linha, ou duas quando a terra é estreita.
        public var lines: [String]
        public var box: Box
        /// Não coube no mar nem na terra dela: precisa de uma placa atrás, porque uma costa passa por baixo.
        public var needsPlate = false
    }

    /// Mede um texto naquele tamanho de letra.
    public typealias Measure = (_ text: String, _ size: Double) -> (width: Double, height: Double)

    /// Tamanho da letra dos nomes das terras, igual em todas. Zero quando a janela é pequena demais para todos caberem.
    public let nameSize: Double
    /// Um por terra; vazio quando os nomes não cabem.
    public private(set) var names: [Name]
    public private(set) var tokens: [MapPoint]
    public let radii: [Double]
    public let regionSize: Double
    /// O nome e o bônus de cada região, em uma linha ou, quando o mar é estreito, em duas.
    public private(set) var regions: [Name]

    /// Menor letra aceita na tela.
    public static let smallest = 10.0

    /// `margin` é o mar que a tela mostra de cada lado do mapa.
    public init(_ world: World, unit: Double, margin: Double = 0, name measureName: Measure, region measureRegion: Measure) {
        let shape = world.shape
        let ink = LandMask(shape)
        var spots: [Spot] = [], size = 0.0
        for candidate in [min(14, unit * 1.2), 12, 11, 10.5, Self.smallest] where candidate >= Self.smallest && (size == 0 || candidate < size) {
            var found: [Spot] = []
            for place in 0..<world.count {
                guard let spot = Self.spot(place, world, unit, ink, size: candidate, measureName) else { break }
                found.append(spot)
            }
            guard found.count == world.count else { continue }
            (spots, size) = (found, candidate)
            break
        }
        nameSize = size
        names = spots.map(\.name)
        tokens = spots.isEmpty ? shape.centers.map { MapPoint($0.x * unit, $0.y * unit) } : spots.map(\.token)
        radii = spots.isEmpty ? (0..<world.count).map { Self.radius($0, shape, unit) } : spots.map(\.radius)

        // As regiões, no mar perto delas, cada uma longe das outras e dos dados.
        let dice = min(22, max(14, unit * 3)) * 3.6
        let diceBox = Box(center: MapPoint(world.diceSpot.x * unit, world.diceSpot.y * unit), width: dice, height: dice)
        // Uma placa sobre a terra não pode cobrir tropa nem nome.
        let pieces = zip(tokens, radii).map { Box(center: $0, width: $1 * 2.3, height: $1 * 2.3) } + names.map(\.box)
        var regionSize = Self.smallest, found: [Name] = [], plates = Int.max
        for candidate in [max(11, min(16, unit * 1.75)), 13, 12, 11, Self.smallest] where candidate <= max(11, unit * 1.75) {
            var taken = [diceBox], next: [Name] = []
            for index in world.regions.indices {
                let region = world.regions[index]
                func fitted(_ lines: [String], onLand: Bool) -> Name? {
                    let sizes = lines.map { measureRegion($0, candidate) }
                    let width = sizes.map(\.width).max()! + 10, height = sizes.map(\.height).reduce(0, +) + 2
                    return Self.sea(index, world, unit, margin, onLand ? nil : ink, width: width, height: height, avoiding: onLand ? taken + pieces : taken)
                        .map { Name(lines: lines, box: $0, needsPlate: onLand) }
                }
                let two = [region.name, "+\(region.bonus)"]
                let last = fitted([region.title], onLand: false) ?? fitted(two, onLand: false)
                    ?? fitted([region.title], onLand: true) ?? fitted(two, onLand: true)
                    ?? Name(lines: [region.title], box: Box(center: MapPoint(region.label.x * unit, region.label.y * unit), width: 60, height: 16), needsPlate: true)
                taken.append(last.box)
                next.append(last)
            }
            let count = next.count { $0.needsPlate }
            if count < plates { (regionSize, found, plates) = (candidate, next, count) }
            if count == 0 { break }
        }
        self.regionSize = regionSize
        regions = found
    }

    /// Os mesmos lugares em um mapa um pouco maior. As letras não mudam e a terra em volta cresce, então tudo continua cabendo.
    public func enlarged(by scale: Double) -> MapLabels {
        guard scale > 1 else { return self }
        func moved(_ box: Box) -> Box { Box(center: MapPoint(box.center.x * scale, box.center.y * scale), width: box.width, height: box.height) }
        var copy = self
        copy.tokens = tokens.map { MapPoint($0.x * scale, $0.y * scale) }
        copy.names = names.map { Name(lines: $0.lines, box: moved($0.box), needsPlate: $0.needsPlate) }
        copy.regions = regions.map { Name(lines: $0.lines, box: moved($0.box), needsPlate: $0.needsPlate) }
        return copy
    }

    /// Passos para longe do ponto de partida, do mais perto ao mais longe.
    private static let steps: [(across: Double, down: Double, far: Double)] = {
        var steps: [(across: Double, down: Double, far: Double)] = []
        for row in -16...16 {
            for column in -16...16 {
                let across = Double(column) * 0.5, down = Double(row) * 0.5
                steps.append((across, down, (across * across + down * down).squareRoot()))
            }
        }
        return steps.sorted { $0.far < $1.far }
    }()

    /// A peça sem nome embaixo.
    static func radius(_ place: Int, _ shape: WorldShape, _ unit: Double) -> Double { min(unit * shape.clearance[place] * 0.82, min(17, unit * 2.45)) }

    private struct Spot {
        var token: MapPoint
        var radius: Double
        var name: Name
    }

    /// O melhor par de peça e nome. Prefere a peça onde ela já estaria, o nome logo abaixo e uma linha só.
    private static func spot(_ place: Int, _ world: World, _ unit: Double, _ land: LandMask, size: Double, _ measure: Measure) -> Spot? {
        let shape = world.shape, home = shape.centers[place], full = radius(place, shape, unit)
        let words = world.names[place].split(separator: " ").map(String.init)
        var layouts = [[world.names[place]]]
        if words.count > 1 { layouts.append([words[0], words.dropFirst().joined(separator: " ")]) }
        var best: Spot?, least = Double.infinity
        for (index, lines) in layouts.enumerated() {
            let sizes = lines.map { measure($0, size) }
            let width = sizes.map(\.width).max()! + 2, height = sizes.map(\.height).reduce(0, +)
            for scale in [1, 0.9, 0.8, 0.7, 0.6] {
                let radius = full * scale, side = radius * 2.3
                // Menor que isso, o número da tropa não se lê.
                guard scale == 1 || radius >= 11 else { continue }
                let toll = Double(index) * unit * 2.5 + (1 - scale) * unit * 25
                guard toll < least else { continue }
                for step in steps {
                    let base = toll + step.far * unit * 0.8
                    guard base < least else { break }
                    let token = MapPoint((home.x + step.across) * unit, (home.y + step.down) * unit)
                    guard land.holds(place, Box(center: token, width: side, height: side), unit) else { continue }
                    for isBelow in [true, false] {
                        let away = (side + height) / 2 + 1
                        for slide in -6...6 {
                            let aside = Double(slide) * width / 14
                            let cost = base + abs(aside) * 0.9 + (isBelow ? 0 : unit * 1.5)
                            guard cost < least else { continue }
                            let box = Box(center: MapPoint(token.x + aside, token.y + (isBelow ? away : -away)), width: width, height: height)
                            guard land.holds(place, box, unit) else { continue }
                            (best, least) = (Spot(token: token, radius: radius, name: Name(lines: lines, box: box)), cost)
                        }
                    }
                }
            }
        }
        return best
    }

    /// O retângulo livre no mar mais perto da região.
    private static func sea(_ region: Int, _ world: World, _ unit: Double, _ margin: Double, _ land: LandMask?, width: Double, height: Double, avoiding taken: [Box]) -> Box? {
        let shape = world.shape, wanted = world.regions[region].label, own = world.regions[region].territories
        var free: [(box: Box, base: Double)] = []
        for row in stride(from: 0.5, to: shape.height, by: 0.5) {
            for column in stride(from: 1 - (margin / unit).rounded(.down), to: shape.width + margin / unit, by: 1) {
                let box = Box(center: MapPoint(column * unit, row * unit), width: width, height: height)
                guard box.x >= 4 - margin, box.y >= 3, box.x + width <= shape.width * unit + margin - 4, box.y + height <= shape.height * unit - 3,
                      land?.holds(nil, box, unit) ?? true, !taken.contains(where: { $0.overlaps(box, gap: 6) }) else { continue }
                let dx = column - wanted.x, dy = row - wanted.y
                free.append((box, (dx * dx + dy * dy).squareRoot()))
            }
        }
        free.sort { $0.base < $1.base }
        var best: Box?, least = Double.infinity
        for (box, base) in free {
            guard base < least else { break }
            // Mais perto da própria região que de qualquer outra, senão o nome engana.
            var mine = Double.infinity, others = Double.infinity
            for place in own { mine = min(mine, LandMask.distance(from: box, to: place, shape, unit)) }
            guard base + mine / unit * 2 < least else { continue }
            // Longe demais, ninguém saberia de quem é o nome.
            guard mine <= 5 * unit else { continue }
            for place in 0..<world.count where !own.contains(place) { others = min(others, LandMask.distance(from: box, to: place, shape, unit)) }
            guard mine <= others else { continue }
            let isCrossed = world.routes.contains { LandMask.crosses(box, shape.centers[$0[0]], shape.centers[$0[1]], unit) }
            let cost = base + mine / unit * 2 + (isCrossed ? 25 : 0)
            if cost < least { (best, least) = (box, cost) }
        }
        return best
    }
}

extension Region {
    /// Como aparece no mapa.
    public var title: String { "\(name)  +\(bonus)" }
}

/// Responde depressa se um retângulo está inteiro em uma terra, ou inteiro no mar.
struct LandMask {
    private let columns: Int
    private let rows: Int
    /// Para cada terra, e por último para o mar, quantos pontos dela há acima e à esquerda.
    private let sums: [Int32]
    private let sea: Int

    init(_ shape: WorldShape) {
        let columns = shape.columns, rows = shape.rows, labels = shape.labels, count = shape.centers.count
        (self.columns, self.rows) = (columns, rows)
        sea = count
        sums = (0...count).flatMap { place in
            let wanted = Int8(place == count ? -1 : place), wide = columns + 1
            var sum = [Int32](repeating: 0, count: wide * (rows + 1))
            for row in 0..<rows {
                var line: Int32 = 0
                for column in 0..<columns {
                    if labels[row * columns + column] == wanted { line += 1 }
                    sum[(row + 1) * wide + column + 1] = sum[row * wide + column + 1] + line
                }
            }
            return sum
        }
    }

    /// Com um ponto de folga em toda a volta: a divisa desenhada é arredondada e tem espessura.
    func holds(_ place: Int?, _ box: MapLabels.Box, _ unit: Double) -> Bool {
        let scale = Double(WorldShape.detail) / unit
        var left = Int((box.x * scale).rounded(.down)) - 1, right = Int(((box.x + box.width) * scale).rounded(.up)) + 1
        var top = Int((box.y * scale).rounded(.down)) - 1, bottom = Int(((box.y + box.height) * scale).rounded(.up)) + 1
        if place == nil {
            // A borda do papel é mar.
            (left, top, right, bottom) = (max(0, left - 2), max(0, top - 2), min(columns, right + 2), min(rows, bottom + 2))
            if left >= right || top >= bottom { return true }
        }
        guard left >= 0, top >= 0, right <= columns, bottom <= rows, left < right, top < bottom else { return false }
        let wide = columns + 1, start = (place ?? sea) * wide * (rows + 1)
        let high = start + top * wide, low = start + bottom * wide
        return Int(sums[low + right] - sums[high + right] - sums[low + left] + sums[high + left]) == (right - left) * (bottom - top)
    }

    /// Da borda do retângulo ao ponto mais próximo do contorno da terra.
    static func distance(from box: MapLabels.Box, to place: Int, _ shape: WorldShape, _ unit: Double) -> Double {
        var least = Double.infinity
        for loop in shape.outlines[place] {
            for index in stride(from: 0, to: loop.count, by: 4) {
                let dx = max(box.x - loop[index].x * unit, 0, loop[index].x * unit - box.x - box.width)
                let dy = max(box.y - loop[index].y * unit, 0, loop[index].y * unit - box.y - box.height)
                least = min(least, dx * dx + dy * dy)
            }
        }
        return least.squareRoot()
    }

    static func crosses(_ box: MapLabels.Box, _ a: MapPoint, _ b: MapPoint, _ unit: Double) -> Bool {
        (0...40).contains { step in
            let t = Double(step) / 40, x = (a.x + (b.x - a.x) * t) * unit, y = (a.y + (b.y - a.y) * t) * unit
            return x > box.x - 2 && x < box.x + box.width + 2 && y > box.y - 2 && y < box.y + box.height + 2
        }
    }
}
