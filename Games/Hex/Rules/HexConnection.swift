/// Diz se uma cor já liga as suas bordas por pedras que se tocam e por pontes com casas separadas. Nesse caso
/// ganha mesmo que o adversário jogue agora: para cada invasão há uma resposta que não atrapalha as outras.
///
/// Pode deixar de ver uma ligação, mas nunca inventa uma.
struct HexConnection {
    private let grid: HexGrid
    /// Lidas a cada consulta; quem criou esta estrutura as mantém vivas e pode mudá-las.
    private let cells: UnsafeMutablePointer<HexGrid.Cell>
    private let marks: UnsafeMutablePointer<UInt32>
    private let ring: UnsafeMutablePointer<Int>
    private let isFrame: UnsafeMutablePointer<Bool>
    private var stamp: UInt32 = 0

    init(_ grid: HexGrid, cells: UnsafeMutablePointer<HexGrid.Cell>) {
        self.grid = grid
        self.cells = cells
        marks = .allocate(capacity: grid.cells.count)
        marks.initialize(repeating: 0, count: grid.cells.count)
        isFrame = .allocate(capacity: grid.cells.count)
        for i in grid.cells.indices { isFrame[i] = grid.isFrame(i) }
        ring = .allocate(capacity: 7)
        for i in 0..<7 { ring[i] = grid.ring[i % 6] }
    }

    func deallocate() {
        marks.deallocate()
        ring.deallocate()
        isFrame.deallocate()
    }

    static func isGuaranteed(_ grid: HexGrid, _ color: HexGrid.Cell) -> Bool {
        var cells = grid.cells
        return cells.withUnsafeMutableBufferPointer { buffer in
            var connection = HexConnection(grid, cells: buffer.baseAddress!)
            defer { connection.deallocate() }
            return connection.isGuaranteed(color)
        }
    }

    mutating func isGuaranteed(_ color: HexGrid.Cell) -> Bool {
        stamp += 1
        for i in 1...grid.side {
            let start = color == HexGrid.red ? i : i * grid.width
            if marks[start] != stamp, follow(start, color) { return true }
        }
        return false
    }

    private func isGoal(_ cell: Int, _ color: HexGrid.Cell) -> Bool {
        color == HexGrid.red ? cell >= grid.width * (grid.side + 1) : cell % grid.width == grid.side + 1
    }

    /// Anda pelas pedras. Uma casa vazia marcada pertence a uma ponte do caminho atual e não serve a outra.
    private func follow(_ cell: Int, _ color: HexGrid.Cell) -> Bool {
        marks[cell] = stamp
        if isGoal(cell, color) { return true }
        for i in 0..<6 {
            let next = cell + ring[i]
            guard isInside(next), cells[next] & color != 0, marks[next] != stamp,
                  !isFrame[next] || !isFrame[cell] && isGoal(next, color) else { continue }
            if follow(next, color) { return true }
        }
        for i in 0..<6 {
            let (a, b) = (cell + ring[i], cell + ring[i + 1])
            guard isInside(a), isInside(b), cells[a] == HexGrid.empty, cells[b] == HexGrid.empty,
                  marks[a] != stamp, marks[b] != stamp else { continue }
            let next = a + ring[i + 1]
            guard cells[next] & color != 0, marks[next] != stamp, !isFrame[next] || isGoal(next, color) else { continue }
            marks[a] = stamp
            marks[b] = stamp
            if follow(next, color) { return true }
            marks[a] = 0
            marks[b] = 0
        }
        return false
    }

    /// O caminho parte da moldura, e as vizinhas dela podem sair do vetor ou dar a volta para o lado oposto.
    /// Por isso também não se passa de uma casa da moldura para outra.
    private func isInside(_ cell: Int) -> Bool { cell >= 0 && cell < grid.cells.count }
}
