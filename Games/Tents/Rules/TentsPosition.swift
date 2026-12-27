import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum TentsTechnique: CaseIterable, Sendable {
    /// Longe de qualquer árvore não há barraca.
    case farFromTrees
    /// A fileira já tem todas as barracas.
    case lineComplete
    /// A fileira precisa de todas as casas que restam.
    case lineNeedsAll
    /// Encostada em uma barraca não há outra.
    case besideTent
    /// As árvores ao lado já têm as barracas delas.
    case treesServed
    /// A árvore só tem um lugar para a barraca.
    case onlyPlace
    /// Todas as formas de completar a fileira concordam.
    case lineChoices
    /// Todos os lugares da barraca de uma árvore encostam na casa.
    case treeChoices
    /// Supor uma barraca, ou a falta dela, leva a um absurdo.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: TentsDifficulty {
        switch self {
        case .farFromTrees, .lineComplete, .lineNeedsAll, .besideTent, .treesServed, .onlyPlace: .easy
        case .lineChoices, .treeChoices: .medium
        case .refuted: .hard
        }
    }
}

/// Um absurdo.
public enum TentsBreak: Equatable, Sendable {
    /// O número da fileira não pode mais ser cumprido.
    case line(Int)
    /// A árvore ficaria sem barraca.
    case tree(Int)
    /// A barraca ficaria sem árvore.
    case tent(Int)
    /// Duas barracas se tocariam.
    case touching(Int, Int)
    /// A casa teria de ter e não ter uma barraca.
    case clash(Int)
    /// Não dá para dar uma barraca a cada árvore.
    case unpaired
}

/// Uma conclusão justificada.
public struct TentsStep: Equatable, Sendable {
    public let technique: TentsTechnique
    public let changes: [TentsMove.Change]
    /// A fileira que justifica.
    public var line: Int?
    /// As árvores ou barracas que justificam.
    public var evidence: [Int] = []
    /// O que a suposição contrária quebraria.
    public var absurdity: TentsBreak?
}

/// O que se sabe em um momento do raciocínio: o conteúdo das casas e de que árvore é cada barraca.
struct TentsPosition: Sendable {
    /// O que não muda durante o raciocínio.
    final class Structure: Sendable {
        let board: TentsBoard
        /// As árvores.
        let trees: [Int]
        /// Por casa: as casas livres ao lado (de uma árvore) e as árvores ao lado (de uma casa livre).
        let besides: [[Int]]
        /// As casas livres em volta.
        let around: [[Int]]
        let lines: [[Int]]

        init(_ board: TentsBoard) {
            self.board = board
            trees = board.trees.indices.filter { board.trees[$0] }
            besides = board.trees.indices.map { cell in board.beside(cell).filter { board.trees[$0] != board.trees[cell] } }
            around = board.trees.indices.map { board.around($0).filter { !board.trees[$0] } }
            lines = (0..<board.lineCount).map(board.cells(ofLine:))
        }
    }

    let structure: Structure
    private(set) var marks: [TentsMark]
    private(set) var openCount: Int
    private(set) var broken: TentsBreak?
    /// Passos dados por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0
    /// Se já se sabe a barraca da árvore, ou a árvore da barraca.
    private var isPaired: [Bool]

    init(_ structure: Structure) {
        self.structure = structure
        marks = Array(repeating: .empty, count: structure.board.size.count)
        openCount = marks.count - structure.trees.count
        isPaired = Array(repeating: false, count: marks.count)
    }

    var isComplete: Bool { openCount == 0 && broken == nil }
    private var trees: [Bool] { structure.board.trees }

    // MARK: Fatos

    mutating func apply(_ changes: [TentsMove.Change]) {
        for change in changes where marks[change.cell] != change.mark && broken == nil {
            guard marks[change.cell] == .empty else {
                broken = .clash(change.cell)
                return
            }
            if change.mark == .tent, let other = structure.around[change.cell].first(where: { marks[$0] == .tent }) {
                broken = .touching(change.cell, other)
                return
            }
            marks[change.cell] = change.mark
            openCount -= 1
        }
        if broken == nil { pair() }
        guard broken == nil, openCount == 0 else { return }
        // Com tudo decidido, a conferência completa.
        let tents = marks.indices.filter { marks[$0] == .tent }
        if let line = structure.lines.indices.first(where: { line in
            structure.lines[line].count { marks[$0] == .tent } != structure.board.clue(ofLine: line)
        }) {
            broken = .line(line)
        } else if structure.board.pairs(tents: tents).count != structure.trees.count {
            broken = .unpaired
        }
    }

    /// Onde ainda pode estar a barraca de uma árvore.
    private func places(_ tree: Int) -> [Int] { structure.besides[tree].filter { marks[$0] != .grass && !isPaired[$0] } }

    /// Descobre de que árvore é cada barraca, quando só há uma possibilidade.
    private mutating func pair() {
        var changed = true
        while changed {
            changed = false
            for tree in structure.trees where !isPaired[tree] {
                let places = places(tree)
                guard let place = places.first else {
                    broken = .tree(tree)
                    return
                }
                if places.count == 1, marks[place] == .tent {
                    (isPaired[tree], isPaired[place], changed) = (true, true, true)
                }
            }
            for tent in marks.indices where marks[tent] == .tent && !isPaired[tent] {
                let owners = structure.besides[tent].filter { !isPaired[$0] }
                guard let owner = owners.first else {
                    broken = .tent(tent)
                    return
                }
                if owners.count == 1 { (isPaired[owner], isPaired[tent], changed) = (true, true, true) }
            }
        }
    }

    // MARK: Regras

    private mutating func lineSteps() -> [TentsStep] {
        var steps: [TentsStep] = []
        for (line, cells) in structure.lines.enumerated() {
            let clue = structure.board.clue(ofLine: line)
            let tents = cells.count { marks[$0] == .tent }
            let free = cells.filter { marks[$0] == .empty && !trees[$0] }
            guard tents <= clue, tents + free.count >= clue else {
                broken = .line(line)
                return []
            }
            guard !free.isEmpty, tents == clue || tents + free.count == clue else { continue }
            let isFull = tents == clue
            steps.append(TentsStep(
                technique: isFull ? .lineComplete : .lineNeedsAll,
                changes: free.map { .init(cell: $0, mark: isFull ? .grass : .tent) }, line: line))
        }
        return steps
    }

    private func cellSteps() -> [TentsStep] {
        let free = marks.indices.filter { marks[$0] == .empty && !trees[$0] }
        func grass(_ cells: [Int]) -> [TentsMove.Change] { cells.map { .init(cell: $0, mark: .grass) } }
        var steps: [TentsStep] = []
        let far = free.filter { structure.besides[$0].isEmpty }
        if !far.isEmpty { steps.append(TentsStep(technique: .farFromTrees, changes: grass(far))) }
        for tent in marks.indices where marks[tent] == .tent {
            let cells = structure.around[tent].filter { marks[$0] == .empty }
            if !cells.isEmpty { steps.append(TentsStep(technique: .besideTent, changes: grass(cells), evidence: [tent])) }
        }
        for tree in structure.trees where !isPaired[tree] {
            let places = places(tree)
            if places.count == 1, marks[places[0]] == .empty {
                steps.append(TentsStep(technique: .onlyPlace, changes: [.init(cell: places[0], mark: .tent)], evidence: [tree]))
            }
        }
        for cell in free where !structure.besides[cell].isEmpty && structure.besides[cell].allSatisfy({ isPaired[$0] }) {
            steps.append(TentsStep(technique: .treesServed, changes: grass([cell]), evidence: structure.besides[cell]))
        }
        return steps
    }

    /// Compara todas as formas de completar cada fileira sem barracas coladas.
    private mutating func lineChoiceSteps() -> [TentsStep] {
        let board = structure.board
        var steps: [TentsStep] = []
        for (line, cells) in structure.lines.enumerated() {
            let free = cells.indices.filter { marks[cells[$0]] == .empty && !trees[cells[$0]] }
            let missing = board.clue(ofLine: line) - cells.count { marks[$0] == .tent }
            guard missing > 0, free.count > missing else { continue }
            var all: UInt32 = .max, any: UInt32 = 0, shadow: UInt32 = .max
            func choose(_ index: Int, _ mask: UInt32, _ left: Int) {
                if left == 0 {
                    all &= mask
                    any |= mask
                    shadow &= mask | mask << 1 | mask >> 1
                    return
                }
                guard free.count - index >= left else { return }
                let bit = UInt32(1) << UInt32(free[index])
                if mask & bit >> 1 == 0 { choose(index + 1, mask | bit, left - 1) }
                choose(index + 1, mask, left)
            }
            choose(0, 0, missing)
            guard any != 0 else {
                broken = .line(line)
                return []
            }
            var changes = free.compactMap { place -> TentsMove.Change? in
                all >> UInt32(place) & 1 == 1 ? .init(cell: cells[place], mark: .tent)
                    : any >> UInt32(place) & 1 == 0 ? .init(cell: cells[place], mark: .grass) : nil
            }
            // Casas das fileiras ao lado que toda forma de completar esta encosta.
            let isRow = line < board.size.rows
            for next in [line - 1, line + 1] where isRow ? (0..<board.size.rows).contains(next) : (board.size.rows..<board.lineCount).contains(next) {
                for (place, cell) in structure.lines[next].enumerated()
                where shadow >> UInt32(place) & 1 == 1 && marks[cell] == .empty && !trees[cell] {
                    changes.append(.init(cell: cell, mark: .grass))
                }
            }
            if !changes.isEmpty { steps.append(TentsStep(technique: .lineChoices, changes: changes, line: line)) }
        }
        return steps
    }

    private func treeChoiceSteps() -> [TentsStep] {
        structure.trees.compactMap { tree in
            guard !isPaired[tree] else { return nil }
            let places = places(tree)
            let cells = structure.around[tree].filter { cell in
                marks[cell] == .empty && !places.contains(cell) && places.allSatisfy { structure.around[$0].contains(cell) }
            }
            guard !cells.isEmpty else { return nil }
            return TentsStep(technique: .treeChoices, changes: cells.map { .init(cell: $0, mark: .grass) }, evidence: [tree])
        }
    }

    // MARK: Raciocínio

    /// Tudo o que uma regra conclui agora. Um absurdo fica em `broken`.
    private mutating func steps(_ rule: Int) -> [TentsStep] {
        switch rule {
        case 0: cellSteps()
        case 1: lineSteps()
        case 2: treeChoiceSteps()
        default: lineChoiceSteps()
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

    private func refute(_ mark: TentsMark, at cell: Int) -> (step: TentsStep, chainLength: Int)? {
        var trial = self
        trial.chainLength = 0
        trial.apply([.init(cell: cell, mark: mark)])
        guard trial.broken != nil || !trial.propagate() else { return nil }
        return (TentsStep(
            technique: .refuted, changes: [.init(cell: cell, mark: mark == .tent ? .grass : .tent)],
            absurdity: trial.broken), trial.chainLength)
    }

    /// Com `shortest`, a suposição de cadeia mais curta, a mais fácil de acompanhar; senão, todas.
    private func refutations(shortest: Bool) -> [TentsStep] {
        var found: [(step: TentsStep, chainLength: Int)] = []
        for cell in marks.indices where marks[cell] == .empty && !trees[cell] {
            for mark in [TentsMark.tent, .grass] {
                if let refutation = refute(mark, at: cell) { found.append(refutation) }
            }
        }
        guard shortest else { return found.map(\.step) }
        return found.min { $0.chainLength < $1.chainLength }.map { [$0.step] } ?? []
    }

    /// A próxima conclusão, sempre pela técnica mais simples. Pode descobrir um absurdo, que fica em `broken`.
    mutating func nextStep(upTo difficulty: TentsDifficulty) -> TentsStep? {
        guard broken == nil, openCount > 0 else { return nil }
        for rule in 0..<(difficulty >= .medium ? 4 : 2) {
            let steps = steps(rule)
            guard broken == nil else { return nil }
            if let first = steps.first { return first }
        }
        return difficulty >= .hard ? refutations(shortest: true).first : nil
    }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que repetir `nextStep`, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    mutating func deduceAll(upTo difficulty: TentsDifficulty) -> Bool {
        while propagate() {
            guard openCount > 0, difficulty >= .medium else { return true }
            var steps = steps(2)
            if steps.isEmpty { steps = self.steps(3) }
            guard broken == nil else { return false }
            if steps.isEmpty, difficulty >= .hard { steps = refutations(shortest: false) }
            if steps.isEmpty { return true }
            for step in steps where broken == nil { apply(step.changes) }
        }
        return false
    }

    /// Uma casa em aberto ao lado da árvore com menos lugares, para dividir a busca.
    var branchingCell: Int? {
        structure.trees.filter { !isPaired[$0] }
            .map { places($0).filter { marks[$0] == .empty } }.filter { !$0.isEmpty }
            .min { $0.count < $1.count }?.first
            ?? marks.indices.first { marks[$0] == .empty && !trees[$0] }
    }
}
