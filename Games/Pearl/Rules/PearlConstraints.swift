import SuiteCore

enum PearlEdge: UInt8 { case open, line, blank }

/// O que não muda durante o raciocínio, em listas planas para ser rápido. `-1` quer dizer que não há.
struct PearlConstraints: Sendable {
    /// Uma forma de o laço passar por uma pérola: os lugares com linha e os vazios.
    struct Passage: Sendable {
        var lines: UInt16 = 0
        var blanks: UInt16 = 0
    }

    /// As dezesseis posições em volta de uma pérola e as passagens que cabem no tabuleiro impresso.
    ///
    /// Para cada direção `d` da pérola: o lugar `d` sai dela, `4 + d` segue reto a partir da vizinha, e `8 + d` e
    /// `12 + d` viram na vizinha, para um lado e para o outro.
    struct Surroundings: Sendable {
        let edges: [Int]
        /// Lugares fora do tabuleiro.
        let missing: UInt16
        /// Só olham a pérola: o que acontece nela e se o laço segue reto na vizinha.
        let narrow: [Passage]
        /// Também decidem por onde o laço vira na vizinha e respeitam a pérola que houver nela.
        let wide: [Passage]
    }

    let pearls: [Pearl?]
    /// Quatro por casa: cima, direita, baixo e esquerda.
    let cellEdges: [Int]
    /// Dois por traço.
    let edgeCells: [Int]
    /// Por casa; `nil` onde não há pérola.
    let surroundings: [Surroundings?]
    /// As pérolas que olham para os traços de cada casa: ela mesma e as vizinhas.
    let pearlsNear: [[Int]]

    init(_ board: PearlBoard) {
        let size = board.size
        pearls = board.pearls
        cellEdges = size.points.flatMap { cell in GridDirection.allCases.map { board.edge(from: cell, $0) ?? -1 } }
        edgeCells = (0..<board.edgeCount).flatMap { edge in
            let (a, b) = board.ends(of: edge)
            return [size.index(a), size.index(b)]
        }
        surroundings = size.points.map { cell in board.pearl(at: cell).map { Self.surroundings(of: $0, at: cell, board) } }
        pearlsNear = size.points.map { cell in
            ([cell] + size.neighbors(of: cell)).filter { board.pearl(at: $0) != nil }.map(size.index)
        }
    }

    private enum Arm: CaseIterable { case absent, straight, turn, turnOneWay, turnOtherWay }

    private static func surroundings(of pearl: Pearl, at cell: GridPoint, _ board: PearlBoard) -> Surroundings {
        let directions = GridDirection.allCases
        let edges = directions.map { board.edge(from: cell, $0) ?? -1 }
            + directions.map { board.edge(from: cell.moved($0), $0) ?? -1 }
            + directions.map { board.edge(from: cell.moved($0), $0.clockwise) ?? -1 }
            + directions.map { board.edge(from: cell.moved($0), $0.clockwise.opposite) ?? -1 }
        let missing = edges.indices.reduce(into: UInt16(0)) { if edges[$1] < 0 { $0 |= 1 << UInt16($1) } }

        func passage(_ arms: [Arm], isWide: Bool) -> Passage? {
            var result = Passage()
            for (d, arm) in arms.enumerated() {
                func add(_ place: Int, _ isLine: Bool) {
                    if isLine { result.lines |= 1 << UInt16(place + d) } else { result.blanks |= 1 << UInt16(place + d) }
                }
                add(0, arm != .absent)
                guard arm != .absent else { continue }
                add(4, arm == .straight)
                guard isWide else { continue }
                add(8, arm == .turnOneWay)
                add(12, arm == .turnOtherWay)
                // Na pérola preta o laço não passa reto, e na branca não vira.
                if board.pearl(at: cell.moved(directions[d])) == (arm == .straight ? .black : .white) { return nil }
            }
            return result.lines & missing == 0 ? result : nil
        }
        func passages(isWide: Bool) -> [Passage] {
            switch pearl {
            case .black:
                return (0..<4).compactMap { first in
                    var arms = Array(repeating: Arm.absent, count: 4)
                    arms[first] = .straight
                    arms[(first + 1) % 4] = .straight
                    return passage(arms, isWide: isWide)
                }
            case .white:
                let turns: [Arm] = isWide ? [.turnOneWay, .turnOtherWay] : [.turn]
                return (0..<2).flatMap { axis in
                    (turns + [.straight]).flatMap { a in
                        (turns + [.straight]).compactMap { b -> Passage? in
                            guard a != .straight || b != .straight else { return nil }
                            var arms = Array(repeating: Arm.absent, count: 4)
                            arms[axis] = a
                            arms[axis + 2] = b
                            return passage(arms, isWide: isWide)
                        }
                    }
                }
            }
        }
        return Surroundings(
            edges: edges, missing: missing, narrow: passages(isWide: false), wide: passages(isWide: true))
    }

    /// O que todas as passagens ainda possíveis têm em comum, ou `nil` se não sobra nenhuma.
    func commonPassage(at cell: Int, isWide: Bool, _ marks: [PearlEdge]) -> Passage? {
        guard let around = surroundings[cell] else { return Passage() }
        var known = Passage(lines: 0, blanks: around.missing)
        for (place, edge) in around.edges.enumerated() where edge >= 0 {
            switch marks[edge] {
            case .open: break
            case .line: known.lines |= 1 << UInt16(place)
            case .blank: known.blanks |= 1 << UInt16(place)
            }
        }
        var common = Passage(lines: .max, blanks: .max)
        var isPossible = false
        for option in isWide ? around.wide : around.narrow
        where option.lines & known.blanks == 0 && option.blanks & known.lines == 0 {
            common.lines &= option.lines
            common.blanks &= option.blanks
            isPossible = true
        }
        guard isPossible else { return nil }
        return Passage(lines: common.lines & ~known.lines, blanks: common.blanks & ~known.blanks)
    }

    func changes(_ passage: Passage, at cell: Int) -> [(edge: Int, isLine: Bool)] {
        guard passage.lines | passage.blanks != 0, let around = surroundings[cell] else { return [] }
        return around.edges.enumerated().compactMap { place, edge in
            passage.lines >> UInt16(place) & 1 == 1 ? (edge, true)
                : passage.blanks >> UInt16(place) & 1 == 1 ? (edge, false) : nil
        }
    }
}
