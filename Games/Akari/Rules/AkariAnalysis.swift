import SuiteCore

/// O que a interface mostra sobre uma posição, calculado só pelas regras.
/// Calcule uma vez por posição e reutilize.
public struct AkariAnalysis: Equatable, Sendable {
    public enum ClueStatus: Equatable, Sendable {
        /// Ainda faltam lâmpadas e há casas para elas.
        case pending
        /// Tem exatamente o número pedido.
        case satisfied
        case tooManyLamps
        /// As vizinhas vazias e sem luz já não bastam. Casas com × não contam como livres.
        case notEnoughRoom

        public var isViolated: Bool { self == .tooManyLamps || self == .notEnoughRoom }
    }

    /// Casas brancas iluminadas, inclusive as que têm lâmpada.
    public let lit: Set<GridPoint>
    /// Lâmpadas que iluminam outra lâmpada.
    public let conflictingLamps: Set<GridPoint>
    /// Uma entrada para cada casa preta numerada.
    public let clues: [GridPoint: ClueStatus]
    public let isSolved: Bool

    public init(of state: AkariState) {
        let board = state.board
        var lit: Set<GridPoint> = []
        var conflicts: Set<GridPoint> = []
        for lamp in state.lamps {
            lit.insert(lamp)
            for cell in board.cellsSeen(from: lamp) {
                lit.insert(cell)
                if state[cell] == .lamp { conflicts.insert(lamp) }
            }
        }

        var clues: [GridPoint: ClueStatus] = [:]
        for (index, cell) in board.cells.enumerated() {
            guard case .black(let clue?) = cell else { continue }
            let p = board.size.point(index)
            let neighbors = board.size.neighbors(of: p).filter(board.isWhite)
            let lamps = neighbors.count { state[$0] == .lamp }
            let free = neighbors.count { state[$0] == .empty && !lit.contains($0) }
            clues[p] = lamps == clue ? .satisfied
                : lamps > clue ? .tooManyLamps
                : lamps + free < clue ? .notEnoughRoom
                : .pending
        }

        self.lit = lit
        self.conflictingLamps = conflicts
        self.clues = clues
        isSolved = conflicts.isEmpty
            && lit.count == board.cells.count { $0 == .white }
            && clues.values.allSatisfy { $0 == .satisfied }
    }
}
