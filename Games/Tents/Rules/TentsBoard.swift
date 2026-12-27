import SuiteCore

/// O tabuleiro impresso: as árvores e quantas barracas há em cada fileira. Não muda durante a partida.
public struct TentsBoard: Hashable, Sendable {
    public let size: GridSize
    /// Linha por linha.
    public let trees: [Bool]
    /// Quantas barracas em cada linha e em cada coluna.
    public let rowClues: [Int]
    public let columnClues: [Int]

    /// Falha se os números não somam uma barraca por árvore.
    public init?(size: GridSize, trees: [Bool], rowClues: [Int], columnClues: [Int]) {
        let count = trees.count { $0 }
        guard size.count > 0, size.rows <= 20, size.columns <= 20, trees.count == size.count,
              rowClues.count == size.rows, columnClues.count == size.columns,
              rowClues.allSatisfy({ (0...count).contains($0) }), columnClues.allSatisfy({ (0...count).contains($0) }),
              rowClues.reduce(0, +) == count, columnClues.reduce(0, +) == count
        else { return nil }
        self.size = size
        self.trees = trees
        self.rowClues = rowClues
        self.columnClues = columnClues
    }

    /// Uma linha de texto por fileira: `T` é uma árvore e `.` uma casa livre.
    public init?(rows: [String], rowClues: [Int], columnClues: [Int]) {
        guard let columns = rows.first?.count, columns > 0, rows.allSatisfy({ $0.count == columns }),
              rows.joined().allSatisfy({ ".T".contains($0) })
        else { return nil }
        self.init(
            size: GridSize(rows: rows.count, columns: columns), trees: rows.joined().map { $0 == "T" },
            rowClues: rowClues, columnClues: columnClues)
    }

    public var rows: [String] {
        (0..<size.rows).map { row in
            String(trees[row * size.columns ..< (row + 1) * size.columns].map { $0 ? "T" : "." })
        }
    }

    /// Primeiro as linhas, depois as colunas.
    public var lineCount: Int { size.rows + size.columns }
    public func clue(ofLine line: Int) -> Int { line < size.rows ? rowClues[line] : columnClues[line - size.rows] }

    /// Todas as casas da fileira, com as árvores.
    public func cells(ofLine line: Int) -> [Int] {
        line < size.rows
            ? (0..<size.columns).map { line * size.columns + $0 }
            : (0..<size.rows).map { $0 * size.columns + line - size.rows }
    }

    /// As vizinhas pelos lados.
    public func beside(_ cell: Int) -> [Int] { size.neighbors(of: size.point(cell)).map(size.index) }

    /// As vizinhas pelos lados e pelas pontas.
    public func around(_ cell: Int) -> [Int] {
        let center = size.point(cell)
        return (-1...1).flatMap { row in (-1...1).map { GridPoint(center.row + row, center.column + $0) } }
            .filter { $0 != center && size.contains($0) }.map(size.index)
    }

    /// Para cada barraca, a árvore dela em uma combinação que atende o maior número de barracas possível.
    func pairs(tents: [Int]) -> [Int: Int] {
        var tentOfTree: [Int: Int] = [:]
        func assign(_ tent: Int, _ tried: inout Set<Int>) -> Bool {
            for tree in beside(tent) where trees[tree] && tried.insert(tree).inserted {
                if tentOfTree[tree] == nil || assign(tentOfTree[tree]!, &tried) {
                    tentOfTree[tree] = tent
                    return true
                }
            }
            return false
        }
        for tent in tents {
            var tried: Set<Int> = []
            _ = assign(tent, &tried)
        }
        return Dictionary(uniqueKeysWithValues: tentOfTree.map { ($1, $0) })
    }
}

/// Um arquivo inválido é recusado ao abrir.
extension TentsBoard: Codable {
    private enum CodingKeys: CodingKey { case rows, rowClues, columnClues }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let board = TentsBoard(
            rows: try container.decode([String].self, forKey: .rows),
            rowClues: try container.decode([Int].self, forKey: .rowClues),
            columnClues: try container.decode([Int].self, forKey: .columnClues))
        else {
            throw DecodingError.dataCorruptedError(forKey: .rows, in: container, debugDescription: "Tabuleiro de Barracas inválido.")
        }
        self = board
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(rows, forKey: .rows)
        try container.encode(rowClues, forKey: .rowClues)
        try container.encode(columnClues, forKey: .columnClues)
    }
}
