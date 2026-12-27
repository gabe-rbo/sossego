/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum LatinTechnique: CaseIterable, Sendable {
    /// Só um número cabe na casa.
    case lastNumber
    /// Em uma linha ou coluna, o número só cabe em uma casa.
    case onlyPlace
    /// Uma pista, sozinha, decide a casa.
    case clueForces
    /// Uma pista descarta números de algumas casas.
    case clueNarrows
    /// Tantas casas quantos números: as outras casas da linha não podem tê-los.
    case sharedNumbers
    /// Supor um número leva a um absurdo.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: LatinDifficulty {
        switch self {
        case .lastNumber, .onlyPlace, .clueForces: .easy
        case .clueNarrows, .sharedNumbers: .medium
        case .refuted: .hard
        }
    }
}

/// Uma exigência que ficou impossível.
public enum LatinBreak: Equatable, Sendable {
    /// Nenhum número cabe na casa.
    case cell(Int)
    /// O número não tem lugar na linha. Linhas e depois colunas, como em `LatinPuzzle.lines`.
    case line(Int, digit: Int)
    /// Nenhuma arrumação cumpre a pista.
    case clue(Int)
}

/// Uma conclusão justificada: um número escrito ou alguns descartados.
public struct LatinStep: Equatable, Sendable {
    public struct Change: Equatable, Sendable {
        public let cell: Int
        /// O que a casa ainda pode ter.
        public let digits: DigitSet
    }

    public let technique: LatinTechnique
    public let changes: [Change]
    /// A linha ou coluna que justifica, como em `LatinPuzzle.lines`.
    public var line: Int?
    /// A pista que justifica.
    public var clue: Int?
    /// As casas que dividem os números em `sharedNumbers`.
    public var holders: [Int] = []
    /// O que a suposição quebraria, e o número suposto.
    public var absurdity: LatinBreak?
    public var supposed: Int?

    /// O número escrito, nas técnicas que decidem uma casa.
    public var placement: (cell: Int, digit: Int)? {
        switch technique {
        case .lastNumber, .onlyPlace, .clueForces: changes[0].digits.single.map { (changes[0].cell, $0) }
        case .clueNarrows, .sharedNumbers, .refuted: nil
        }
    }
}

/// O que se sabe em um momento do raciocínio: os números escritos e o que cada casa vazia ainda pode ter.
struct LatinPosition: Sendable {
    /// O que não muda durante o raciocínio.
    final class Structure: Sendable {
        let puzzle: LatinPuzzle
        let lines: [[Int]]
        let peers: [[Int]]
        /// Um bit por pista que inclui a casa.
        let cluesByCell: [UInt128]

        init(_ puzzle: LatinPuzzle) {
            self.puzzle = puzzle
            lines = LatinPuzzle.lines(side: puzzle.side)
            peers = puzzle.givens.indices.map { LatinPuzzle.peers(of: $0, side: puzzle.side) }
            precondition(puzzle.clues.count < UInt128.bitWidth)
            var byCell = puzzle.givens.map { _ in UInt128(0) }
            for (index, clue) in puzzle.clues.enumerated() {
                for cell in clue.cells { byCell[cell] |= 1 << UInt128(index) }
            }
            cluesByCell = byCell
        }
    }

    let structure: Structure
    private(set) var candidates: [DigitSet]
    /// 0 nas casas vazias.
    private(set) var values: [Int]
    private(set) var emptyCount: Int
    private(set) var broken: LatinBreak?
    /// Números escritos por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0
    /// Um bit por pista com alguma casa que mudou desde a última conferência em `propagate`.
    private var touchedClues: UInt128 = 0
    /// O mesmo para a última vez em que a pista entrou em `deduceAll`.
    private var unreadClues: UInt128 = 0

    init(_ structure: Structure) {
        self.structure = structure
        let puzzle = structure.puzzle
        candidates = Array(repeating: .all(puzzle.side), count: puzzle.givens.count)
        values = Array(repeating: 0, count: puzzle.givens.count)
        emptyCount = values.count
        touchedClues = 1 << UInt128(puzzle.clues.count) - 1
        unreadClues = touchedClues
        for (cell, digit) in puzzle.givens.enumerated() where digit != 0 { place(digit, at: cell) }
    }

    var isComplete: Bool { emptyCount == 0 }
    private var side: Int { structure.puzzle.side }

    // MARK: Fatos

    mutating func restrict(_ cell: Int, to digits: DigitSet) {
        let rest = candidates[cell].intersection(digits)
        guard rest != candidates[cell] else { return }
        candidates[cell] = rest
        if rest.isEmpty, broken == nil { broken = .cell(cell) }
        touchedClues |= structure.cluesByCell[cell]
        unreadClues |= structure.cluesByCell[cell]
    }

    mutating func place(_ digit: Int, at cell: Int) {
        guard values[cell] == 0 else { return }
        restrict(cell, to: DigitSet(digit))
        values[cell] = digit
        emptyCount -= 1
        let others = DigitSet.all(side).subtracting(DigitSet(digit))
        for peer in structure.peers[cell] { restrict(peer, to: others) }
    }

    mutating func apply(_ step: LatinStep) {
        if let (cell, digit) = step.placement {
            place(digit, at: cell)
        } else {
            for change in step.changes { restrict(change.cell, to: change.digits) }
        }
    }

    // MARK: Uma linha, uma coluna ou uma casa

    /// Números da linha que só cabem em uma casa vazia, ou em nenhuma.
    private func scan(line: Int) -> (cell: Int, digit: Int)? {
        for digit in 1...side {
            var place: Int?
            var count = 0
            for cell in structure.lines[line] where candidates[cell].contains(DigitSet(digit)) {
                place = cell
                count += 1
                if count > 1 { break }
            }
            if count == 1, let place, values[place] == 0 { return (place, digit) }
        }
        return nil
    }

    private func missingDigit(line: Int) -> Int? {
        let union = structure.lines[line].reduce(into: DigitSet()) { $0.formUnion(candidates[$1]) }
        return union == .all(side) ? nil : DigitSet.all(side).subtracting(union).digits.first
    }

    /// Escreve tudo o que uma casa ou uma linha decidem sozinhas. Devolve `false` se achou um absurdo,
    /// inclusive uma pista que não pode mais ser cumprida.
    mutating func propagate() -> Bool {
        var changed = true
        while changed {
            changed = false
            for cell in values.indices where values[cell] == 0 {
                if let digit = candidates[cell].single {
                    place(digit, at: cell)
                    chainLength += 1
                    changed = true
                }
            }
            guard broken == nil else { return false }
            for line in structure.lines.indices {
                if let digit = missingDigit(line: line) {
                    broken = .line(line, digit: digit)
                    return false
                }
                while let (cell, digit) = scan(line: line) {
                    place(digit, at: cell)
                    chainLength += 1
                    changed = true
                }
            }
            guard broken == nil else { return false }
        }
        while touchedClues != 0 {
            let clue = touchedClues.trailingZeroBitCount
            touchedClues &= touchedClues - 1
            if support(of: clue) == nil {
                broken = .clue(clue)
                return false
            }
        }
        return true
    }

    // MARK: Pistas

    private func support(of clue: Int) -> [DigitSet]? {
        let clue = structure.puzzle.clues[clue]
        return clue.support(clue.cells.map { candidates[$0] })
    }

    /// A primeira casa vazia que a pista decide sozinha.
    private func forceStep(_ index: Int) -> LatinStep? {
        let cells = structure.puzzle.clues[index].cells
        guard cells.contains(where: { values[$0] == 0 }), let sets = support(of: index) else { return nil }
        for (cell, digits) in zip(cells, sets) where values[cell] == 0 && digits.single != nil {
            return LatinStep(technique: .clueForces, changes: [.init(cell: cell, digits: digits)], clue: index)
        }
        return nil
    }

    private func narrowStep(_ index: Int) -> LatinStep? {
        let cells = structure.puzzle.clues[index].cells
        guard cells.contains(where: { values[$0] == 0 }), let sets = support(of: index) else { return nil }
        let changes = zip(cells, sets).filter { candidates[$0] != $1 }.map { LatinStep.Change(cell: $0, digits: $1) }
        return changes.isEmpty ? nil : LatinStep(technique: .clueNarrows, changes: changes, clue: index)
    }

    // MARK: Casas que dividem números

    /// O menor grupo de casas da linha com tantos números quantas casas, se ele descarta algo nas outras.
    private func sharedStep(line: Int) -> LatinStep? {
        let empty = structure.lines[line].filter { values[$0] == 0 }
        guard empty.count > 2 else { return nil }
        for size in 2..<empty.count {
            for choice in 1..<1 << empty.count where choice.nonzeroBitCount == size {
                let holders = empty.indices.filter { choice >> $0 & 1 == 1 }.map { empty[$0] }
                let union = holders.reduce(into: DigitSet()) { $0.formUnion(candidates[$1]) }
                guard union.count == size else { continue }
                let changes = empty.filter { !holders.contains($0) && !candidates[$0].isDisjoint(with: union) }
                    .map { LatinStep.Change(cell: $0, digits: candidates[$0].subtracting(union)) }
                if !changes.isEmpty {
                    return LatinStep(technique: .sharedNumbers, changes: changes, line: line, holders: holders)
                }
            }
        }
        return nil
    }

    // MARK: Uma suposição e suas consequências diretas

    private func refute(_ digit: Int, at cell: Int) -> (step: LatinStep, chainLength: Int)? {
        var trial = self
        trial.chainLength = 0
        trial.place(digit, at: cell)
        guard !trial.propagate() else { return nil }
        let rest = candidates[cell].subtracting(DigitSet(digit))
        return (LatinStep(technique: .refuted, changes: [.init(cell: cell, digits: rest)],
                          absurdity: trial.broken, supposed: digit), trial.chainLength)
    }

    /// A suposição de cadeia mais curta, a mais fácil de acompanhar.
    private func shortestRefutation() -> LatinStep? {
        var best: (step: LatinStep, chainLength: Int)?
        for cell in values.indices where values[cell] == 0 {
            for digit in candidates[cell].digits {
                if let found = refute(digit, at: cell), found.chainLength < best?.chainLength ?? .max { best = found }
            }
        }
        return best?.step
    }

    private func firstRefutation() -> LatinStep? {
        for cell in values.indices where values[cell] == 0 {
            for digit in candidates[cell].digits {
                if let found = refute(digit, at: cell) { return found.step }
            }
        }
        return nil
    }

    // MARK: Uso

    /// Se já se vê um absurdo sem escrever mais nada.
    var hasBrokenConstraint: Bool { visibleBreak != nil }

    private var visibleBreak: LatinBreak? {
        broken
            ?? structure.lines.indices.lazy.compactMap { line in missingDigit(line: line).map { .line(line, digit: $0) } }.first
            ?? structure.puzzle.clues.indices.first { support(of: $0) == nil }.map { .clue($0) }
    }

    /// A próxima conclusão, sempre pela técnica mais simples.
    func nextStep(upTo difficulty: LatinDifficulty) -> LatinStep? {
        if let cell = values.indices.first(where: { values[$0] == 0 && candidates[$0].single != nil }) {
            return LatinStep(technique: .lastNumber, changes: [.init(cell: cell, digits: candidates[cell])])
        }
        for line in structure.lines.indices {
            if let (cell, digit) = scan(line: line) {
                return LatinStep(technique: .onlyPlace, changes: [.init(cell: cell, digits: DigitSet(digit))], line: line)
            }
        }
        let clues = structure.puzzle.clues.indices
        if let step = clues.lazy.compactMap(forceStep).first { return step }
        guard difficulty >= .medium else { return nil }
        if let step = clues.lazy.compactMap(narrowStep).first { return step }
        if let step = structure.lines.indices.lazy.compactMap(sharedStep).first { return step }
        return difficulty >= .hard ? shortestRefutation() : nil
    }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que repetir `nextStep`, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    /// Sem `usingGroups`, para antes de `sharedNumbers` e `refuted`: é o que a busca completa usa.
    mutating func deduceAll(upTo difficulty: LatinDifficulty, usingGroups: Bool = true) -> Bool {
        while true {
            guard propagate() else { return false }
            if isComplete { return true }
            var hasNews = false
            while unreadClues != 0 {
                let clue = unreadClues.trailingZeroBitCount
                let bit = UInt128(1) << UInt128(clue)
                guard let step = difficulty >= .medium ? narrowStep(clue) : forceStep(clue) else {
                    unreadClues &= ~bit
                    continue
                }
                apply(step)
                hasNews = true
                guard broken == nil else { return false }
                // O que sobrou nas casas já cabe na pista: ler outra vez não descarta mais nada.
                if difficulty >= .medium { unreadClues &= ~bit }
            }
            if hasNews { continue }
            guard difficulty >= .medium, usingGroups else { return true }
            if let step = structure.lines.indices.lazy.compactMap(sharedStep).first {
                apply(step)
                continue
            }
            guard difficulty >= .hard, let step = firstRefutation() else { return true }
            apply(step)
        }
    }

    /// A casa vazia com menos números possíveis, para dividir a busca.
    var branchingCell: Int? {
        values.indices.filter { values[$0] == 0 }.min { candidates[$0].count < candidates[$1].count }
    }
}
