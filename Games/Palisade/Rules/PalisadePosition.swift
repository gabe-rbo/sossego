import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum PalisadeTechnique: CaseIterable, Sendable {
    /// O número precisa de todos os traços que restam.
    case clueNeedsAll
    /// O número já tem todas as cercas.
    case clueComplete
    /// As duas casas já estão juntas por outro caminho.
    case sameRegion
    /// A região já tem todas as casas.
    case regionComplete
    /// Juntas, as duas partes passariam do tamanho.
    case tooBig
    /// Já há uma cerca entre as duas partes em outro lugar.
    case alreadyApart
    /// A região só pode crescer para um lado.
    case onlyExit
    /// Sem aquele vizinho, não sobrariam casas para completar a região.
    case needsRoom
    /// Todas as formas de cumprir o número concordam.
    case clueChoices
    /// Supor uma cerca, ou a falta dela, leva a um absurdo.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: PalisadeDifficulty {
        switch self {
        case .clueNeedsAll, .clueComplete, .sameRegion, .regionComplete, .tooBig, .alreadyApart, .onlyExit: .easy
        case .needsRoom, .clueChoices: .medium
        case .refuted: .hard
        }
    }
}

/// Um absurdo. As casas são índices lineares.
public enum PalisadeBreak: Equatable, Sendable {
    /// O número não pode mais ser cumprido.
    case clue(Int)
    /// A região passaria do tamanho.
    case tooBig([Int])
    /// A região ficaria sem espaço para crescer.
    case enclosed([Int])
    /// Haveria cerca entre casas da mesma região.
    case torn([Int])
}

/// Uma conclusão justificada.
public struct PalisadeStep: Equatable, Sendable {
    public let technique: PalisadeTechnique
    public let changes: [PalisadeMove.Change]
    /// A casa com o número que justifica.
    public var clue: Int?
    /// As casas das regiões que justificam.
    public var area: [Int] = []
    /// O que a suposição contrária quebraria.
    public var absurdity: PalisadeBreak?
}

/// O que se sabe em um momento do raciocínio: os traços decididos e as casas que já estão juntas.
struct PalisadePosition: Sendable {
    /// O que não muda durante o raciocínio.
    final class Structure: Sendable {
        let board: PalisadeBoard
        /// `nil` na borda.
        let sides: [(Int, Int)?]
        let around: [[Int]]

        init(_ board: PalisadeBoard) {
            self.board = board
            sides = (0..<board.edgeCount).map { edge in
                board.cells(beside: edge).map { (board.size.index($0.0), board.size.index($0.1)) }
            }
            around = board.size.points.map(board.edges(around:))
        }
    }

    let structure: Structure
    private(set) var marks: [PalisadeMark]
    private(set) var openCount: Int
    private(set) var broken: PalisadeBreak?
    /// Passos dados por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0
    /// A parte de cada casa. O nome da parte é uma das casas dela.
    private var part: [Int]
    /// Por nome de parte, um bit por casa.
    private var cells: [UInt128]
    /// Por nome de parte, um bit por nome das partes que não podem ficar com ela.
    private var apart: [UInt128]

    init(_ structure: Structure) {
        self.structure = structure
        marks = structure.sides.map { $0 == nil ? .fence : .empty }
        openCount = structure.sides.count { $0 != nil }
        part = Array(0..<structure.around.count)
        cells = part.map { 1 << UInt128($0) }
        apart = part.map { _ in 0 }
    }

    var isComplete: Bool { openCount == 0 && broken == nil }
    private var limit: Int { structure.board.regionSize }

    private static func list(_ mask: UInt128) -> [Int] {
        var rest = mask, result: [Int] = []
        while rest != 0 {
            result.append(rest.trailingZeroBitCount)
            rest &= rest - 1
        }
        return result
    }

    private func size(_ part: Int) -> Int { cells[part].nonzeroBitCount }

    // MARK: Fatos

    mutating func set(_ mark: PalisadeMark, at edge: Int) {
        guard let (a, b) = structure.sides[edge], marks[edge] != mark else { return }
        var (first, second) = (part[a], part[b])
        guard marks[edge] == .empty else {
            broken = broken ?? .torn(Self.list(cells[first] | cells[second]))
            return
        }
        marks[edge] = mark
        openCount -= 1
        if mark == .fence {
            guard first != second else {
                broken = broken ?? .torn(Self.list(cells[first]))
                return
            }
            apart[first] |= 1 << UInt128(second)
            apart[second] |= 1 << UInt128(first)
        } else if first != second {
            if apart[first] >> UInt128(second) & 1 == 1 {
                broken = broken ?? .torn(Self.list(cells[first] | cells[second]))
                return
            }
            if size(first) < size(second) { swap(&first, &second) }
            for cell in Self.list(cells[second]) { part[cell] = first }
            cells[first] |= cells[second]
            for other in Self.list(apart[second]) {
                apart[other] &= ~(1 << UInt128(second))
                apart[other] |= 1 << UInt128(first)
            }
            apart[first] |= apart[second]
            (cells[second], apart[second]) = (0, 0)
            if size(first) > limit { broken = broken ?? .tooBig(Self.list(cells[first])) }
        }
    }

    mutating func apply(_ step: PalisadeStep) { for change in step.changes { set(change.mark, at: change.edge) } }

    // MARK: Um número

    private mutating func clueSteps() -> [PalisadeStep] {
        var steps: [PalisadeStep] = []
        for (cell, clue) in structure.board.clues.enumerated() {
            guard let clue else { continue }
            var fences = 0, free: [Int] = []
            for edge in structure.around[cell] {
                switch marks[edge] {
                case .fence: fences += 1
                case .empty: free.append(edge)
                case .open: break
                }
            }
            guard fences <= clue, fences + free.count >= clue else {
                broken = .clue(cell)
                return []
            }
            guard !free.isEmpty, fences == clue || fences + free.count == clue else { continue }
            let isComplete = fences == clue
            steps.append(PalisadeStep(
                technique: isComplete ? .clueComplete : .clueNeedsAll,
                changes: free.map { .init(edge: $0, mark: isComplete ? .open : .fence) }, clue: cell))
        }
        return steps
    }

    // MARK: Uma região

    /// Os traços livres entre duas partes, juntos em uma conclusão só.
    private func pairSteps() -> [PalisadeStep] {
        var steps: [PalisadeStep] = [], place: [Int: Int] = [:]
        for (edge, pair) in structure.sides.enumerated() where marks[edge] == .empty {
            guard let pair else { continue }
            let (a, b) = (min(part[pair.0], part[pair.1]), max(part[pair.0], part[pair.1]))
            let technique: PalisadeTechnique
            var key = a * 128 + b, area = cells[a] | cells[b]
            if a == b {
                technique = .sameRegion
            } else if size(a) == limit || size(b) == limit {
                technique = .regionComplete
                // Tudo em volta da região completa sai de uma vez.
                key = size(a) == limit ? a * 128 + a : b * 128 + b
                area = size(a) == limit ? cells[a] : cells[b]
            } else if apart[a] >> UInt128(b) & 1 == 1 {
                technique = .alreadyApart
            } else if size(a) + size(b) > limit {
                technique = .tooBig
            } else {
                continue
            }
            let change = PalisadeMove.Change(edge: edge, mark: a == b ? .open : .fence)
            if let index = place[key], steps[index].technique == technique {
                steps[index] = PalisadeStep(technique: technique, changes: steps[index].changes + [change], area: steps[index].area)
            } else {
                place[key] = steps.count
                steps.append(PalisadeStep(technique: technique, changes: [change], area: Self.list(area)))
            }
        }
        // As mais simples de ver primeiro.
        return PalisadeTechnique.allCases.flatMap { technique in steps.filter { $0.technique == technique } }
    }

    /// Por nome de parte, as partes do outro lado dos traços livres com que ela ainda pode se juntar.
    private func exits() -> [UInt128] {
        var result = Array(repeating: UInt128(0), count: part.count)
        for (edge, pair) in structure.sides.enumerated() where marks[edge] == .empty {
            let (a, b) = (part[pair!.0], part[pair!.1])
            guard a != b, apart[a] >> UInt128(b) & 1 == 0, size(a) + size(b) <= limit else { continue }
            result[a] |= 1 << UInt128(b)
            result[b] |= 1 << UInt128(a)
        }
        return result
    }

    private func joinChanges(_ a: Int, _ b: Int) -> [PalisadeMove.Change] {
        structure.sides.indices.filter { edge in
            guard marks[edge] == .empty, let pair = structure.sides[edge] else { return false }
            let (x, y) = (part[pair.0], part[pair.1])
            return (x, y) == (a, b) || (x, y) == (b, a)
        }.map { .init(edge: $0, mark: .open) }
    }

    private mutating func exitSteps() -> [PalisadeStep] {
        var steps: [PalisadeStep] = []
        for (name, exits) in exits().enumerated() where cells[name] != 0 && size(name) < limit {
            if exits == 0 {
                broken = .enclosed(Self.list(cells[name]))
                return []
            }
            guard exits.nonzeroBitCount == 1 else { continue }
            steps.append(PalisadeStep(
                technique: .onlyExit, changes: joinChanges(name, exits.trailingZeroBitCount), area: Self.list(cells[name])))
        }
        return steps
    }

    // MARK: Espaço para crescer

    /// Se as partes de `joined`, juntas, alcançam casas bastantes sem passar pelas de `banned`.
    private func hasRoom(_ joined: UInt128, without banned: UInt128, _ exits: [UInt128]) -> Bool {
        let own = Self.list(joined)
        let area = own.reduce(0) { $0 + size($1) }
        let enemies = own.reduce(banned) { $0 | apart[$1] }
        var total = area, seen = joined, queue = own
        while total < limit, let current = queue.popLast() {
            for next in Self.list(exits[current] & ~seen & ~enemies) where size(next) + area <= limit {
                seen |= 1 << UInt128(next)
                total += size(next)
                queue.append(next)
            }
        }
        return total >= limit
    }

    private mutating func roomSteps() -> [PalisadeStep] {
        let exits = exits()
        var steps: [PalisadeStep] = []
        for name in cells.indices where cells[name] != 0 && size(name) < limit {
            let own = UInt128(1) << UInt128(name)
            guard hasRoom(own, without: 0, exits) else {
                broken = .enclosed(Self.list(cells[name]))
                return []
            }
            for next in Self.list(exits[name]) where !hasRoom(own, without: 1 << UInt128(next), exits) {
                steps.append(PalisadeStep(technique: .needsRoom, changes: joinChanges(name, next), area: Self.list(cells[name])))
            }
        }
        return steps
    }

    /// Compara todas as formas de cumprir um número que não quebram a região da casa.
    private mutating func choiceSteps() -> [PalisadeStep] {
        let exits = exits()
        var steps: [PalisadeStep] = []
        for (cell, clue) in structure.board.clues.enumerated() {
            guard let clue else { continue }
            let free = structure.around[cell].filter { marks[$0] == .empty }
            guard free.count > 1 else { continue }
            let missing = clue - structure.around[cell].count { marks[$0] == .fence }
            let own = part[cell]
            let others = free.map { edge in
                let (a, b) = structure.sides[edge]!
                return part[a == cell ? b : a]
            }
            /// Um bit por traço livre: em alguma forma ele tem cerca, em alguma não tem.
            var (canFence, canOpen) = (0, 0)
            for choice in 0..<(1 << free.count) where choice.nonzeroBitCount == missing {
                var joined = UInt128(1) << UInt128(own), banned = UInt128(0)
                for (i, other) in others.enumerated() {
                    if choice >> i & 1 == 1 { banned |= 1 << UInt128(other) } else { joined |= 1 << UInt128(other) }
                }
                let names = Self.list(joined)
                guard joined & banned == 0, names.reduce(0, { $0 + size($1) }) <= limit,
                      names.allSatisfy({ apart[$0] & joined == 0 }), hasRoom(joined, without: banned, exits)
                else { continue }
                canFence |= choice
                canOpen |= ~choice
            }
            guard canFence | canOpen != 0 else {
                broken = .clue(cell)
                return []
            }
            let changes = free.indices.compactMap { i -> PalisadeMove.Change? in
                let (fence, open) = (canFence >> i & 1 == 1, canOpen >> i & 1 == 1)
                return fence == open ? nil : .init(edge: free[i], mark: fence ? .fence : .open)
            }
            if !changes.isEmpty { steps.append(PalisadeStep(technique: .clueChoices, changes: changes, clue: cell)) }
        }
        return steps
    }

    // MARK: Raciocínio

    /// Tudo o que uma regra conclui agora. Um absurdo fica em `broken`.
    private mutating func steps(_ rule: Int) -> [PalisadeStep] {
        switch rule {
        case 0: clueSteps()
        case 1: pairSteps()
        case 2: exitSteps()
        case 3: roomSteps()
        default: choiceSteps()
        }
    }

    /// Repete as regras fáceis. Devolve `false` se achou um absurdo.
    mutating func propagate() -> Bool {
        var changed = true
        while changed {
            changed = false
            for rule in 0..<3 {
                let steps = steps(rule)
                for step in steps where broken == nil {
                    apply(step)
                    chainLength += 1
                    changed = true
                }
                guard broken == nil else { return false }
            }
        }
        return true
    }

    private func refute(_ mark: PalisadeMark, at edge: Int) -> (step: PalisadeStep, chainLength: Int)? {
        var trial = self
        trial.chainLength = 0
        trial.set(mark, at: edge)
        guard trial.broken != nil || !trial.propagate() else { return nil }
        let opposite: PalisadeMark = mark == .fence ? .open : .fence
        return (PalisadeStep(
            technique: .refuted, changes: [.init(edge: edge, mark: opposite)], absurdity: trial.broken), trial.chainLength)
    }

    /// Com `shortest`, a suposição de cadeia mais curta, a mais fácil de acompanhar; senão, todas.
    private func refutations(shortest: Bool) -> [PalisadeStep] {
        var found: [(step: PalisadeStep, chainLength: Int)] = []
        for edge in marks.indices where marks[edge] == .empty {
            for mark in [PalisadeMark.fence, .open] {
                if let refutation = refute(mark, at: edge) { found.append(refutation) }
            }
        }
        guard shortest else { return found.map(\.step) }
        return found.min { $0.chainLength < $1.chainLength }.map { [$0.step] } ?? []
    }

    /// A próxima conclusão, sempre pela técnica mais simples. Pode descobrir um absurdo, que fica em `broken`.
    mutating func nextStep(upTo difficulty: PalisadeDifficulty) -> PalisadeStep? {
        for rule in 0..<(difficulty >= .medium ? 5 : 3) {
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
    mutating func deduceAll(upTo difficulty: PalisadeDifficulty) -> Bool {
        while propagate() {
            guard openCount > 0, difficulty >= .medium else { return true }
            var steps = steps(3)
            if broken == nil, steps.isEmpty { steps = self.steps(4) }
            guard broken == nil else { return false }
            if steps.isEmpty, difficulty >= .hard { steps = refutations(shortest: false) }
            if steps.isEmpty { return true }
            for step in steps where broken == nil { apply(step) }
            guard broken == nil else { return false }
        }
        return false
    }

    /// Um traço livre da parte com menos saídas, para dividir a busca.
    var branchingEdge: Int? {
        let exits = exits()
        func ways(_ edge: Int) -> Int {
            let (a, b) = structure.sides[edge]!
            return min(exits[part[a]].nonzeroBitCount, exits[part[b]].nonzeroBitCount)
        }
        return marks.indices.filter { marks[$0] == .empty }.min { ways($0) < ways($1) }
    }
}
