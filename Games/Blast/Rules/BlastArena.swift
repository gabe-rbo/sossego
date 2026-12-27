import SuiteCore

/// Os desenhos das pedreiras. Cada um é um quarto, espelhado para os quatro cantos.
public enum BlastArena {
    /// Seis linhas de sete casas: `#` é rocha. A última linha e a última coluna são o meio.
    static func quarter(_ arena: BlastOptions.Arena) -> [String] {
        switch arena {
        case .pillars:
            [".......",
             ".#.#.#.",
             ".......",
             ".#.#.#.",
             ".......",
             ".#.#.#."]
        case .galleries:
            [".......",
             ".##.##.",
             ".......",
             ".#...#.",
             "...##..",
             ".#....#"]
        case .crossroads:
            [".......",
             ".#..#..",
             "....#..",
             ".##...#",
             ".....#.",
             "..#...."]
        case .yard:
            [".......",
             ".#.###.",
             ".......",
             ".#.#...",
             ".#...#.",
             "...#..."]
        }
    }

    public static func rocks(_ arena: BlastOptions.Arena) -> [Bool] {
        let quarter = quarter(arena).map(Array.init)
        return (0..<BlastRules.size.count).map { index in
            let point = BlastRules.size.point(index)
            return quarter[min(point.row, BlastRules.size.rows - 1 - point.row)][
                min(point.column, BlastRules.size.columns - 1 - point.column)] == "#"
        }
    }

    /// Os quatro cantos, na ordem dos lugares: o segundo tatu fica no canto oposto ao primeiro.
    public static let spawns: [Int] = {
        let rows = BlastRules.size.rows - 1, columns = BlastRules.size.columns - 1
        return [GridPoint(0, 0), GridPoint(rows, columns), GridPoint(0, columns), GridPoint(rows, 0)]
            .map { BlastRules.size.index($0) }
    }()

    /// Casas sempre sem caixote: três para cada lado de cada canto, para a primeira bomba ter saída.
    static func isClearing(_ point: GridPoint) -> Bool {
        let row = min(point.row, BlastRules.size.rows - 1 - point.row)
        let column = min(point.column, BlastRules.size.columns - 1 - point.column)
        return (row == 0 && column <= 3) || (column == 0 && row <= 3)
    }

    /// Rochas e caixotes. Os caixotes são sorteados num quarto e espelhados, para os cantos valerem o mesmo.
    static func tiles(_ arena: BlastOptions.Arena, random: inout SeededGenerator) -> [BlastTile] {
        let rocks = rocks(arena)
        let size = BlastRules.size
        let quarterRows = size.rows / 2 + 1, quarterColumns = size.columns / 2 + 1
        var crates = [Bool](repeating: false, count: quarterRows * quarterColumns)
        for index in crates.indices { crates[index] = random.int(below: 100) < 72 }
        return (0..<size.count).map { index in
            let point = size.point(index)
            if rocks[index] { return .rock }
            if isClearing(point) { return .floor }
            let row = min(point.row, size.rows - 1 - point.row)
            let column = min(point.column, size.columns - 1 - point.column)
            return crates[row * quarterColumns + column] ? .crate : .floor
        }
    }
}
