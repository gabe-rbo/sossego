import SuiteCore

extension AlvaraRules {
    public static func newGame(options: AlvaraOptions, seed: UInt64) throws -> AlvaraState {
        var random = SeededGenerator(seed: seed)
        let ground = terrain(options.terrain, &random)
        return AlvaraState(options: options, ground: ground, random: random)
    }

    private static func terrain(_ terrain: Terrain, _ random: inout SeededGenerator) -> [Ground] {
        var ground = Array(repeating: Ground.plain, count: Land.count)
        let width = Land.width, height = Land.height

        func fill(_ kind: Ground, _ x: Int, _ y: Int) {
            if let cell = Land.cell(x, y), ground[cell] == .plain { ground[cell] = kind }
        }
        func blob(_ kind: Ground, _ x: Int, _ y: Int, size: Int) {
            var x = x, y = y
            for _ in 0..<size {
                for (dx, dy) in [(0, 0), (1, 0), (0, 1), (-1, 0), (0, -1)] { fill(kind, x + dx, y + dy) }
                x += random.int(below: 3) - 1
                y += random.int(below: 3) - 1
            }
        }
        /// Uma beirada que anda no máximo uma casa por linha.
        func edge(_ count: Int, from start: Int, in range: ClosedRange<Int>) -> [Int] {
            var at = start
            return (0..<count).map { _ in
                at = min(range.upperBound, max(range.lowerBound, at + random.int(below: 3) - 1))
                return at
            }
        }

        switch terrain {
        case .valley:
            let bank = edge(height, from: 14 + random.int(below: 20), in: 9...38)
            for y in 0..<height { for x in bank[y]..<bank[y] + 3 { fill(.water, x, y) } }
        case .hills:
            for _ in 0..<3 { blob(.water, 5 + random.int(below: width - 10), 4 + random.int(below: height - 8), size: 9) }
        case .coast:
            let shore = edge(width, from: 24, in: 21...27)
            for x in 0..<width { for y in shore[x]..<height { fill(.water, x, y) } }
        case .island:
            let west = edge(height, from: 7, in: 4...10), east = edge(height, from: width - 8, in: width - 11...width - 5)
            for y in 0..<height {
                // As pontas da ilha se fecham.
                let pinch = max(0, 6 - min(y, height - 1 - y)) * 3
                for x in 0..<width where x < west[y] + pinch || x > east[y] - pinch || !(3..<height - 3 ~= y) { fill(.water, x, y) }
            }
        }
        for _ in 0..<(terrain == .hills ? 26 : 11) {
            blob(.woods, random.int(below: width), random.int(below: height), size: 5 + random.int(below: 9))
        }
        return ground
    }
}
