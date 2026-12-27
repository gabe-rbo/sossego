import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum SinglesTechnique: CaseIterable, Sendable {
    /// Uma casa que fica risca os outros números iguais da linha e da coluna.
    case repeated
    /// De dois iguais colados, exatamente um fica: os outros iguais da fileira saem.
    case pair
    /// Entre dois iguais há sempre uma vizinha riscada.
    case between
    /// Uma casa só tem uma vizinha por onde se ligar ao resto.
    case onlyExit
    /// Ao lado de uma riscada, nenhuma outra.
    case besideShaded
    /// Riscar a casa separaria o tabuleiro em partes.
    case cut
    /// Supor o contrário leva a um absurdo.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: SinglesDifficulty {
        switch self {
        case .repeated, .pair, .between, .onlyExit, .besideShaded: .easy
        case .cut: .medium
        case .refuted: .hard
        }
    }
}

/// Um absurdo.
public enum SinglesBreak: Equatable, Sendable {
    /// Duas riscadas vizinhas.
    case touching([Int])
    /// Dois números iguais que ficam na mesma fileira.
    case repeated([Int])
    /// Casas sem ligação com as outras.
    case enclosed([Int])
}

/// Uma conclusão justificada.
public struct SinglesStep: Equatable, Sendable {
    public let technique: SinglesTechnique
    public let changes: [SinglesMove.Change]
    /// As casas que justificam.
    public var evidence: [Int] = []
    /// O que a suposição contrária quebraria.
    public var absurdity: SinglesBreak?
}

/// O que se sabe em um momento do raciocínio.
struct SinglesPosition: Sendable {
    /// Um bit por casa. Cada linha tem uma coluna de sobra, sempre vazia, para que um passo de lado não caia na linha vizinha.
    private typealias Mask = UInt128

    /// O que não muda durante o raciocínio.
    final class Structure: Sendable {
        let columns: Int
        let numbers: [Int]
        let neighbors: [[Int]]
        let twins: [[Int]]
        /// Casas que ficam por estarem entre duas iguais, com as iguais.
        let between: [(cell: Int, twins: [Int])]
        /// Dois iguais colados e os outros iguais da fileira.
        let pairs: [(pair: [Int], others: [Int])]

        init(_ board: SinglesBoard) {
            columns = board.size.columns
            numbers = board.numbers
            neighbors = board.neighbors
            twins = board.twins
            var between: [(Int, [Int])] = [], pairs: [([Int], [Int])] = []
            for line in board.lines {
                for place in line.indices.dropLast() where board.numbers[line[place]] == board.numbers[line[place + 1]] {
                    let pair = [line[place], line[place + 1]]
                    let others = line.filter { board.numbers[$0] == board.numbers[pair[0]] && !pair.contains($0) }
                    if !others.isEmpty { pairs.append((pair, others)) }
                }
                for place in line.indices.dropLast(2) where board.numbers[line[place]] == board.numbers[line[place + 2]] {
                    between.append((line[place + 1], [line[place], line[place + 2]]))
                }
            }
            self.between = between
            self.pairs = pairs
        }
    }

    let structure: Structure
    private(set) var marks: [SinglesMark]
    private(set) var openCount: Int
    private(set) var broken: SinglesBreak?
    /// Passos dados por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0
    /// As casas não riscadas.
    private var standing: Mask = 0

    init(_ structure: Structure, _ marks: [SinglesMark]? = nil) {
        self.structure = structure
        self.marks = Array(repeating: .empty, count: structure.numbers.count)
        openCount = self.marks.count
        for cell in self.marks.indices { standing |= mask(cell) }
        if let marks { apply(marks.indices.filter { marks[$0] != .empty }.map { .init(cell: $0, mark: marks[$0]) }) }
    }

    init(_ board: SinglesBoard) { self.init(Structure(board)) }

    // MARK: Fatos

    mutating func apply(_ changes: [SinglesMove.Change]) {
        for change in changes where marks[change.cell] != change.mark && broken == nil {
            let cell = change.cell
            // Uma casa que teria de ficar e sair quebra a regra que a segurava.
            let isClash = marks[cell] != .empty
            if !isClash { openCount -= 1 }
            marks[cell] = change.mark
            if change.mark == .shaded {
                standing &= ~mask(cell)
                if let other = structure.neighbors[cell].first(where: { marks[$0] == .shaded }) { broken = .touching([cell, other]) }
            } else if let twin = structure.twins[cell].first(where: { marks[$0] == .kept }) {
                broken = .repeated([cell, twin])
            }
            if isClash, broken == nil {
                broken = .enclosed([cell])
            }
        }
    }

    // MARK: Ligação

    private func mask(_ cell: Int) -> Mask { 1 << Mask(cell / structure.columns * (structure.columns + 1) + cell % structure.columns) }

    /// Tudo o que se alcança a partir de uma casa qualquer de `area`, sem sair dela.
    private func flood(_ area: Mask) -> Mask {
        let row = Mask(structure.columns + 1)
        var reached = area & (~area + 1)
        while true {
            let next = (reached | reached << 1 | reached >> 1 | reached << row | reached >> row) & area
            if next == reached { return reached }
            reached = next
        }
    }

    /// A menor das duas partes em que a área se divide, ou `nil` se ela é uma só.
    private func detached(_ area: Mask) -> [Int]? {
        let reached = flood(area), rest = area & ~reached
        guard rest != 0 else { return nil }
        let part = reached.nonzeroBitCount <= rest.nonzeroBitCount ? reached : flood(rest)
        return marks.indices.filter { part & mask($0) != 0 }
    }

    // MARK: Regras

    private static let easyRules: [SinglesTechnique] = [.repeated, .pair, .between, .onlyExit, .besideShaded]

    /// Tudo o que uma regra conclui agora.
    private func steps(_ rule: SinglesTechnique) -> [SinglesStep] {
        func step(_ cells: [Int], _ mark: SinglesMark, because evidence: [Int]) -> SinglesStep? {
            let changes = cells.filter { marks[$0] == .empty }.map { SinglesMove.Change(cell: $0, mark: mark) }
            return changes.isEmpty ? nil : SinglesStep(technique: rule, changes: changes, evidence: evidence)
        }
        switch rule {
        case .repeated:
            return marks.indices.compactMap { marks[$0] == .kept ? step(structure.twins[$0], .shaded, because: [$0]) : nil }
        case .pair:
            return structure.pairs.compactMap { step($0.others, .shaded, because: $0.pair) }
        case .between:
            return structure.between.compactMap { step([$0.cell], .kept, because: $0.twins) }
        case .onlyExit:
            return marks.indices.compactMap { cell in
                guard marks[cell] != .shaded else { return nil }
                let exits = structure.neighbors[cell].filter { marks[$0] != .shaded }
                return exits.count == 1 ? step(exits, .kept, because: [cell]) : nil
            }
        case .besideShaded:
            return marks.indices.compactMap { marks[$0] == .shaded ? step(structure.neighbors[$0], .kept, because: [$0]) : nil }
        case .cut:
            return marks.indices.compactMap { cell in
                guard marks[cell] == .empty, let part = detached(standing & ~mask(cell)) else { return nil }
                return step([cell], .kept, because: part)
            }
        case .refuted:
            return []
        }
    }

    // MARK: Raciocínio

    /// Repete as regras fáceis. Devolve `false` se achou um absurdo.
    mutating func propagate() -> Bool {
        var changed = true
        while changed, broken == nil {
            changed = false
            for rule in Self.easyRules where broken == nil {
                for step in steps(rule) where broken == nil {
                    apply(step.changes)
                    chainLength += 1
                    changed = true
                }
            }
        }
        checkConnection()
        return broken == nil
    }

    /// Toda parte separada tem uma vizinha de riscada, que fica: não há como riscá-la inteira.
    private mutating func checkConnection() {
        if broken == nil, let part = detached(standing) { broken = .enclosed(part) }
    }

    private func refute(_ mark: SinglesMark, at cell: Int) -> (step: SinglesStep, chainLength: Int)? {
        var trial = self
        trial.chainLength = 0
        trial.apply([.init(cell: cell, mark: mark)])
        guard trial.broken != nil || !trial.propagate() else { return nil }
        return (SinglesStep(
            technique: .refuted, changes: [.init(cell: cell, mark: mark.opposite)], absurdity: trial.broken), trial.chainLength)
    }

    /// A suposição de cadeia mais curta, a mais fácil de acompanhar.
    private func shortestRefutation() -> SinglesStep? {
        var best: (step: SinglesStep, chainLength: Int)?
        for cell in marks.indices where marks[cell] == .empty {
            for mark in [SinglesMark.shaded, .kept] {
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
            for mark in [SinglesMark.shaded, .kept] where marks[cell] == .empty && broken == nil {
                guard let refutation = refute(mark, at: cell) else { continue }
                apply(refutation.step.changes)
                _ = propagate()
                changed = true
            }
        }
        return changed
    }

    /// A próxima conclusão, sempre pela técnica mais simples. Pode descobrir um absurdo, que fica em `broken`.
    mutating func nextStep(upTo difficulty: SinglesDifficulty) -> SinglesStep? {
        guard broken == nil else { return nil }
        for rule in Self.easyRules { if let first = steps(rule).first { return first } }
        checkConnection()
        guard broken == nil, difficulty >= .medium else { return nil }
        return steps(.cut).first ?? (difficulty >= .hard ? shortestRefutation() : nil)
    }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que repetir `nextStep`, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    mutating func deduceAll(upTo difficulty: SinglesDifficulty) -> Bool {
        while propagate() {
            guard openCount > 0, difficulty >= .medium else { return true }
            let steps = steps(.cut)
            if steps.isEmpty, difficulty < .hard || !refuteAll() { return true }
            for step in steps where broken == nil { apply(step.changes) }
        }
        return false
    }

    /// Uma casa em aberto para dividir a busca: a de número mais repetido.
    var branchingCell: Int? {
        marks.indices.filter { marks[$0] == .empty }.max { structure.twins[$0].count < structure.twins[$1].count }
    }
}
