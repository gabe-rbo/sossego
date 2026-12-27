import GraphKit
import SuiteCore

/// O que a interface mostra sobre uma posição, calculado só pelas regras.
/// Calcule uma vez por posição e reutilize.
public struct PearlAnalysis: Equatable, Sendable {
    public enum Status: Equatable, Sendable {
        case pending
        /// O laço já passa por ela e pelas casas vizinhas como deve.
        case satisfied
        /// Com as linhas e os × que já estão no tabuleiro, o laço não tem mais como passar por ela.
        case violated
    }

    /// Só as casas com pérola.
    public let pearls: [GridPoint: Status]
    /// Casas com três ou quatro linhas.
    public let crowdedCells: Set<GridPoint>
    /// Linhas de laços fechados antes da hora: há linha ou pérola fora deles.
    public let closedEdges: Set<Int>
    public let isSolved: Bool

    public init(of state: PearlState) {
        let board = state.board, size = board.size
        let constraints = PearlConstraints(board)
        let current = state.marks.map { mark -> PearlEdge in
            switch mark {
            case .empty: .open
            case .line: .line
            case .blocked: .blank
            }
        }
        /// Como se nada mais fosse desenhado.
        let final = state.marks.map { $0 == .line ? PearlEdge.line : .blank }
        var pearls: [GridPoint: Status] = [:]
        for cell in size.points where board.pearl(at: cell) != nil {
            let index = size.index(cell)
            pearls[cell] = constraints.commonPassage(at: index, isWide: true, final) != nil ? .satisfied
                : constraints.commonPassage(at: index, isWide: true, current) == nil ? .violated
                : .pending
        }

        let lines = state.marks.indices.filter { state.marks[$0] == .line }
        let edges = lines.map { GraphEdge(constraints.edgeCells[$0 * 2], constraints.edgeCells[$0 * 2 + 1]) }
        var degrees = Array(repeating: 0, count: size.count)
        var groups = DisjointSets(count: size.count)
        for edge in edges {
            degrees[edge.a] += 1
            degrees[edge.b] += 1
            groups.join(edge.a, edge.b)
        }
        // Um laço só: toda casa usada tem duas linhas e todas estão ligadas.
        let used = degrees.count { $0 > 0 }
        isSolved = !lines.isEmpty && degrees.allSatisfy { $0 == 0 || $0 == 2 } && groups.size(of: edges[0].a) == used
            && pearls.values.allSatisfy { $0 == .satisfied }

        self.pearls = pearls
        crowdedCells = Set(size.points.filter { degrees[size.index($0)] > 2 })
        closedEdges = isSolved
            ? [] : Set(zip(lines, edgesInCycles(pointCount: size.count, edges: edges)).filter(\.1).map(\.0))
    }
}
