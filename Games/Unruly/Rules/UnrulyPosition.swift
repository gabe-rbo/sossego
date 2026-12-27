import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum UnrulyTechnique: CaseIterable, Sendable {
    /// Ao lado de dois iguais, ou entre dois iguais, vai o outro algarismo.
    case pair
    /// A fileira já tem metade de um algarismo.
    case lineComplete
    /// Todas as formas de completar a fileira concordam.
    case lineChoices
    /// Supor o outro algarismo leva a um absurdo.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: UnrulyDifficulty {
        switch self {
        case .pair, .lineComplete: .easy
        case .lineChoices: .medium
        case .refuted: .hard
        }
    }
}

/// Um absurdo.
public enum UnrulyBreak: Equatable, Sendable {
    /// Três iguais seguidos.
    case triple([Int])
    /// A fileira teria mais da metade de um algarismo.
    case crowded(line: Int, UnrulyMark)
    /// Não há como completar a fileira.
    case line(Int)
    /// A casa teria de ser 0 e 1.
    case clash(Int)
}

/// Uma conclusão justificada.
public struct UnrulyStep: Equatable, Sendable {
    public let technique: UnrulyTechnique
    public let changes: [UnrulyMove.Change]
    /// A fileira que justifica: primeiro as linhas, depois as colunas.
    public var line: Int?
    /// As casas que justificam.
    public var evidence: [Int] = []
    /// O que a suposição contrária quebraria.
    public var absurdity: UnrulyBreak?
}

/// O que se sabe em um momento do raciocínio.
struct UnrulyPosition: Sendable {
    /// O que não muda durante o raciocínio.
    final class Structure: Sendable {
        let side: Int
        let lines: [[Int]]
        /// Os trios de casas seguidas a que cada casa pertence.
        let trios: [[[Int]]]
        /// Todas as fileiras completas permitidas, com um bit por casa que tem 1.
        let patterns: [UInt32]

        init(side: Int) {
            self.side = side
            let blank = UnrulyBoard(side: side, givens: Array(repeating: .empty, count: side * side))!
            lines = (0..<side * 2).map(blank.cells(ofLine:))
            var trios: [[[Int]]] = Array(repeating: [], count: side * side)
            for line in lines {
                for start in line.indices.dropLast(2) {
                    let trio = Array(line[start...start + 2])
                    for cell in trio { trios[cell].append(trio) }
                }
            }
            self.trios = trios
            patterns = (UInt32(0)..<1 << UInt32(side)).filter { pattern in
                let zeros = ~pattern & (1 << UInt32(side) - 1)
                return pattern.nonzeroBitCount == side / 2
                    && pattern & pattern >> 1 & pattern >> 2 == 0 && zeros & zeros >> 1 & zeros >> 2 == 0
            }
        }
    }

    let structure: Structure
    private(set) var marks: [UnrulyMark]
    private(set) var openCount: Int
    private(set) var broken: UnrulyBreak?
    /// Passos dados por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0

    init(_ structure: Structure, _ givens: [UnrulyMark]) {
        self.structure = structure
        marks = Array(repeating: .empty, count: givens.count)
        openCount = marks.count
        apply(givens.indices.filter { givens[$0] != .empty }.map { .init(cell: $0, mark: givens[$0]) })
    }

    init(_ board: UnrulyBoard) { self.init(Structure(side: board.side), board.givens) }

    var isComplete: Bool { openCount == 0 && broken == nil }

    // MARK: Fatos

    mutating func apply(_ changes: [UnrulyMove.Change]) {
        let side = structure.side
        for change in changes where marks[change.cell] != change.mark && broken == nil {
            let cell = change.cell, mark = change.mark
            guard marks[cell] == .empty else {
                broken = .clash(cell)
                return
            }
            marks[cell] = mark
            openCount -= 1
            if let trio = structure.trios[cell].first(where: { $0.allSatisfy { marks[$0] == mark } }) {
                broken = .triple(trio)
                return
            }
            for line in [cell / side, side + cell % side] where structure.lines[line].count(where: { marks[$0] == mark }) > side / 2 {
                broken = .crowded(line: line, mark)
                return
            }
        }
    }

    // MARK: Regras

    private func pairSteps() -> [UnrulyStep] {
        var steps: [UnrulyStep] = []
        for cell in marks.indices where marks[cell] == .empty {
            for trio in structure.trios[cell] {
                let others = trio.filter { $0 != cell }
                guard marks[others[0]] != .empty, marks[others[0]] == marks[others[1]] else { continue }
                steps.append(UnrulyStep(
                    technique: .pair, changes: [.init(cell: cell, mark: marks[others[0]].opposite)], evidence: others))
                break
            }
        }
        return steps
    }

    private func countSteps() -> [UnrulyStep] {
        structure.lines.enumerated().compactMap { line, cells in
            let free = cells.filter { marks[$0] == .empty }
            guard !free.isEmpty,
                  let full = [UnrulyMark.zero, .one].first(where: { mark in cells.count { marks[$0] == mark } == structure.side / 2 })
            else { return nil }
            return UnrulyStep(
                technique: .lineComplete, changes: free.map { .init(cell: $0, mark: full.opposite) }, line: line,
                evidence: cells.filter { marks[$0] == full })
        }
    }

    /// Compara todas as formas de completar cada fileira.
    private mutating func choiceSteps() -> [UnrulyStep] {
        var steps: [UnrulyStep] = []
        for (line, cells) in structure.lines.enumerated() {
            var ones: UInt32 = 0, zeros: UInt32 = 0
            for (place, cell) in cells.enumerated() {
                if marks[cell] == .one { ones |= 1 << UInt32(place) }
                if marks[cell] == .zero { zeros |= 1 << UInt32(place) }
            }
            var all: UInt32 = .max, any: UInt32 = 0, isPossible = false
            for pattern in structure.patterns where pattern & ones == ones && pattern & zeros == 0 {
                all &= pattern
                any |= pattern
                isPossible = true
            }
            guard isPossible else {
                broken = .line(line)
                return []
            }
            let changes = cells.enumerated().compactMap { place, cell -> UnrulyMove.Change? in
                guard marks[cell] == .empty else { return nil }
                return all >> UInt32(place) & 1 == 1 ? .init(cell: cell, mark: .one)
                    : any >> UInt32(place) & 1 == 0 ? .init(cell: cell, mark: .zero) : nil
            }
            if !changes.isEmpty { steps.append(UnrulyStep(technique: .lineChoices, changes: changes, line: line)) }
        }
        return steps
    }

    // MARK: Raciocínio

    /// Tudo o que uma regra conclui agora. Um absurdo fica em `broken`.
    private mutating func steps(_ rule: Int) -> [UnrulyStep] {
        switch rule {
        case 0: pairSteps()
        case 1: countSteps()
        default: choiceSteps()
        }
    }

    /// Repete as regras fáceis. Devolve `false` se achou um absurdo.
    mutating func propagate() -> Bool {
        var changed = true
        while changed, broken == nil {
            changed = false
            for rule in 0..<2 where broken == nil {
                for step in steps(rule) where broken == nil {
                    apply(step.changes)
                    chainLength += 1
                    changed = true
                }
            }
        }
        return broken == nil
    }

    private func refute(_ mark: UnrulyMark, at cell: Int) -> (step: UnrulyStep, chainLength: Int)? {
        var trial = self
        trial.chainLength = 0
        trial.apply([.init(cell: cell, mark: mark)])
        guard trial.broken != nil || !trial.propagate() else { return nil }
        return (UnrulyStep(
            technique: .refuted, changes: [.init(cell: cell, mark: mark.opposite)], absurdity: trial.broken), trial.chainLength)
    }

    /// A suposição de cadeia mais curta, a mais fácil de acompanhar.
    private func shortestRefutation() -> UnrulyStep? {
        var best: (step: UnrulyStep, chainLength: Int)?
        for cell in marks.indices where marks[cell] == .empty {
            for mark in [UnrulyMark.zero, .one] {
                if let refutation = refute(mark, at: cell), refutation.chainLength < best?.chainLength ?? .max { best = refutation }
            }
        }
        return best?.step
    }

    /// Todas as suposições que levam a um absurdo, cada uma já com o que as outras ensinaram.
    /// Devolve `false` se nenhuma ensinou nada.
    private mutating func refuteAll() -> Bool {
        var changed = false
        for cell in marks.indices {
            for mark in [UnrulyMark.zero, .one] where marks[cell] == .empty && broken == nil {
                guard let refutation = refute(mark, at: cell) else { continue }
                apply(refutation.step.changes)
                _ = propagate()
                changed = true
            }
        }
        return changed
    }

    /// A próxima conclusão, sempre pela técnica mais simples. Pode descobrir um absurdo, que fica em `broken`.
    mutating func nextStep(upTo difficulty: UnrulyDifficulty) -> UnrulyStep? {
        guard broken == nil, openCount > 0 else { return nil }
        for rule in 0..<(difficulty >= .medium ? 3 : 2) {
            let steps = steps(rule)
            guard broken == nil else { return nil }
            if let first = steps.first { return first }
        }
        return difficulty >= .hard ? shortestRefutation() : nil
    }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que repetir `nextStep`, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    mutating func deduceAll(upTo difficulty: UnrulyDifficulty) -> Bool {
        while propagate() {
            guard openCount > 0, difficulty >= .medium else { return true }
            let steps = steps(2)
            guard broken == nil else { return false }
            if steps.isEmpty, difficulty < .hard || !refuteAll() { return true }
            for step in steps where broken == nil { apply(step.changes) }
        }
        return false
    }

    /// Uma casa vazia da fileira com menos delas, para dividir a busca.
    var branchingCell: Int? {
        structure.lines.map { $0.filter { marks[$0] == .empty } }.filter { !$0.isEmpty }.min { $0.count < $1.count }?.first
    }
}
