/// As técnicas de dedução, da mais simples para a mais difícil. A ordem é a ordem de tentativa.
public enum SudokuTechnique: Int, CaseIterable, Comparable, Sendable {
    case hiddenSingleInBox
    case nakedSingle
    case hiddenSingle
    case lockedCandidate
    case nakedPair
    case hiddenPair
    case nakedTriple
    case hiddenTriple
    case xWing
    case xyWing
    case swordfish

    public var difficulty: SudokuDifficulty {
        self <= .hiddenSingle ? .easy : self <= .hiddenTriple ? .medium : .hard
    }

    /// As técnicas que escrevem um número; as outras só riscam candidatos.
    public var isPlacement: Bool { self <= .hiddenSingle }

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// Um passo do raciocínio: escrever um número ou riscar candidatos.
public struct SudokuStep: Equatable, Sendable {
    public struct Elimination: Equatable, Sendable {
        public let cell: Int
        public let digits: UInt16
    }

    public let technique: SudokuTechnique
    /// A casa e o número, nas técnicas que escrevem.
    public var placement: (cell: Int, digit: Int)? { cell.map { ($0, digit) } }
    let cell: Int?
    let digit: Int
    public let eliminations: [Elimination]
    /// As casas que formam o padrão.
    public let pattern: [Int]
    /// Os números do padrão.
    public let digits: UInt16
    /// Índices em `SudokuGrid.houses` das regiões que o padrão usa.
    public let houses: [Int]

    init(
        _ technique: SudokuTechnique, place cell: Int? = nil, digit: Int = 0,
        eliminations: [Elimination] = [], pattern: [Int], digits: UInt16, houses: [Int] = []
    ) {
        self.technique = technique
        self.cell = cell
        self.digit = digit
        self.eliminations = eliminations
        self.pattern = pattern
        self.digits = digits
        self.houses = houses
    }
}

/// Os candidatos de cada casa durante o raciocínio.
public struct SudokuCandidates: Sendable {
    public let grid: SudokuGrid
    /// O número já escrito, ou 0.
    public private(set) var values: [Int]
    /// Vazio nas casas já escritas.
    public private(set) var masks: [UInt16]

    public init(grid: SudokuGrid, values: [Int]) {
        self.grid = grid
        self.values = values
        masks = (0..<grid.cellCount).map { i in
            guard values[i] == 0 else { return 0 }
            return grid.peers[i].reduce(into: grid.allDigits) { mask, p in
                if values[p] != 0 { mask &= ~UInt16.digit(values[p]) }
            }
        }
    }

    public var isSolved: Bool { !values.contains(0) }
    public var openCount: Int { values.count { $0 == 0 } }
    /// Uma casa sem candidato mostra que algum número está errado.
    public var isBroken: Bool { values.indices.contains { values[$0] == 0 && masks[$0] == 0 } }

    /// Se o padrão do passo ainda vale sobre estes candidatos, exatamente como foi descrito.
    public func supports(_ step: SudokuStep) -> Bool {
        let cells = step.pattern
        func places(_ digits: UInt16, _ house: Int) -> Set<Int> {
            Set(grid.houses[house].cells.filter { masks[$0] & digits != 0 })
        }
        if let (cell, digit) = step.placement {
            let bit = UInt16.digit(digit)
            return step.technique == .nakedSingle ? masks[cell] == bit : places(bit, step.houses[0]) == [cell]
        }
        switch step.technique {
        case .lockedCandidate:
            return places(step.digits, step.houses[0]) == Set(cells)
        case .nakedPair, .nakedTriple:
            return cells.allSatisfy { masks[$0] != 0 } && cells.reduce(0) { $0 | masks[$1] } == step.digits
        case .hiddenPair, .hiddenTriple:
            return step.digits.digits.allSatisfy { d in
                let found = places(.digit(d), step.houses[0])
                return !found.isEmpty && found.isSubset(of: cells)
            }
        case .xWing, .swordfish:
            let size = step.technique == .xWing ? 2 : 3
            let found = step.houses.prefix(size).reduce(into: Set<Int>()) { $0.formUnion(places(step.digits, $1)) }
            return found == Set(cells)
        case .xyWing:
            let pivot = masks[cells[0]], a = masks[cells[1]], b = masks[cells[2]], z = step.digits
            return pivot.nonzeroBitCount == 2 && pivot & z == 0 && a.nonzeroBitCount == 2
                && b.nonzeroBitCount == 2 && a & z != 0 && b & z != 0 && a != b && (a | b) == pivot | z
        case .hiddenSingleInBox, .nakedSingle, .hiddenSingle:
            return false
        }
    }

    public mutating func apply(_ step: SudokuStep) {
        if let (i, d) = step.placement {
            values[i] = d
            masks[i] = 0
            for p in grid.peers[i] { masks[p] &= ~UInt16.digit(d) }
        }
        for e in step.eliminations { masks[e.cell] &= ~e.digits }
    }

    /// Aplica passos até resolver ou travar, com técnicas até o nível dado.
    public mutating func solve(upTo level: SudokuDifficulty) {
        while !isSolved, !isBroken, let step = nextStep(upTo: level) { apply(step) }
    }

    /// O passo mais simples disponível, ou `nil` se as técnicas até o nível não bastam.
    public func nextStep(upTo level: SudokuDifficulty) -> SudokuStep? {
        for technique in SudokuTechnique.allCases where technique.difficulty <= level {
            if let step = step(technique) { return step }
        }
        return nil
    }

    private func step(_ technique: SudokuTechnique) -> SudokuStep? {
        switch technique {
        case .hiddenSingleInBox: hiddenSingle(technique) { if case .box = $0 { true } else { false } }
        case .nakedSingle: nakedSingle()
        case .hiddenSingle: hiddenSingle(technique) { if case .box = $0 { false } else { true } }
        case .lockedCandidate: lockedCandidate()
        case .nakedPair: nakedSubset(technique, size: 2)
        case .hiddenPair: hiddenSubset(technique, size: 2)
        case .nakedTriple: nakedSubset(technique, size: 3)
        case .hiddenTriple: hiddenSubset(technique, size: 3)
        case .xWing: fish(technique, size: 2)
        case .xyWing: xyWing()
        case .swordfish: fish(technique, size: 3)
        }
    }

    private func positions(of digit: Int, in cells: [Int]) -> [Int] {
        let bit = UInt16.digit(digit)
        return cells.filter { masks[$0] & bit != 0 }
    }

    private func nakedSingle() -> SudokuStep? {
        for i in masks.indices where masks[i].nonzeroBitCount == 1 {
            let d = masks[i].trailingZeroBitCount + 1
            return SudokuStep(.nakedSingle, place: i, digit: d, pattern: [i], digits: masks[i])
        }
        return nil
    }

    private func hiddenSingle(_ technique: SudokuTechnique, _ wanted: (SudokuHouse.Kind) -> Bool) -> SudokuStep? {
        for (h, house) in grid.houses.enumerated() where wanted(house.kind) {
            var once: UInt16 = 0, twice: UInt16 = 0
            for i in house.cells {
                twice |= once & masks[i]
                once |= masks[i]
            }
            let single = once & ~twice
            guard single != 0 else { continue }
            let d = single.trailingZeroBitCount + 1
            let i = positions(of: d, in: house.cells)[0]
            return SudokuStep(technique, place: i, digit: d, pattern: [i], digits: .digit(d), houses: [h])
        }
        return nil
    }

    /// Se, em uma região, um número só cabe nas casas que ela divide com outra, ele sai do resto da outra.
    private func lockedCandidate() -> SudokuStep? {
        for (a, house) in grid.houses.enumerated() {
            for d in 1...grid.side {
                let cells = positions(of: d, in: house.cells)
                guard cells.count >= 2 else { continue }
                for b in grid.housesOfCell[cells[0]] where b != a {
                    let other = grid.houses[b].cells
                    guard cells.allSatisfy(other.contains) else { continue }
                    let targets = positions(of: d, in: other).filter { !house.cells.contains($0) }
                    if !targets.isEmpty {
                        return SudokuStep(
                            .lockedCandidate, eliminations: targets.map { .init(cell: $0, digits: .digit(d)) },
                            pattern: cells, digits: .digit(d), houses: [a, b])
                    }
                }
            }
        }
        return nil
    }

    /// `size` casas que, juntas, só aceitam `size` números: eles saem do resto da região.
    private func nakedSubset(_ technique: SudokuTechnique, size: Int) -> SudokuStep? {
        for (h, house) in grid.houses.enumerated() {
            let open = house.cells.filter { (2...size).contains(masks[$0].nonzeroBitCount) }
            for cells in combinations(open, size) {
                let union = cells.reduce(UInt16(0)) { $0 | masks[$1] }
                guard union.nonzeroBitCount == size else { continue }
                let eliminations = house.cells.filter { !cells.contains($0) && masks[$0] & union != 0 }
                    .map { SudokuStep.Elimination(cell: $0, digits: masks[$0] & union) }
                if !eliminations.isEmpty {
                    return SudokuStep(technique, eliminations: eliminations, pattern: cells, digits: union, houses: [h])
                }
            }
        }
        return nil
    }

    /// `size` números que, em uma região, só cabem em `size` casas: os outros saem dessas casas.
    private func hiddenSubset(_ technique: SudokuTechnique, size: Int) -> SudokuStep? {
        for (h, house) in grid.houses.enumerated() {
            let places = (1...grid.side).map { positions(of: $0, in: house.cells) }
            let wanted = (1...grid.side).filter { (2...size).contains(places[$0 - 1].count) }
            for digits in combinations(wanted, size) {
                let cells = house.cells.filter { i in digits.contains { places[$0 - 1].contains(i) } }
                guard cells.count == size else { continue }
                let union = digits.reduce(UInt16(0)) { $0 | .digit($1) }
                let eliminations = cells.filter { masks[$0] & ~union != 0 }
                    .map { SudokuStep.Elimination(cell: $0, digits: masks[$0] & ~union) }
                if !eliminations.isEmpty {
                    return SudokuStep(technique, eliminations: eliminations, pattern: cells, digits: union, houses: [h])
                }
            }
        }
        return nil
    }

    /// X-Wing (`size` 2) e Swordfish (`size` 3): em `size` linhas o número só usa `size` colunas, então ele
    /// sai do resto dessas colunas. Vale também trocando linhas e colunas.
    private func fish(_ technique: SudokuTechnique, size: Int) -> SudokuStep? {
        let n = grid.side
        for d in 1...n {
            let bit = UInt16.digit(d)
            for byRows in [true, false] {
                func cell(_ line: Int, _ cross: Int) -> Int { byRows ? line * n + cross : cross * n + line }
                let crosses = (0..<n).map { line in (0..<n).filter { masks[cell(line, $0)] & bit != 0 } }
                let lines = (0..<n).filter { (2...size).contains(crosses[$0].count) }
                for base in combinations(lines, size) {
                    let covered = (0..<n).filter { cross in base.contains { crosses[$0].contains(cross) } }
                    guard covered.count == size else { continue }
                    var targets: [SudokuStep.Elimination] = []
                    for line in 0..<n where !base.contains(line) {
                        for cross in covered where masks[cell(line, cross)] & bit != 0 {
                            targets.append(.init(cell: cell(line, cross), digits: bit))
                        }
                    }
                    if !targets.isEmpty {
                        let pattern = base.flatMap { line in crosses[line].map { cell(line, $0) } }
                        // As linhas ocupam os índices 0..<n de `houses` e as colunas, n..<2n.
                        let houses = base.map { byRows ? $0 : n + $0 } + covered.map { byRows ? n + $0 : $0 }
                        return SudokuStep(technique, eliminations: targets, pattern: pattern, digits: bit, houses: houses)
                    }
                }
            }
        }
        return nil
    }

    /// Uma casa {x, y} vê duas casas {x, z} e {y, z}: uma das duas será z, e o z sai de quem vê ambas.
    private func xyWing() -> SudokuStep? {
        for pivot in masks.indices where masks[pivot].nonzeroBitCount == 2 {
            let wings = grid.peers[pivot].filter { masks[$0].nonzeroBitCount == 2 && masks[$0] != masks[pivot] }
            for (a, b) in pairs(wings) {
                let xy = masks[pivot], xz = masks[a], yz = masks[b]
                let z = xz & yz
                guard z.nonzeroBitCount == 1, z & xy == 0,
                      (xz & xy).nonzeroBitCount == 1, (yz & xy).nonzeroBitCount == 1, xz & xy != yz & xy
                else { continue }
                let targets = grid.peers[a].filter { $0 != pivot && $0 != b && grid.peers[b].contains($0) && masks[$0] & z != 0 }
                if !targets.isEmpty {
                    return SudokuStep(
                        .xyWing, eliminations: targets.map { .init(cell: $0, digits: z) },
                        pattern: [pivot, a, b], digits: z)
                }
            }
        }
        return nil
    }

    private func pairs(_ items: [Int]) -> [(Int, Int)] {
        items.indices.flatMap { i in items.indices.dropFirst(i + 1).map { (items[i], items[$0]) } }
    }
}

/// Todas as combinações de `k` itens, na ordem em que aparecem.
func combinations(_ items: [Int], _ k: Int) -> [[Int]] {
    guard k <= items.count else { return [] }
    var result: [[Int]] = []
    var current: [Int] = []
    func extend(from start: Int) {
        if current.count == k {
            result.append(current)
            return
        }
        for i in start..<items.count - (k - current.count - 1) {
            current.append(items[i])
            extend(from: i + 1)
            current.removeLast()
        }
    }
    extend(from: 0)
    return result
}

// MARK: Busca

/// Conta soluções por tentativa e erro. É ela que prova a unicidade; as técnicas não entram.
public enum SudokuSearch {
    public enum Solutions: Equatable, Sendable {
        case impossible
        case unique([Int])
        case multiple
        /// O limite de nós acabou antes da prova.
        case unproven
    }

    public static func solutions(grid: SudokuGrid, values: [Int], nodeBudget: Int = 200_000) -> Solutions {
        var found: [[Int]] = []
        var budget = nodeBudget
        // Um enunciado com números repetidos não tem solução.
        for i in values.indices where values[i] != 0 && grid.peers[i].contains(where: { values[$0] == values[i] }) {
            return .impossible
        }
        let complete = visit(SudokuCandidates(grid: grid, values: values), limit: 2, budget: &budget, found: &found)
        if found.count >= 2 { return .multiple }
        if !complete { return .unproven }
        return found.first.map(Solutions.unique) ?? .impossible
    }

    /// Quantas soluções há, até o limite. Para os testes.
    public static func count(grid: SudokuGrid, values: [Int], limit: Int) -> Int {
        var found: [[Int]] = []
        var budget = Int.max
        _ = visit(SudokuCandidates(grid: grid, values: values), limit: limit, budget: &budget, found: &found)
        return found.count
    }

    /// Devolve `false` se o orçamento acabou.
    private static func visit(
        _ state: SudokuCandidates, limit: Int, budget: inout Int, found: inout [[Int]]
    ) -> Bool {
        guard budget > 0 else { return false }
        budget -= 1
        var state = state
        // Propaga as casas com um só número antes de arriscar.
        while !state.isBroken, let step = state.nextStep(upTo: .easy) { state.apply(step) }
        if state.isBroken { return true }
        var best = -1
        for i in state.masks.indices where state.values[i] == 0 {
            if best < 0 || state.masks[i].nonzeroBitCount < state.masks[best].nonzeroBitCount { best = i }
        }
        if best < 0 {
            found.append(state.values)
            return true
        }
        for d in state.masks[best].digits {
            var next = state
            next.apply(SudokuStep(.nakedSingle, place: best, digit: d, pattern: [best], digits: .digit(d)))
            if !visit(next, limit: limit, budget: &budget, found: &found) { return false }
            if found.count >= limit { return true }
        }
        return true
    }
}
