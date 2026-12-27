import CampoMinadoRules

/// O juiz dos testes. Não divide código com o solucionador: enumera todas as disposições de minas
/// compatíveis com os números e separa as casas que têm a mesma resposta em todas.
struct Judge {
    let rows: Int
    let columns: Int

    private func around(_ i: Int) -> [Int] {
        var result: [Int] = []
        for dr in -1...1 {
            for dc in -1...1 where (dr, dc) != (0, 0) {
                let r = i / columns + dr, c = i % columns + dc
                if r >= 0, r < rows, c >= 0, c < columns { result.append(r * columns + c) }
            }
        }
        return result
    }

    /// Força bruta: todas as disposições com `total` minas que batem com os números abertos.
    func layouts(numbers: [Int?], total: Int) -> [Set<Int>] {
        let closed = numbers.indices.filter { numbers[$0] == nil }
        precondition(closed.count <= 22, "só para campos minúsculos")
        var result: [Set<Int>] = []
        for mask in 0..<(1 << closed.count) where mask.nonzeroBitCount == total {
            let mines = Set(closed.enumerated().filter { mask >> $0.offset & 1 == 1 }.map(\.element))
            if numbers.indices.allSatisfy({ i in numbers[i].map { $0 == around(i).filter(mines.contains).count } ?? true }) {
                result.append(mines)
            }
        }
        return result
    }

    /// As casas fechadas que são seguras em todas as disposições possíveis. Enumera cada grupo de casas
    /// ligadas por números e junta os grupos pelo total de minas.
    func certainlySafe(numbers: [Int?], total: Int) -> [Int] {
        var rules: [(cells: [Int], count: Int)] = []
        for i in numbers.indices {
            guard let number = numbers[i] else { continue }
            let cells = around(i).filter { numbers[$0] == nil }
            if !cells.isEmpty { rules.append((cells, number)) }
        }
        var group: [Int: Int] = [:]
        func find(_ x: Int) -> Int {
            var x = x
            while let p = group[x], p != x { x = p }
            return x
        }
        for rule in rules {
            for cell in rule.cells {
                if group[cell] == nil { group[cell] = cell }
                group[find(cell)] = find(rule.cells[0])
            }
        }
        let frontier = group.keys.sorted()
        let components = Dictionary(grouping: frontier, by: find).values.sorted { $0[0] < $1[0] }
        let outside = numbers.indices.filter { numbers[$0] == nil && group[$0] == nil }

        // Para cada grupo e cada quantidade de minas, quais casas podem ter mina.
        var options: [[Int: Set<Int>]] = []
        for cells in components {
            let cells = order(cells, rules.map(\.cells))
            let local = rules.filter { cells.contains($0.cells[0]) }
            let ruleIndex = cells.map { cell in local.indices.filter { local[$0].cells.contains(cell) } }
            var placed = local.map { _ in 0 }, open = local.map { $0.cells.count }
            var chosen: [Int] = []
            var found: [Int: Set<Int>] = [:]
            func visit(_ k: Int) {
                if k == cells.count {
                    found[chosen.count, default: []].formUnion(chosen)
                    return
                }
                for isMine in [false, true] {
                    var ok = true
                    for r in ruleIndex[k] {
                        open[r] -= 1
                        if isMine { placed[r] += 1 }
                        if placed[r] > local[r].count || placed[r] + open[r] < local[r].count { ok = false }
                    }
                    if ok {
                        if isMine { chosen.append(cells[k]) }
                        visit(k + 1)
                        if isMine { chosen.removeLast() }
                    }
                    for r in ruleIndex[k] {
                        open[r] += 1
                        if isMine { placed[r] -= 1 }
                    }
                }
            }
            visit(0)
            options.append(found)
        }

        func sums(_ parts: [[Int: Set<Int>]]) -> Set<Int> {
            parts.reduce([0]) { partial, part in Set(partial.flatMap { a in part.keys.map { a + $0 } }) }
        }
        /// Se `s` minas na fronteira deixam uma quantidade possível para as casas de fora.
        func fits(_ s: Int) -> Bool { total - s >= 0 && total - s <= outside.count }

        var safe: [Int] = []
        for (k, cells) in components.enumerated() {
            let others = sums(Array(options[..<k]) + Array(options[(k + 1)...]))
            var canBeMine: Set<Int> = []
            for (count, mines) in options[k] where others.contains(where: { fits($0 + count) }) {
                canBeMine.formUnion(mines)
            }
            safe += cells.filter { !canBeMine.contains($0) }
        }
        if !outside.isEmpty, sums(options).filter(fits).allSatisfy({ total - $0 == 0 }) { safe += outside }
        return safe.sorted()
    }

    /// Casas em ordem de vizinhança, para a poda cortar cedo.
    private func order(_ cells: [Int], _ rules: [[Int]]) -> [Int] {
        var result = [cells[0]], seen: Set<Int> = [cells[0]]
        var next = 0
        while next < result.count {
            for rule in rules where rule.contains(result[next]) {
                for cell in rule where seen.insert(cell).inserted { result.append(cell) }
            }
            next += 1
        }
        return result
    }
}
