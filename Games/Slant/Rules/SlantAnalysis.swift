import GraphKit
import SuiteCore

/// O que a interface mostra sobre uma posição, calculado só pelas regras.
/// Calcule uma vez por posição e reutilize.
public struct SlantAnalysis: Equatable, Sendable {
    public enum ClueStatus: Equatable, Sendable {
        /// Ainda faltam diagonais e há casas para elas.
        case pending
        /// Tem exatamente o número pedido.
        case satisfied
        case tooMany
        /// As casas vazias em volta já não bastam.
        case notEnoughRoom

        public var isViolated: Bool { self == .tooMany || self == .notEnoughRoom }
    }

    /// Uma entrada para cada canto numerado.
    public let clues: [GridPoint: ClueStatus]
    /// Casas cuja diagonal faz parte de um laço fechado.
    public let loopCells: Set<GridPoint>
    public let emptyCount: Int
    public let isSolved: Bool

    public init(of state: SlantState) {
        let board = state.board
        var clues: [GridPoint: ClueStatus] = [:]
        for (index, clue) in board.clues.enumerated() {
            guard let clue else { continue }
            let corner = board.corners.point(index)
            let around = board.cells(around: corner)
            let touching = around.count { state[$0.cell] == $0.touching }
            let free = around.count { state[$0.cell] == nil }
            clues[corner] = touching == clue ? .satisfied
                : touching > clue ? .tooMany
                : touching + free < clue ? .notEnoughRoom
                : .pending
        }

        var cells: [GridPoint] = []
        var edges: [GraphEdge] = []
        for cell in board.size.points {
            guard let slope = state[cell] else { continue }
            let (a, b) = SlantBoard.ends(of: slope, in: cell)
            cells.append(cell)
            edges.append(GraphEdge(board.corners.index(a), board.corners.index(b)))
        }
        let inCycle = edgesInCycles(pointCount: board.corners.count, edges: edges)

        self.clues = clues
        loopCells = Set(zip(cells, inCycle).filter(\.1).map(\.0))
        emptyCount = board.size.count - cells.count
        isSolved = emptyCount == 0 && loopCells.isEmpty && clues.values.allSatisfy { $0 == .satisfied }
    }
}
