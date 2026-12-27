/// O juiz dos testes: cobertura exata (algoritmo X de Knuth), sem nada em comum com o solucionador.
/// Cada escolha "número d na casa i" cobre a casa e o par (região, número) de cada região dela.
struct ExactCover {
    private var columns: [Int: Set<Int>] = [:]
    private var rows: [Int: [Int]] = [:]
    let side: Int

    init(side: Int, diagonals: Bool) {
        self.side = side
        let boxRows = side == 9 ? 3 : 2, boxColumns = side / boxRows
        for i in 0..<side * side {
            let r = i / side, c = i % side
            for d in 0..<side {
                let box = r / boxRows * (side / boxColumns) + c / boxColumns
                var covered = [i, side * side + r * side + d, 2 * side * side + c * side + d,
                               3 * side * side + box * side + d]
                if diagonals {
                    if r == c { covered.append(4 * side * side + d) }
                    if r + c == side - 1 { covered.append(4 * side * side + side + d) }
                }
                rows[i * side + d] = covered
                for column in covered { columns[column, default: []].insert(i * side + d) }
            }
        }
    }

    /// Até `limit` soluções compatíveis com o enunciado, cada uma linha por linha.
    func solutions(of givens: [Int], limit: Int) -> [[Int]] {
        var columns = columns
        var values = givens
        for (i, d) in givens.enumerated() where d != 0 {
            let row = i * side + d - 1
            // Um número repetido já foi coberto por outro: não há solução.
            guard rows[row]!.allSatisfy({ columns[$0]?.contains(row) == true }) else { return [] }
            _ = cover(row, in: &columns)
        }
        var found: [[Int]] = []
        search(&columns, &values, &found, limit)
        return found
    }

    private func search(_ columns: inout [Int: Set<Int>], _ values: inout [Int], _ found: inout [[Int]], _ limit: Int) {
        guard found.count < limit else { return }
        guard let column = columns.min(by: { ($0.value.count, $0.key) < ($1.value.count, $1.key) }) else {
            found.append(values)
            return
        }
        for row in column.value.sorted() {
            let removed = cover(row, in: &columns)
            values[row / side] = row % side + 1
            search(&columns, &values, &found, limit)
            values[row / side] = 0
            uncover(removed, in: &columns)
        }
    }

    private func cover(_ row: Int, in columns: inout [Int: Set<Int>]) -> [(Int, Set<Int>)] {
        var removed: [(Int, Set<Int>)] = []
        for column in rows[row]! {
            guard let members = columns.removeValue(forKey: column) else { continue }
            removed.append((column, members))
            for other in members {
                for c in rows[other]! where c != column { columns[c]?.remove(other) }
            }
        }
        return removed
    }

    private func uncover(_ removed: [(Int, Set<Int>)], in columns: inout [Int: Set<Int>]) {
        for (column, members) in removed.reversed() {
            columns[column] = members
            for other in members {
                for c in rows[other]! where c != column { columns[c]?.insert(other) }
            }
        }
    }
}
