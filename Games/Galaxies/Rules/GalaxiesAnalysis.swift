import SuiteCore

/// O que a interface mostra sobre uma posição, calculado só pelas regras.
/// Calcule uma vez por posição e reutilize.
public struct GalaxiesAnalysis: Equatable, Sendable {
    /// Casas separadas do ponto da sua galáxia, sem nenhum caminho livre até ele.
    public let strandedCells: Set<GridPoint>
    /// Casas ainda sem galáxia.
    public let emptyCount: Int
    /// Galáxias em um só pedaço e sem casas vazias encostadas.
    public let closedGalaxies: Set<Int>
    public let isSolved: Bool

    public init(of state: GalaxiesState) {
        let (board, size) = (state.board, state.board.size)
        var stranded: Set<GridPoint> = []
        var closed: Set<Int> = []
        var isWhole = true
        var members = Array(repeating: [GridPoint](), count: board.dots.count)
        for cell in size.points {
            if let galaxy = state[cell] { members[galaxy].append(cell) }
        }

        /// As casas a que se chega a partir do ponto, passando só pelas permitidas.
        func reach(_ galaxy: Int, through isOpen: (GridPoint) -> Bool) -> Set<GridPoint> {
            var frontier = board.core(of: galaxy)
            var seen = Set(frontier)
            while let cell = frontier.popLast() {
                for next in size.neighbors(of: cell) where !seen.contains(next) && isOpen(next) {
                    seen.insert(next)
                    frontier.append(next)
                }
            }
            return seen
        }

        for galaxy in board.dots.indices {
            let connected = reach(galaxy) { state[$0] == galaxy }
            if connected.count < members[galaxy].count {
                isWhole = false
                let possible = reach(galaxy) { state[$0] == galaxy || state[$0] == nil }
                stranded.formUnion(members[galaxy].filter { !possible.contains($0) })
            } else if members[galaxy].allSatisfy({ size.neighbors(of: $0).allSatisfy { state[$0] != nil } }) {
                closed.insert(galaxy)
            }
        }
        strandedCells = stranded
        closedGalaxies = closed
        emptyCount = state.owners.count { $0 == nil }
        isSolved = isWhole && emptyCount == 0
    }
}
