import SuiteCore

/// Quantas pedras faltam para cada cor ligar as suas bordas se o adversário parasse de jogar.
struct HexDistance {
    /// Total de pedras que faltam. `nil` se o adversário já fechou o caminho.
    let missing: Int?
    /// Casas vazias que ganham na hora.
    let winningCells: [Int]

    init(_ grid: HexGrid, _ color: HexGrid.Cell) {
        let fromStart = Self.steps(grid, color, atEnd: false)
        let fromEnd = Self.steps(grid, color, atEnd: true)
        var best = Int.max
        var winning: [Int] = []
        for cell in grid.playable where fromStart[cell] < Int.max && fromEnd[cell] < Int.max {
            let isEmpty = grid.cells[cell] == HexGrid.empty
            // Uma casa vazia foi contada pelos dois lados.
            let total = fromStart[cell] + fromEnd[cell] - (isEmpty ? 1 : 0)
            best = min(best, total)
            if isEmpty, total == 1 { winning.append(cell) }
        }
        missing = best == Int.max ? nil : best
        winningCells = best == 1 ? winning : []
    }

    /// Pedras que faltam entre uma borda e cada casa, contando a própria casa se ela está vazia.
    private static func steps(_ grid: HexGrid, _ color: HexGrid.Cell, atEnd: Bool) -> [Int] {
        var result = Array(repeating: Int.max, count: grid.cells.count)
        let edge = atEnd ? grid.side : 1
        var level = grid.playable.filter { cell in
            let reach = color == HexGrid.red ? cell / grid.width : cell % grid.width
            return reach == edge && grid.cells[cell] & (3 - color) == 0
        }
        var distance = 0
        // `level` traz as casas alcançáveis a esta distância; pedras próprias se percorrem de graça.
        while !level.isEmpty {
            var next: [Int] = []
            var index = 0
            while index < level.count {
                let cell = level[index]
                index += 1
                if result[cell] != Int.max { continue }
                if grid.cells[cell] == HexGrid.empty, distance == 0 {
                    next.append(cell)
                    continue
                }
                result[cell] = distance
                for step in grid.ring where !grid.isFrame(cell + step) && result[cell + step] == Int.max {
                    if grid.cells[cell + step] == color { level.append(cell + step) }
                    if grid.cells[cell + step] == HexGrid.empty { next.append(cell + step) }
                }
            }
            level = next
            distance += 1
        }
        return result
    }
}
