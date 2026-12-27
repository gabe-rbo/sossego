import SuiteCore

/// O que a interface mostra sobre uma posição, calculado só pelas regras.
/// Calcule uma vez por posição e reutilize.
public struct PalisadeAnalysis: Equatable, Sendable {
    public enum ClueStatus: Equatable, Sendable {
        /// Ainda faltam cercas e há traços livres para elas.
        case pending
        /// Tem exatamente o número pedido.
        case satisfied
        case tooMany
        /// Os traços sem anotação já não bastam.
        case notEnoughRoom

        public var isViolated: Bool { self == .tooMany || self == .notEnoughRoom }
    }

    /// Só as casas com número.
    public let clues: [GridPoint: ClueStatus]
    /// Áreas cercadas por todos os lados com o tamanho certo.
    public let finishedAreas: [Set<GridPoint>]
    /// Áreas cercadas que não dá para dividir em regiões do tamanho certo. Quando há uma, há sempre outra; a maior
    /// fica de fora se nela ainda cabe uma região, porque quase sempre é só o resto do tabuleiro.
    public let wrongAreas: [Set<GridPoint>]
    public let isSolved: Bool

    public init(of state: PalisadeState) {
        let board = state.board
        var clues: [GridPoint: ClueStatus] = [:]
        for cell in board.size.points {
            guard let clue = board.clue(at: cell) else { continue }
            let marks = board.edges(around: cell).map { state.marks[$0] }
            let fences = marks.count { $0 == .fence }
            let free = marks.count { $0 == .empty }
            clues[cell] = fences == clue ? .satisfied
                : fences > clue ? .tooMany
                : fences + free < clue ? .notEnoughRoom
                : .pending
        }

        var areas: [Set<GridPoint>] = [], seen: Set<GridPoint> = []
        for start in board.size.points where !seen.contains(start) {
            var area: Set = [start], queue = [start]
            while let cell = queue.popLast() {
                for edge in board.edges(around: cell) where state.marks[edge] != .fence {
                    guard let (a, b) = board.cells(beside: edge) else { continue }
                    let next = a == cell ? b : a
                    if area.insert(next).inserted { queue.append(next) }
                }
            }
            seen.formUnion(area)
            areas.append(area)
        }
        /// Uma cerca com a mesma área dos dois lados não separa nada.
        func hasLooseFence(_ area: Set<GridPoint>) -> Bool {
            area.contains { cell in
                board.edges(around: cell).contains { edge in
                    guard state.marks[edge] == .fence, let (a, b) = board.cells(beside: edge) else { return false }
                    return area.contains(a) && area.contains(b)
                }
            }
        }
        self.clues = clues
        finishedAreas = areas.filter { $0.count == board.regionSize && !hasLooseFence($0) }
        var wrong = areas.filter { $0.count % board.regionSize != 0 }.sorted { ($0.count, $0.min()!) < ($1.count, $1.min()!) }
        if let largest = wrong.last, largest.count > board.regionSize { wrong.removeLast() }
        wrongAreas = wrong
        isSolved = finishedAreas.count == areas.count && clues.values.allSatisfy { $0 == .satisfied }
    }
}
