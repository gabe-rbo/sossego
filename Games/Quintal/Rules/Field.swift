import DefenseKit
import SuiteCore

/// O quintal: uma grade em que cada torre ocupa quatro casas e o que sobra é o caminho.
///
/// Guarda, para cada saída, quanto falta andar a partir de cada casa. Isso só muda quando uma torre entra ou
/// sai, então os inimigos não procuram caminho a cada passo.
public struct Field: Codable, Equatable, Sendable {
    public static let columns = 24
    public static let rows = 18
    public static let size = GridSize(rows: rows, columns: columns)
    /// Casa que não alcança a saída.
    public static let unreachable = 1_000_000

    /// Por onde entram e para onde vão.
    public enum Crossing: Int, CaseIterable, Codable, Sendable { case across, down }

    /// Torre em cada casa, -1 se está livre ou -2 se há um obstáculo do quintal.
    private(set) var occupant: [Int]
    /// Por saída, o que falta andar de cada casa, em décimos de casa.
    private(set) var remaining: [[Int]]

    public init(obstacles: [GridPoint] = []) {
        occupant = Array(repeating: -1, count: Self.size.count)
        for corner in obstacles { for cell in Self.footprint(corner) ?? [] { occupant[cell] = -2 } }
        remaining = []
        remaining = Crossing.allCases.map { distances(to: $0) }
    }

    static func index(_ column: Int, _ row: Int) -> Int { row * columns + column }
    static func contains(_ column: Int, _ row: Int) -> Bool {
        column >= 0 && row >= 0 && column < columns && row < rows
    }

    public static func center(_ cell: Int) -> Place {
        Place(Double(cell % columns) + 0.5, Double(cell / columns) + 0.5)
    }

    /// As casas da entrada e da saída, no meio de cada lado.
    public static func entrance(_ crossing: Crossing) -> [Int] {
        switch crossing {
        case .across: (7...10).map { index(0, $0) }
        case .down: (10...13).map { index($0, 0) }
        }
    }

    public static func exit(_ crossing: Crossing) -> [Int] {
        switch crossing {
        case .across: (7...10).map { index(columns - 1, $0) }
        case .down: (10...13).map { index($0, rows - 1) }
        }
    }

    static let gates: Set<Int> = Set(Crossing.allCases.flatMap { entrance($0) + exit($0) })

    /// As quatro casas de uma torre com o canto de cima à esquerda em `corner`, ou `nil` se ela sai do campo.
    public static func footprint(_ corner: GridPoint) -> [Int]? {
        guard contains(corner.column, corner.row), contains(corner.column + 1, corner.row + 1) else { return nil }
        let first = index(corner.column, corner.row)
        return [first, first + 1, first + columns, first + columns + 1]
    }

    public func isFree(_ cell: Int) -> Bool { occupant[cell] == -1 }
    public func tower(at cell: Int) -> Int? { occupant[cell] >= 0 ? occupant[cell] : nil }

    /// Vizinhas de uma casa, em ordem fixa: primeiro as retas, depois as diagonais que não cortam quina.
    func neighbors(of cell: Int, _ visit: (_ next: Int, _ cost: Int) -> Void) {
        let column = cell % Self.columns, row = cell / Self.columns
        func open(_ c: Int, _ r: Int) -> Bool { Self.contains(c, r) && occupant[Self.index(c, r)] == -1 }
        let east = open(column + 1, row), south = open(column, row + 1)
        let west = open(column - 1, row), north = open(column, row - 1)
        if east { visit(cell + 1, 10) }
        if south { visit(cell + Self.columns, 10) }
        if west { visit(cell - 1, 10) }
        if north { visit(cell - Self.columns, 10) }
        if east, south, open(column + 1, row + 1) { visit(cell + Self.columns + 1, 14) }
        if west, south, open(column - 1, row + 1) { visit(cell + Self.columns - 1, 14) }
        if east, north, open(column + 1, row - 1) { visit(cell - Self.columns + 1, 14) }
        if west, north, open(column - 1, row - 1) { visit(cell - Self.columns - 1, 14) }
    }

    /// Dijkstra a partir da saída, com uma fila por distância: os custos são pequenos e inteiros.
    func distances(to crossing: Crossing) -> [Int] {
        var result = Array(repeating: Self.unreachable, count: Self.size.count)
        var buckets: [[Int]] = Array(repeating: [], count: 15)
        for cell in Self.exit(crossing) where occupant[cell] == -1 {
            result[cell] = 0
            buckets[0].append(cell)
        }
        var distance = 0
        var empty = 0
        while empty < 15 {
            let slot = distance % 15
            if buckets[slot].isEmpty {
                empty += 1
            } else {
                empty = 0
                let cells = buckets[slot]
                buckets[slot] = []
                for cell in cells where result[cell] == distance {
                    neighbors(of: cell) { next, cost in
                        guard distance + cost < result[next] else { return }
                        result[next] = distance + cost
                        buckets[(distance + cost) % 15].append(next)
                    }
                }
            }
            distance += 1
        }
        return result
    }

    /// Para onde ir a partir de uma casa. Em empate segue reto, se der.
    func step(from cell: Int, toward crossing: Crossing, keeping last: Int = 0) -> Int? {
        let map = remaining[crossing.rawValue]
        guard map[cell] != Self.unreachable, map[cell] > 0 else { return nil }
        var best: (cell: Int, total: Int)?
        neighbors(of: cell) { next, cost in
            guard map[next] != Self.unreachable else { return }
            let total = map[next] + cost
            if best == nil || total < best!.total || total == best!.total && next - cell == last { best = (next, total) }
        }
        return best?.cell
    }

    /// O caminho mais curto de uma casa até a saída, para mostrar na tela.
    public func route(from cell: Int, toward crossing: Crossing) -> [Int] {
        var path = [cell]
        var last = 0
        while let next = step(from: path[path.count - 1], toward: crossing, keeping: last), path.count < Self.size.count {
            last = next - path[path.count - 1]
            path.append(next)
        }
        return path
    }

    /// A melhor casa de entrada, ou `nil` se nenhuma alcança a saída.
    public func bestEntrance(_ crossing: Crossing) -> Int? {
        let map = remaining[crossing.rawValue]
        // Entre as igualmente boas, a mais central.
        let doors = Self.entrance(crossing)
        return [1, 2, 0, 3].map { doors[$0] }.filter { map[$0] != Self.unreachable }.min { map[$0] < map[$1] }
    }

    /// Só marca as casas. Quem chama refaz os caminhos depois.
    mutating func fill(_ cells: [Int]) { for cell in cells { occupant[cell] = 0 } }

    /// Ocupa as casas e refaz os caminhos.
    mutating func occupy(_ cells: [Int], with tower: Int) {
        for cell in cells { occupant[cell] = tower }
        remaining = Crossing.allCases.map { distances(to: $0) }
    }
}
