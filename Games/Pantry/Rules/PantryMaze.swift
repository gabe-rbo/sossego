import SuiteCore

/// Uma despensa: estantes, tocas e o cesto dos gatos. Desenhos nossos, sem becos sem saída.
public struct PantryMaze: Sendable {
    public static let size = GridSize(rows: 13, columns: 19)

    /// `#` estante, `.` chão com farelo, `o` sininho, `1` e `2` bocas das tocas, `M` o camundongo e `C` o cesto.
    static let plans = [
        [
            "###################",
            "#1.......C.......2#",
            "#.#####.#.#.#####.#",
            "#o......#.#......o#",
            "#.#.#.###.###.#.#.#",
            "#.#...#.....#...#.#",
            "#.#.#.#.#.#.#.#.#.#",
            "#...#.........#...#",
            "#.###.#.#.#.#.###.#",
            "#o....#.#.#.#....o#",
            "#.###.#.#.#.#.###.#",
            "#2.......M.......1#",
            "###################",
        ],
        [
            "###################",
            "#1.......C.......2#",
            "#.###.#.#.#.#.###.#",
            "#o....#.....#....o#",
            "#.#.#.#.#.#.#.#.#.#",
            "#...#...#.#...#...#",
            "###.#.###.###.#.###",
            "#...#.........#...#",
            "#.#.###.###.###.#.#",
            "#o...............o#",
            "#.#######.#######.#",
            "#2.......M.......1#",
            "###################",
        ],
        [
            "###################",
            "#1..#....C....#..2#",
            "#.#.#.#######.#.#.#",
            "#o..#.........#..o#",
            "#.###.###.###.###.#",
            "#.......#.#.......#",
            "#.#.###.#.#.###.#.#",
            "#.......#.#.......#",
            "#.#.###.#.#.###.#.#",
            "#o..#.........#..o#",
            "#.###.###.###.###.#",
            "#2.......M.......1#",
            "###################",
        ],
    ]

    public static let all = plans.map(PantryMaze.init)

    /// A despensa de uma fase, contando de 1; depois da última, voltam do começo.
    public static func forLevel(_ level: Int) -> PantryMaze { all[(level - 1) % all.count] }

    public let walls: [Bool]
    public let bells: [GridPoint]
    public let start: GridPoint
    public let basket: GridPoint
    /// Cada boca de toca leva à outra da mesma letra.
    public let holes: [GridPoint: GridPoint]

    init(plan: [String]) {
        var walls: [Bool] = [], bells: [GridPoint] = [], mouths: [Character: [GridPoint]] = [:]
        var start = GridPoint(1, 1), basket = GridPoint(1, 1)
        for (row, line) in plan.enumerated() {
            for (column, symbol) in line.enumerated() {
                let point = GridPoint(row, column)
                walls.append(symbol == "#")
                switch symbol {
                case "o": bells.append(point)
                case "M": start = point
                case "C": basket = point
                case "1", "2": mouths[symbol, default: []].append(point)
                default: break
                }
            }
        }
        var holes: [GridPoint: GridPoint] = [:]
        for pair in mouths.values where pair.count == 2 {
            holes[pair[0]] = pair[1]
            holes[pair[1]] = pair[0]
        }
        self.walls = walls
        self.bells = bells
        self.start = start
        self.basket = basket
        self.holes = holes
    }

    public func isFloor(_ point: GridPoint) -> Bool { Self.size.contains(point) && !walls[Self.size.index(point)] }

    /// Casas com farelo no começo da fase.
    public var crumbs: [Bool] {
        Self.size.points.map { point in
            isFloor(point) && point != start && point != basket && holes[point] == nil && !bells.contains(point)
        }
    }

    /// A ordem fixa em que se desempata entre caminhos.
    static let order: [GridDirection] = [.up, .left, .down, .right]

    public func openDirections(from point: GridPoint) -> [GridDirection] {
        Self.order.filter { isFloor(point.moved($0)) }
    }

    /// Passos até `target` de todas as casas, sem usar as tocas. `Int.max` onde não se chega.
    func distances(to target: GridPoint) -> [Int] {
        var distance = Array(repeating: Int.max, count: Self.size.count)
        guard isFloor(target) else { return distance }
        var queue = [target]
        distance[Self.size.index(target)] = 0
        var next = 0
        while next < queue.count {
            let point = queue[next]
            next += 1
            for direction in Self.order {
                let other = point.moved(direction)
                guard isFloor(other), distance[Self.size.index(other)] == .max else { continue }
                distance[Self.size.index(other)] = distance[Self.size.index(point)] + 1
                queue.append(other)
            }
        }
        return distance
    }

    /// O primeiro passo do caminho mais curto do camundongo, que pode usar as tocas.
    public func firstStep(from start: GridPoint, to goal: GridPoint) -> GridDirection? {
        guard start != goal, isFloor(goal) else { return nil }
        var seen = Set([start])
        var queue: [(point: GridPoint, first: GridDirection?)] = [(start, nil)]
        var next = 0
        while next < queue.count {
            let (point, first) = queue[next]
            next += 1
            for direction in Self.order {
                var other = point.moved(direction)
                guard isFloor(other) else { continue }
                if other == goal { return first ?? direction }
                other = holes[other] ?? other
                if other == goal { return first ?? direction }
                if seen.insert(other).inserted { queue.append((other, first ?? direction)) }
            }
        }
        return nil
    }
}
