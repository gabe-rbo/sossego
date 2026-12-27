import GraphKit
import SuiteCore

/// O que a interface mostra sobre uma posição, calculado só pelas regras.
/// Calcule uma vez por posição e reutilize.
public struct LoopAnalysis: Equatable, Sendable {
    public enum ClueStatus: Equatable, Sendable {
        /// Ainda faltam lados e há traços livres para eles.
        case pending
        /// Tem exatamente o número pedido.
        case satisfied
        case tooMany
        /// Os traços sem × já não bastam.
        case notEnoughRoom

        public var isViolated: Bool { self == .tooMany || self == .notEnoughRoom }
    }

    /// Só as casas com número.
    public let clues: [GridPoint: ClueStatus]
    /// Cantos onde se encontram três ou quatro linhas.
    public let crowdedCorners: Set<GridPoint>
    /// Linhas de laços fechados antes da hora: há linha fora deles ou número sem cumprir.
    public let closedEdges: Set<Int>
    public let isSolved: Bool

    public init(of state: LoopState) {
        let board = state.board
        var clues: [GridPoint: ClueStatus] = [:]
        for cell in board.size.points {
            guard let clue = board.clue(at: cell) else { continue }
            let marks = board.edges(around: cell).map { state.marks[$0] }
            let lines = marks.count { $0 == .line }
            let open = marks.count { $0 == .empty }
            clues[cell] = lines == clue ? .satisfied
                : lines > clue ? .tooMany
                : lines + open < clue ? .notEnoughRoom
                : .pending
        }

        let lines = state.marks.indices.filter { state.marks[$0] == .line }
        let edges = lines.map { edge in
            let (a, b) = board.ends(of: edge)
            return GraphEdge(board.corners.index(a), board.corners.index(b))
        }
        var degrees = Array(repeating: 0, count: board.corners.count)
        var groups = DisjointSets(count: board.corners.count)
        for edge in edges {
            degrees[edge.a] += 1
            degrees[edge.b] += 1
            groups.join(edge.a, edge.b)
        }
        // Um laço só: todo canto usado tem duas linhas e todos estão ligados.
        let used = degrees.count { $0 > 0 }
        isSolved = !lines.isEmpty && degrees.allSatisfy { $0 == 0 || $0 == 2 } && groups.size(of: edges[0].a) == used
            && clues.values.allSatisfy { $0 == .satisfied }

        self.clues = clues
        crowdedCorners = Set(board.corners.points.filter { degrees[board.corners.index($0)] > 2 })
        closedEdges = isSolved
            ? [] : Set(zip(lines, edgesInCycles(pointCount: board.corners.count, edges: edges)).filter(\.1).map(\.0))
    }
}
