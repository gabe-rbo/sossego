import GraphKit
import SuiteCore

/// O que a interface mostra sobre uma posição, calculado só pelas regras.
/// Calcule uma vez por posição e reutilize.
public struct NetAnalysis: Equatable, Sendable {
    /// Casas ligadas à fonte, inclusive ela.
    public let powered: Set<GridPoint>
    /// Para cada casa que faz parte de um circuito fechado, os braços dela que pertencem a ele.
    public let loopArms: [GridPoint: NetPiece]
    public let isSolved: Bool

    public init(of state: NetState) {
        let size = state.board.size
        var powered: Set = [state.board.source]
        var frontier = [state.board.source]
        while let cell = frontier.popLast() {
            for direction in state[cell].arms where state.isLinked(cell, direction) {
                let next = cell.moved(direction)
                if powered.insert(next).inserted { frontier.append(next) }
            }
        }

        var links: [(cell: GridPoint, direction: GridDirection)] = []
        for cell in size.points {
            for direction in [GridDirection.right, .down] where state.isLinked(cell, direction) {
                links.append((cell, direction))
            }
        }
        let inCycle = edgesInCycles(
            pointCount: size.count,
            edges: links.map { GraphEdge(size.index($0.cell), size.index($0.cell.moved($0.direction))) })
        var loopArms: [GridPoint: NetPiece] = [:]
        for (link, isLoop) in zip(links, inCycle) where isLoop {
            loopArms[link.cell, default: []].insert(NetPiece(link.direction))
            loopArms[link.cell.moved(link.direction), default: []].insert(NetPiece(link.direction.opposite))
        }

        self.powered = powered
        self.loopArms = loopArms
        // O total de braços já é o de uma árvore, então ligar tudo usa todos eles.
        isSolved = powered.count == size.count
    }
}

extension NetState {
    /// Se os braços das duas casas vizinhas se encontram.
    public func isLinked(_ cell: GridPoint, _ direction: GridDirection) -> Bool {
        let next = cell.moved(direction)
        return board.size.contains(next) && self[cell].reaches(direction) && self[next].reaches(direction.opposite)
    }
}
