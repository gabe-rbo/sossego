/// Solucionador de FreeCell: busca pelo melhor primeiro, com memória das posições já vistas.
///
/// Cartas são números de 0 a 51, `naipe * 13 + valor - 1`, com os naipes na ordem de `Suit`: paus,
/// ouros, copas e espadas. Pilhas são números também: 0 a 7 são as colunas, 8 a 11 as células livres e
/// 12 a 15 as fundações.
///
/// A resposta é uma lista de movimentos ou `nil`, que significa apenas "não provado": pode não haver
/// solução ou o limite de posições pode ter acabado. Quem usa confere a lista refazendo-a pelas regras.
struct FreeCellSolver {
    struct Step: Equatable {
        var from: UInt8
        var to: UInt8
        var count: UInt8
    }

    static let columnCount = 8
    static let firstCell = 8
    static let firstFoundation = 12
    static let noCard: UInt8 = 255

    /// Uma coluna nunca passa de 6 cartas fechadas sob uma sequência de rei a ás.
    private static let stride = 24
    /// 8 tamanhos, 52 cartas, 4 células e 4 fundações.
    private static let recordSize = 68

    private var cards = [UInt8](repeating: 0, count: columnCount * stride)
    private var length = [Int](repeating: 0, count: columnCount)
    private var cell = [UInt8](repeating: noCard, count: 4)
    private var found = [Int](repeating: 0, count: 4)
    private let cellCount: Int

    private init(columns: [[UInt8]], cells: [UInt8], cellCount: Int, foundations: [Int]) {
        self.cellCount = cellCount
        for (index, column) in columns.enumerated() {
            length[index] = column.count
            for (position, card) in column.enumerated() { cards[index * Self.stride + position] = card }
        }
        for (index, card) in cells.prefix(cellCount).enumerated() { cell[index] = card }
        found = foundations
    }

    /// - Parameters:
    ///   - columns: cada coluna de baixo para cima.
    ///   - cells: uma posição por célula livre, com `noCard` nas vazias.
    ///   - foundations: quantas cartas há em cada fundação.
    ///   - maxStates: limite de posições guardadas. É o único limite, para a resposta não depender do relógio.
    static func solve(
        columns: [[UInt8]], cells: [UInt8], cellCount: Int, foundations: [Int], maxStates: Int
    ) -> [Step]? {
        var solver = FreeCellSolver(columns: columns, cells: cells, cellCount: cellCount, foundations: foundations)
        return solver.search(maxStates: maxStates)
    }

    // MARK: Busca

    private mutating func search(maxStates: Int) -> [Step]? {
        let start = self
        autoPlay()
        if isSolved { return path(from: start, steps: []) }

        var arena: [UInt8] = []
        var parents: [Int32] = []
        var steps: [Step] = []
        var seen: Set<UInt64> = [fingerprint()]
        var queue = BucketQueue()
        var moves: [Step] = []

        store(in: &arena)
        parents.append(-1)
        steps.append(Step(from: 0, to: 0, count: 0))
        queue.push(0, priority: priority(depth: 0))
        var depths: [UInt16] = [0]
        var expanded = 0

        while let index = queue.pop() {
            expanded += 1
            if expanded & 255 == 0, Task.isCancelled { return nil }
            load(from: arena, at: Int(index))
            moves.removeAll(keepingCapacity: true)
            appendMoves(to: &moves)
            let depth = depths[Int(index)] + 1
            for (number, move) in moves.enumerated() {
                if number > 0 { load(from: arena, at: Int(index)) }
                apply(move)
                autoPlay()
                if isSolved {
                    var chain = [move]
                    var node = Int(index)
                    while parents[node] >= 0 {
                        chain.append(steps[node])
                        node = Int(parents[node])
                    }
                    return path(from: start, steps: chain.reversed())
                }
                guard seen.insert(fingerprint()).inserted else { continue }
                guard parents.count < maxStates else { return nil }
                queue.push(Int32(parents.count), priority: priority(depth: Int(depth)))
                store(in: &arena)
                parents.append(index)
                steps.append(move)
                depths.append(depth)
            }
        }
        return nil
    }

    /// A solução completa, com os movimentos automáticos entre as escolhas.
    private func path(from start: FreeCellSolver, steps: [Step]) -> [Step] {
        var board = start
        var result: [Step] = []
        board.autoPlay { result.append($0) }
        for step in steps {
            board.apply(step)
            result.append(step)
            board.autoPlay { result.append($0) }
        }
        return result
    }

    private func store(in arena: inout [UInt8]) {
        for column in 0..<Self.columnCount { arena.append(UInt8(length[column])) }
        var written = 0
        for column in 0..<Self.columnCount {
            let base = column * Self.stride
            for position in 0..<length[column] { arena.append(cards[base + position]) }
            written += length[column]
        }
        for _ in written..<52 { arena.append(0) }
        arena.append(contentsOf: cell)
        for suit in 0..<4 { arena.append(UInt8(found[suit])) }
    }

    private mutating func load(from arena: [UInt8], at index: Int) {
        var offset = index * Self.recordSize
        for column in 0..<Self.columnCount {
            length[column] = Int(arena[offset])
            offset += 1
        }
        let end = offset + 52
        for column in 0..<Self.columnCount {
            let base = column * Self.stride
            for position in 0..<length[column] {
                cards[base + position] = arena[offset]
                offset += 1
            }
        }
        offset = end
        for index in 0..<4 { cell[index] = arena[offset + index] }
        for suit in 0..<4 { found[suit] = Int(arena[offset + 4 + suit]) }
    }

    // MARK: Posição

    private var isSolved: Bool { found[0] + found[1] + found[2] + found[3] == 52 }

    private static func rank(_ card: UInt8) -> Int { Int(card % 13) }
    private static func suit(_ card: UInt8) -> Int { Int(card / 13) }
    private static func isRed(_ card: UInt8) -> Bool { card >= 13 && card < 39 }

    private static func stacks(_ card: UInt8, on top: UInt8) -> Bool {
        rank(card) + 1 == rank(top) && isRed(card) != isRed(top)
    }

    private func card(_ column: Int, _ position: Int) -> UInt8 { cards[column * Self.stride + position] }
    private func top(_ column: Int) -> UInt8 { card(column, length[column] - 1) }

    private mutating func apply(_ step: Step) {
        let from = Int(step.from), to = Int(step.to), count = Int(step.count)
        if from < Self.firstCell {
            length[from] -= count
            let source = from * Self.stride + length[from]
            if to < Self.firstCell {
                let target = to * Self.stride + length[to]
                for offset in 0..<count { cards[target + offset] = cards[source + offset] }
                length[to] += count
            } else {
                place(cards[source], to)
            }
        } else {
            let moved = cell[from - Self.firstCell]
            cell[from - Self.firstCell] = Self.noCard
            if to < Self.firstCell {
                cards[to * Self.stride + length[to]] = moved
                length[to] += 1
            } else {
                place(moved, to)
            }
        }
    }

    private mutating func place(_ card: UInt8, _ pile: Int) {
        if pile < Self.firstFoundation {
            cell[pile - Self.firstCell] = card
        } else {
            found[pile - Self.firstFoundation] += 1
        }
    }

    /// Verdadeiro se a carta pode subir e nenhuma outra ainda vai precisar dela como apoio.
    private func isSafe(_ card: UInt8) -> Bool {
        let rank = Self.rank(card), suit = Self.suit(card)
        guard found[suit] == rank else { return false }
        if rank <= 1 { return true }
        return Self.isRed(card) ? found[0] >= rank && found[3] >= rank : found[1] >= rank && found[2] >= rank
    }

    private mutating func autoPlay(_ record: (Step) -> Void = { _ in }) {
        var moved = true
        while moved {
            moved = false
            for column in 0..<Self.columnCount where length[column] > 0 {
                let card = top(column)
                guard isSafe(card) else { continue }
                let step = Step(from: UInt8(column), to: UInt8(Self.firstFoundation + Self.suit(card)), count: 1)
                apply(step)
                record(step)
                moved = true
            }
            for index in 0..<cellCount where cell[index] != Self.noCard {
                let card = cell[index]
                guard isSafe(card) else { continue }
                let step = Step(
                    from: UInt8(Self.firstCell + index), to: UInt8(Self.firstFoundation + Self.suit(card)), count: 1)
                apply(step)
                record(step)
                moved = true
            }
        }
    }

    // MARK: Movimentos

    private func appendMoves(to moves: inout [Step]) {
        var freeCell = -1, freeCells = 0, emptyColumn = -1, emptyColumns = 0
        for index in (0..<cellCount).reversed() where cell[index] == Self.noCard {
            freeCell = index
            freeCells += 1
        }
        for column in (0..<Self.columnCount).reversed() where length[column] == 0 {
            emptyColumn = column
            emptyColumns += 1
        }
        func add(_ from: Int, _ to: Int, _ count: Int) {
            moves.append(Step(from: UInt8(from), to: UInt8(to), count: UInt8(count)))
        }

        for source in 0..<Self.columnCount where length[source] > 0 {
            let size = length[source]
            let last = top(source)
            if found[Self.suit(last)] == Self.rank(last) { add(source, Self.firstFoundation + Self.suit(last), 1) }
            var run = 1
            while run < size, Self.stacks(card(source, size - run), on: card(source, size - run - 1)) { run += 1 }

            for target in 0..<Self.columnCount where target != source && length[target] > 0 {
                let support = top(target)
                let count = Self.rank(support) - Self.rank(last)
                guard count >= 1, count <= run, count <= (freeCells + 1) << emptyColumns,
                      Self.stacks(card(source, size - count), on: support) else { continue }
                add(source, target, count)
            }
            // Todas as colunas vazias são iguais: basta a primeira. Mover a coluna inteira não muda nada.
            if emptyColumn >= 0 {
                let longest = min(run, (freeCells + 1) << (emptyColumns - 1), size - 1)
                if longest >= 1 {
                    for count in 1...longest { add(source, emptyColumn, count) }
                }
            }
            if freeCell >= 0 { add(source, Self.firstCell + freeCell, 1) }
        }

        for index in 0..<cellCount where cell[index] != Self.noCard {
            let held = cell[index], source = Self.firstCell + index
            if found[Self.suit(held)] == Self.rank(held) { add(source, Self.firstFoundation + Self.suit(held), 1) }
            for target in 0..<Self.columnCount where length[target] > 0 && Self.stacks(held, on: top(target)) {
                add(source, target, 1)
            }
            if emptyColumn >= 0 { add(source, emptyColumn, 1) }
        }
    }

    // MARK: Avaliação

    /// Igual para posições que só diferem na ordem das colunas ou das células.
    private func fingerprint() -> UInt64 {
        func mix(_ value: UInt64) -> UInt64 {
            var z = value &+ 0x9E37_79B9_7F4A_7C15
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        var total: UInt64 = 0
        for column in 0..<Self.columnCount {
            var hash: UInt64 = 0xCBF2_9CE4_8422_2325
            let base = column * Self.stride
            for position in 0..<length[column] {
                hash = (hash ^ UInt64(cards[base + position])) &* 0x0000_0100_0000_01B3
            }
            total &+= mix(hash)
        }
        for index in 0..<cellCount where cell[index] != Self.noCard { total &+= mix(UInt64(cell[index]) &+ 0x1000) }
        return total
    }

    /// Quanto menor, mais promissora a posição.
    private func priority(depth: Int) -> Int {
        var estimate = (52 - found[0] - found[1] - found[2] - found[3]) * 8
        for column in 0..<Self.columnCount {
            let size = length[column]
            if size == 0 {
                estimate -= 12
                continue
            }
            let base = column * Self.stride
            var lowest = 13
            for position in 0..<size {
                let current = cards[base + position]
                if position > 0, !Self.stacks(current, on: cards[base + position - 1]) { estimate += 5 }
                // A próxima carta de uma fundação, soterrada.
                if found[Self.suit(current)] == Self.rank(current) { estimate += (size - 1 - position) * 4 }
                // Uma carta baixa embaixo de cartas maiores terá de esperar por elas.
                if Self.rank(current) > lowest { estimate += 2 }
                lowest = min(lowest, Self.rank(current))
            }
        }
        for index in 0..<cellCount where cell[index] != Self.noCard { estimate += 7 }
        return max(0, estimate + depth)
    }
}

/// Fila de prioridades inteiras e pequenas. Entre empates, sai o último que entrou.
private struct BucketQueue {
    private var buckets = [[Int32]](repeating: [], count: 2048)
    private var lowest = 2048

    mutating func push(_ item: Int32, priority: Int) {
        let slot = min(priority, buckets.count - 1)
        buckets[slot].append(item)
        lowest = min(lowest, slot)
    }

    mutating func pop() -> Int32? {
        while lowest < buckets.count {
            if let item = buckets[lowest].popLast() { return item }
            lowest += 1
        }
        return nil
    }
}
