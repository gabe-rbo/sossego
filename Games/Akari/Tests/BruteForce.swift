import AkariRules
import SuiteCore

/// Referência independente do solucionador: lê o tabuleiro como texto, tem a sua própria noção de
/// linha de visão e enumera soluções. Cada conjunto de lâmpadas é uma máscara de bits (até 64 casas).
struct BruteForce {
    let rows: Int
    let columns: Int
    /// Índices das casas brancas em ordem de leitura.
    private(set) var white: [Int] = []
    /// Para cada casa branca, ela mesma e tudo o que ela vê.
    private var view: [UInt64]
    private var clues: [(around: UInt64, count: Int)] = []

    init(_ board: AkariBoard) {
        let text = board.rows.map(Array.init)
        rows = text.count
        columns = text[0].count
        precondition(rows * columns <= 64)
        view = Array(repeating: 0, count: rows * columns)
        for r in 0..<rows {
            for c in 0..<columns {
                let steps = [(0, 1), (1, 0), (0, -1), (-1, 0)]
                func symbol(_ r: Int, _ c: Int) -> Character? {
                    r >= 0 && r < text.count && c >= 0 && c < text[0].count ? text[r][c] : nil
                }
                if text[r][c] == "." {
                    var mask: UInt64 = 1 << (r * columns + c)
                    for (dr, dc) in steps {
                        var k = 1
                        while symbol(r + k * dr, c + k * dc) == "." {
                            mask |= 1 << ((r + k * dr) * columns + c + k * dc)
                            k += 1
                        }
                    }
                    white.append(r * columns + c)
                    view[r * columns + c] = mask
                } else if let count = Int(String(text[r][c])) {
                    var mask: UInt64 = 0
                    for (dr, dc) in steps where symbol(r + dr, c + dc) == "." {
                        mask |= 1 << ((r + dr) * columns + c + dc)
                    }
                    clues.append((mask, count))
                }
            }
        }
    }

    func isSolution(_ lamps: UInt64) -> Bool {
        for (around, count) in clues where (lamps & around).nonzeroBitCount != count { return false }
        for i in white {
            let seen = (lamps & view[i]).nonzeroBitCount
            if seen == 0 || (lamps >> i & 1 == 1 && seen > 1) { return false }
        }
        return true
    }

    /// Testa todos os subconjuntos de casas brancas. Só para tabuleiros minúsculos.
    func solutionsBySubsets() -> [UInt64] {
        (0..<UInt64(1) << UInt64(white.count)).compactMap { subset in
            var lamps: UInt64 = 0
            for (bit, i) in white.enumerated() where subset >> UInt64(bit) & 1 == 1 { lamps |= 1 << UInt64(i) }
            return isSolution(lamps) ? lamps : nil
        }
    }

    /// Decide as casas em ordem de leitura e abandona um ramo quando algo já decidido está errado.
    /// Para ao achar `limit` soluções.
    func solutions(limit: Int = .max) -> [UInt64] {
        var found: [UInt64] = []
        func visit(_ position: Int, _ lamps: UInt64) {
            guard found.count < limit else { return }
            // Tudo antes da próxima casa branca já está decidido.
            let decided: UInt64 = position == white.count ? .max : (1 << UInt64(white[position])) - 1
            for (around, count) in clues {
                let placed = (lamps & around).nonzeroBitCount
                if placed > count || placed + (around & ~decided).nonzeroBitCount < count { return }
            }
            for i in white where view[i] & ~decided == 0 && view[i] & lamps == 0 { return }
            guard position < white.count else {
                if isSolution(lamps) { found.append(lamps) }
                return
            }
            let i = white[position]
            if view[i] & lamps == 0 { visit(position + 1, lamps | 1 << UInt64(i)) }
            visit(position + 1, lamps)
        }
        visit(0, 0)
        return found
    }

    func mask(_ cells: [GridPoint]) -> UInt64 {
        cells.reduce(0) { $0 | 1 << UInt64($1.row * columns + $1.column) }
    }

    func cells(_ mask: UInt64) -> [GridPoint] {
        (0..<rows * columns).filter { mask >> UInt64($0) & 1 == 1 }.map { GridPoint($0 / columns, $0 % columns) }
    }
}

/// A solução única segundo o solucionador, ou `nil` se não houver exatamente uma.
func uniqueSolution(of board: AkariBoard) -> [GridPoint]? {
    if case .unique(let lamps) = AkariSolver.solutions(of: board) { lamps } else { nil }
}

/// Tabuleiros ao acaso, sem nenhuma preocupação de serem bons ou possíveis.
struct RandomBoards {
    var random: SeededGenerator

    init(seed: UInt64) { random = SeededGenerator(seed: seed) }

    /// Metade recebe pistas sorteadas, quase sempre impossíveis; a outra metade recebe pistas
    /// contadas de um preenchimento válido, logo tem ao menos uma solução.
    mutating func next(rows: ClosedRange<Int>, columns: ClosedRange<Int>, maxWhite: Int) -> AkariBoard {
        while true {
            let height = rows.lowerBound + random.int(below: rows.count)
            let width = columns.lowerBound + random.int(below: columns.count)
            let density = 10 + random.int(below: 45)
            var text = (0..<height).map { _ in (0..<width).map { _ in random.chance(density, in: 100) ? "#" : "." } }
            guard text.joined().count(where: { $0 == "." }) <= maxWhite else { continue }

            let blank = AkariBoard(rows: text.map { $0.joined() })!
            var lamps: Set<GridPoint> = []
            for p in random.shuffled(blank.size.points)
            where blank.isWhite(p) && lamps.isDisjoint(with: blank.cellsSeen(from: p)) { lamps.insert(p) }

            let truthful = random.chance(1, in: 2)
            let clueShare = random.int(below: 101)
            for p in blank.size.points where !blank.isWhite(p) && random.chance(clueShare, in: 100) {
                let around = blank.size.neighbors(of: p)
                let clue = truthful
                    ? around.count(where: lamps.contains)
                    : random.int(below: around.count(where: blank.isWhite) + 1)
                text[p.row][p.column] = String(clue)
            }
            return AkariBoard(rows: text.map { $0.joined() })!
        }
    }
}
