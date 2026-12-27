/// Uma região em que cada número aparece uma única vez.
public struct SudokuHouse: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case row(Int)
        case column(Int)
        case box(Int)
        /// 0 é a diagonal que desce, 1 a que sobe.
        case diagonal(Int)
    }

    public let kind: Kind
    /// Índices das casas, linha por linha.
    public let cells: [Int]
}

/// A geometria de um tabuleiro: lado, blocos e, no Sudoku X, as duas diagonais.
public struct SudokuGrid: Sendable {
    public let side: Int
    public let boxRows: Int
    public let boxColumns: Int
    public let hasDiagonals: Bool
    /// Linhas, colunas, blocos e diagonais, nesta ordem.
    public let houses: [SudokuHouse]
    /// Para cada casa, as outras que não podem ter o mesmo número, em ordem crescente.
    public let peers: [[Int]]
    /// Para cada casa, os índices em `houses` das regiões que a contêm.
    public let housesOfCell: [[Int]]

    public var cellCount: Int { side * side }
    /// Todos os números de 1 a `side`, um por bit.
    public var allDigits: UInt16 { (1 << UInt16(side)) - 1 }

    public init(side: Int, diagonals: Bool) {
        precondition([4, 6, 9].contains(side), "Lados aceitos: 4, 6 e 9.")
        self.side = side
        hasDiagonals = diagonals
        let rows = side == 9 ? 3 : 2
        let columns = side / rows
        (boxRows, boxColumns) = (rows, columns)

        var houses: [SudokuHouse] = []
        for r in 0..<side { houses.append(.init(kind: .row(r), cells: (0..<side).map { r * side + $0 })) }
        for c in 0..<side { houses.append(.init(kind: .column(c), cells: (0..<side).map { $0 * side + c })) }
        for b in 0..<side {
            let top = b / (side / columns) * rows, left = b % (side / columns) * columns
            var cells: [Int] = []
            for r in top..<top + rows { for c in left..<left + columns { cells.append(r * side + c) } }
            houses.append(.init(kind: .box(b), cells: cells))
        }
        if diagonals {
            houses.append(.init(kind: .diagonal(0), cells: (0..<side).map { $0 * side + $0 }))
            houses.append(.init(kind: .diagonal(1), cells: (0..<side).map { $0 * side + side - 1 - $0 }))
        }
        self.houses = houses

        var housesOfCell = Array(repeating: [Int](), count: side * side)
        for (h, house) in houses.enumerated() { for i in house.cells { housesOfCell[i].append(h) } }
        self.housesOfCell = housesOfCell

        peers = (0..<side * side).map { i in
            var seen = Array(repeating: false, count: side * side)
            for h in housesOfCell[i] { for j in houses[h].cells where j != i { seen[j] = true } }
            return seen.indices.filter { seen[$0] }
        }
    }

    private static let cache: [SudokuGrid] = [4, 6, 9].flatMap { side in
        [false, true].map { SudokuGrid(side: side, diagonals: $0) }
    }

    /// A mesma geometria, sem refazer as contas.
    public static func shared(side: Int, diagonals: Bool) -> SudokuGrid {
        cache.first { $0.side == side && $0.hasDiagonals == diagonals }!
    }
}

extension UInt16 {
    /// Os números presentes em uma máscara de candidatos, do menor para o maior.
    public var digits: [Int] {
        var mask = self, result: [Int] = []
        while mask != 0 {
            result.append(mask.trailingZeroBitCount + 1)
            mask &= mask - 1
        }
        return result
    }

    public static func digit(_ d: Int) -> UInt16 { 1 << UInt16(d - 1) }
}
