import GraphKit
import SuiteCore

/// O que a interface mostra sobre uma posição, calculado só pelas regras.
/// Calcule uma vez por posição e reutilize.
public struct BridgesAnalysis: Equatable, Sendable {
    public enum IslandStatus: Equatable, Sendable {
        /// Ainda faltam pontes e há lugar para elas.
        case pending
        /// Tem exatamente o número pedido.
        case satisfied
        case tooMany
        /// As ligações livres já não bastam. As marcadas com × e as cruzadas por pontes não contam.
        case notEnoughRoom

        public var isViolated: Bool { self == .tooMany || self == .notEnoughRoom }
    }

    /// Uma entrada para cada ilha.
    public let islands: [GridPoint: IslandStatus]
    /// Ilhas de grupos já completos que ficaram separados do resto.
    public let isolated: Set<GridPoint>
    public let isSolved: Bool

    public init(of state: BridgesState) {
        let board = state.board
        var islands: [GridPoint: IslandStatus] = [:]
        for island in board.islands {
            let count = board.count(at: island)!
            let links = board.links(of: island)
            let built = links.reduce(0) { $0 + state.marks[$1].bridges }
            let room = links.reduce(0) { total, link in
                let isClosed = state.marks[link] == .blocked || state.isCrossed(link)
                return total + (isClosed ? 0 : BridgesRules.mostBridges)
            }
            islands[island] = built == count ? .satisfied
                : built > count ? .tooMany
                : room < count ? .notEnoughRoom
                : .pending
        }

        var groups = DisjointSets(count: board.size.count)
        for (link, mark) in zip(board.links, state.marks) where mark.bridges > 0 {
            groups.join(board.size.index(link.start), board.size.index(link.end))
        }
        let unfinished = Set(board.islands.filter { islands[$0] != .satisfied }.map { groups.root(of: board.size.index($0)) })
        let isolated = board.islands.filter { island in
            let root = groups.root(of: board.size.index(island))
            return !unfinished.contains(root) && groups.size(of: root) < board.islands.count
        }

        self.islands = islands
        self.isolated = Set(isolated)
        isSolved = unfinished.isEmpty && isolated.isEmpty
    }
}
