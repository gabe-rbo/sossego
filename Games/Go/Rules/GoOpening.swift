import SuiteCore

/// As primeiras jogadas nos tabuleiros de 13 e 19 linhas, que as partidas simuladas não sabem avaliar.
///
/// Primeiro os cantos vazios; depois, enquanto ninguém encostou em ninguém, o ponto da terceira ou quarta linha que
/// mais aumenta a região que as próprias pedras dominam.
enum GoOpening {
    static func move(_ state: GoState, _ random: inout SeededGenerator) -> GridPoint? {
        let board = state.board, side = board.side, me = state.turn
        let stones = board.size.points.filter { board.color(at: $0) != nil }
        guard side > 9, stones.count * 12 < side * side, !hasFight(state, stones) else { return nil }

        // Um canto sem ninguém por perto: a estrela ou o ponto ao lado dela.
        let reach = side == 19 ? 7 : 5
        var corners: [GridPoint] = []
        for (top, left) in [(true, true), (true, false), (false, true), (false, false)] {
            let isEmpty = !stones.contains {
                (top ? $0.row : side - 1 - $0.row) < reach && (left ? $0.column : side - 1 - $0.column) < reach
            }
            guard isEmpty else { continue }
            for (row, column) in [(3, 3), (3, 3), (2, 3), (3, 2)] {
                corners.append(GridPoint(top ? row : side - 1 - row, left ? column : side - 1 - column))
            }
        }
        if let corner = random.element(of: corners) { return corner }

        var best: [GridPoint] = [], bestGain = -Int.max
        for point in board.size.points where board.color(at: point) == nil {
            let lines = [point.row, point.column].map { min($0, side - 1 - $0) }.sorted()
            // Longe demais ou perto demais da borda, e colado em outra pedra, não é jogada de abertura.
            guard lines[0] == 2 || lines[0] == 3, lines[1] >= 2, !stones.contains(where: { distance($0, point) < 3 }),
                  state.canPlay(at: point) else { continue }
            let gain = regions(side, stones, board, adding: point, me)
            if gain > bestGain { (best, bestGain) = ([point], gain) } else if gain == bestGain { best.append(point) }
        }
        return random.element(of: best)
    }

    private static func distance(_ a: GridPoint, _ b: GridPoint) -> Int { abs(a.row - b.row) + abs(a.column - b.column) }

    /// Pedras de cores diferentes já se encostam, na lateral ou na quina, perto da última jogada; ou há um grupo em perigo.
    private static func hasFight(_ state: GoState, _ stones: [GridPoint]) -> Bool {
        let board = state.board
        guard let last = state.lastMove, let color = board.color(at: last) else { return false }
        return stones.contains {
            board.color(at: $0) != color && max(abs($0.row - last.row), abs($0.column - last.column)) <= 1
        } || stones.contains { distance($0, last) <= 6 && board.liberties(of: board.group(at: $0)) <= 2 }
    }

    /// Pontos mais perto das próprias pedras menos os mais perto das outras. Perto da borda cada ponto vale mais.
    private static func regions(
        _ side: Int, _ stones: [GridPoint], _ board: GoBoard, adding point: GridPoint, _ me: GoColor
    ) -> Int {
        var total = 0
        for row in 0..<side {
            for column in 0..<side {
                let here = GridPoint(row, column)
                var mine = distance(here, point), theirs = 99
                for stone in stones {
                    let away = distance(here, stone)
                    if board.color(at: stone) == me { mine = min(mine, away) } else { theirs = min(theirs, away) }
                }
                let line = min(min(row, side - 1 - row), min(column, side - 1 - column))
                let worth = line < 5 ? 3 : 1
                if mine < theirs, mine <= 6 { total += worth } else if theirs < mine, theirs <= 6 { total -= worth }
            }
        }
        return total
    }
}
