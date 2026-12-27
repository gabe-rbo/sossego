import SuiteCore

/// Um canteiro ainda na mão: uma das 21 formas de um a cinco quadrados ligados pelos lados.
public struct CanteiroPiece: Codable, Hashable, Identifiable, Sendable {
    /// Posição em `all`.
    public let id: Int

    public static let all: [CanteiroPiece] = shapes.indices.map { CanteiroPiece(id: $0) }

    /// Todas as formas possíveis, geradas quadrado a quadrado, da menor para a maior.
    private static let shapes: [[[GridPoint]]] = {
        var found: [[[GridPoint]]] = []
        var level: Set<[GridPoint]> = [[GridPoint(0, 0)]]
        for size in 1...5 {
            // Só a primeira de cada conjunto de giros e reflexos representa a forma.
            let distinct = Set(level.map { orientations(of: $0)[0] }).sorted { $0.lexicographicallyPrecedes($1) }
            found += distinct.map(orientations)
            guard size < 5 else { break }
            level = Set(distinct.flatMap { cells in
                cells.flatMap { cell in
                    GridDirection.allCases.map { cell.moved($0) }.filter { !cells.contains($0) }
                        .map { normalized(cells + [$0]) }
                }
            })
        }
        return found
    }()

    private static func normalized(_ cells: [GridPoint]) -> [GridPoint] {
        let top = cells.map(\.row).min()!, left = cells.map(\.column).min()!
        return cells.map { GridPoint($0.row - top, $0.column - left) }.sorted()
    }

    /// Os giros e reflexos diferentes, em ordem fixa.
    private static func orientations(of cells: [GridPoint]) -> [[GridPoint]] {
        var all: Set<[GridPoint]> = [], current = cells
        for _ in 0..<4 {
            all.insert(normalized(current))
            all.insert(normalized(current.map { GridPoint($0.row, -$0.column) }))
            current = current.map { GridPoint($0.column, -$0.row) }
        }
        return all.sorted { $0.lexicographicallyPrecedes($1) }
    }

    public var size: Int { Self.shapes[id][0].count }
    public var orientationCount: Int { Self.shapes[id].count }

    /// Os quadrados nesta orientação, com o canto de cima à esquerda em (0, 0).
    public func cells(_ orientation: Int) -> [GridPoint] { Self.shapes[id][orientation] }

    /// A orientação depois de girar um quarto de volta no sentido horário.
    public func turned(_ orientation: Int) -> Int {
        index(of: cells(orientation).map { GridPoint($0.column, -$0.row) })
    }

    /// A orientação vista no espelho, trocando esquerda e direita.
    public func flipped(_ orientation: Int) -> Int {
        index(of: cells(orientation).map { GridPoint($0.row, -$0.column) })
    }

    private func index(of cells: [GridPoint]) -> Int { Self.shapes[id].firstIndex(of: Self.normalized(cells))! }
}
