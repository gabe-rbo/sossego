import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum MagnetsTechnique: CaseIterable, Sendable {
    /// Os vizinhos e as fileiras já completas só deixam uma possibilidade para a peça.
    case onlyChoice
    /// Os lugares que restam na fileira são exatamente os que faltam.
    case allNeeded
    /// Todas as formas de completar a fileira concordam.
    case lineChoices
    /// As outras possibilidades da peça levam a um absurdo.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: MagnetsDifficulty {
        switch self {
        case .onlyChoice, .allNeeded: .easy
        case .lineChoices: .medium
        case .refuted: .hard
        }
    }
}

/// Um absurdo.
public enum MagnetsBreak: Equatable, Sendable {
    /// Dois polos iguais encostados.
    case poles([Int])
    case tooMany(line: Int, MagnetsPole)
    case notEnough(line: Int, MagnetsPole)
    /// Um ímã que não cabe de nenhum dos dois lados.
    case tile(Int)
    /// Não há como completar a fileira.
    case line(Int)
}

/// Uma conclusão justificada.
public struct MagnetsStep: Equatable, Sendable {
    public let technique: MagnetsTechnique
    public let changes: [MagnetsMove.Change]
    /// As casas que justificam.
    public var evidence: [Int] = []
    /// As fileiras que justificam.
    public var lines: [Int] = []
    /// O polo de que trata a conta.
    public var pole: MagnetsPole?
    /// O que a primeira suposição contrária quebraria.
    public var absurdity: MagnetsBreak?
    /// Quantas possibilidades foram descartadas por suposição.
    public var rejectedCount = 0
}

/// O que se sabe em um momento do raciocínio.
struct MagnetsPosition: Sendable {
    /// As possibilidades de uma peça, um bit por marca de `options`.
    private typealias Choices = UInt8
    private static let options: [MagnetsMark] = [.forward, .backward, .neutral]
    private static let charged: UInt8 = 0b011
    private static let neutral: UInt8 = 0b100

    /// O que não muda durante o raciocínio.
    final class Structure: Sendable {
        /// Como uma peça toca uma fileira: com as duas casas ou com uma só.
        struct Touch: Sendable {
            let tile: Int
            /// As casas da fileira que são da peça, em ordem.
            let cells: [Int]
        }

        let board: MagnetsBoard
        let outsiders: [[Int]]
        let touches: [[Touch]]
        /// As duas fileiras de cada casa.
        let lines: [[Int]]

        init(_ board: MagnetsBoard) {
            self.board = board
            outsiders = board.outsiders
            touches = (0..<board.lineCount).map { line in
                var result: [Touch] = []
                for cell in board.cells(ofLine: line) {
                    let tile = board.tileOf[cell]
                    if let last = result.last, last.tile == tile {
                        result[result.count - 1] = Touch(tile: tile, cells: last.cells + [cell])
                    } else {
                        result.append(Touch(tile: tile, cells: [cell]))
                    }
                }
                return result
            }
            lines = board.size.points.map { [$0.row, board.size.rows + $0.column] }
        }
    }

    let structure: Structure
    /// Uma por peça.
    private(set) var marks: [MagnetsMark]
    private(set) var broken: MagnetsBreak?
    /// Passos dados por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0

    init(_ structure: Structure, _ marks: [MagnetsMark]? = nil) {
        self.structure = structure
        self.marks = Array(repeating: .empty, count: structure.board.tiles.count)
        if let marks { apply(marks.indices.filter { marks[$0] != .empty }.map { .init(tile: $0, mark: marks[$0]) }) }
    }

    init(_ board: MagnetsBoard) { self.init(Structure(board)) }

    /// Peças ainda sem resposta. Saber que há um ímã não basta: falta o lado.
    var openCount: Int { marks.count { !$0.isDecided } }

    private func pole(_ cell: Int) -> MagnetsPole? { marks[structure.board.tileOf[cell]].pole(isFirst: isFirst(cell)) }
    private func isFirst(_ cell: Int) -> Bool { structure.board.tiles[structure.board.tileOf[cell]].first == cell }

    /// A marca que põe este polo nesta casa.
    private func mark(_ pole: MagnetsPole, at cell: Int) -> MagnetsMark { (pole == .plus) == isFirst(cell) ? .forward : .backward }

    // MARK: Fatos

    mutating func apply(_ changes: [MagnetsMove.Change]) {
        for change in changes where marks[change.tile] != change.mark && broken == nil {
            let tile = structure.board.tiles[change.tile]
            guard marks[change.tile] == .empty || (marks[change.tile] == .charged && change.mark != .neutral) else {
                // Uma peça já resolvida não aceita outra resposta. Saber que ela é um ímã não acrescenta nada.
                if change.mark != .charged || marks[change.tile] == .neutral { broken = .tile(tile.first) }
                continue
            }
            marks[change.tile] = change.mark
            for cell in tile.cells {
                guard let pole = pole(cell), let other = structure.outsiders[cell].first(where: { self.pole($0) == pole }) else { continue }
                broken = .poles([cell, other])
            }
        }
    }

    // MARK: Contas

    /// Quantos polos já são certos na fileira. Um ímã deitado nela tem um de cada, mesmo sem saber o lado.
    private func count(_ line: Int, _ pole: MagnetsPole) -> Int {
        structure.touches[line].count { touch in
            touch.cells.contains { self.pole($0) == pole } || (touch.cells.count == 2 && marks[touch.tile] == .charged)
        }
    }

    /// Por fileira, se já tem todos os polos `+` e todos os `−`.
    private func fullLines() -> [[Bool]] {
        structure.touches.indices.map { line in
            MagnetsPole.allCases.map { pole in structure.board.clue(ofLine: line, pole).map { count(line, pole) >= $0 } ?? false }
        }
    }

    /// Se a fileira ainda aceita o polo desta casa.
    private func accepts(_ line: Int, _ pole: MagnetsPole, at cell: Int, _ full: [[Bool]]) -> Bool {
        guard full[line][pole.rawValue] else { return true }
        // Um ímã deitado na fileira já está na conta dela.
        let tile = structure.board.tileOf[cell]
        return marks[tile] == .charged && structure.board.tiles[tile].cells.allSatisfy { structure.lines[$0].contains(line) }
    }

    /// O que os vizinhos e as fileiras completas ainda permitem.
    private func choices(_ tile: Int, _ full: [[Bool]]) -> Choices {
        switch marks[tile] {
        case .forward: return 0b001
        case .backward: return 0b010
        case .neutral: return Self.neutral
        case .empty, .charged: break
        }
        var result: Choices = marks[tile] == .empty ? Self.neutral : 0
        let ends = structure.board.tiles[tile]
        for (bit, first) in [(Choices(1), MagnetsPole.plus), (2, .minus)] {
            let fits = [(ends.first, first), (ends.second, first.opposite)].allSatisfy { cell, pole in
                !structure.outsiders[cell].contains { self.pole($0) == pole }
                    && structure.lines[cell].allSatisfy { accepts($0, pole, at: cell, full) }
            }
            if fits { result |= bit }
        }
        return result
    }

    /// O que impede cada lado descartado de um ímã: um polo encostado ou, sem ele, uma fileira completa.
    private func blockers(of tile: Int, _ left: Choices, _ full: [[Bool]]) -> (cells: [Int], lines: [Int]) {
        var cells: Set<Int> = [], lines: Set<Int> = []
        let ends = structure.board.tiles[tile]
        for (bit, first) in [(Choices(1), MagnetsPole.plus), (2, .minus)] where left & bit == 0 {
            let poles = [(ends.first, first), (ends.second, first.opposite)]
            let touching = poles.flatMap { cell, pole in structure.outsiders[cell].filter { self.pole($0) == pole } }
            let complete = poles.flatMap { cell, pole in structure.lines[cell].filter { !accepts($0, pole, at: cell, full) } }
            if let cell = touching.first { cells.insert(cell) } else if let line = complete.first { lines.insert(line) }
        }
        return (cells.sorted(), lines.sorted())
    }

    /// O que as possibilidades dizem da peça, se for novidade.
    private func news(_ tile: Int, _ choices: Choices) -> MagnetsMove.Change? {
        let mark: MagnetsMark
        switch choices {
        case 0b001: mark = .forward
        case 0b010: mark = .backward
        case Self.neutral: mark = .neutral
        case Self.charged: mark = .charged
        default: return nil
        }
        return mark == marks[tile] || marks[tile].isDecided ? nil : .init(tile: tile, mark: mark)
    }

    // MARK: Regras

    private mutating func choiceSteps() -> [MagnetsStep] {
        let full = fullLines()
        var steps: [MagnetsStep] = []
        for tile in marks.indices where !marks[tile].isDecided {
            let left = choices(tile, full)
            guard left != 0 else {
                broken = .tile(structure.board.tiles[tile].first)
                return []
            }
            guard let change = news(tile, left) else { continue }
            let (evidence, lines) = blockers(of: tile, left, full)
            steps.append(MagnetsStep(technique: .onlyChoice, changes: [change], evidence: evidence, lines: lines))
        }
        return steps
    }

    private mutating func neededSteps() -> [MagnetsStep] {
        let full = fullLines()
        var steps: [MagnetsStep] = []
        for (line, touches) in structure.touches.enumerated() {
            for pole in MagnetsPole.allCases {
                guard let clue = structure.board.clue(ofLine: line, pole) else { continue }
                let count = count(line, pole)
                guard count <= clue else {
                    broken = .tooMany(line: line, pole)
                    return []
                }
                var places: [(tile: Int, choices: Choices)] = []
                for touch in touches where !marks[touch.tile].isDecided {
                    let left = choices(touch.tile, full)
                    if touch.cells.count == 2 {
                        if marks[touch.tile] == .empty, left & Self.charged != 0 { places.append((touch.tile, left & Self.charged)) }
                    } else {
                        let bit: Choices = mark(pole, at: touch.cells[0]) == .forward ? 1 : 2
                        if left & bit != 0 { places.append((touch.tile, bit)) }
                    }
                }
                guard count + places.count >= clue else {
                    broken = .notEnough(line: line, pole)
                    return []
                }
                guard count < clue, count + places.count == clue else { continue }
                let changes = places.compactMap { news($0.tile, $0.choices) }
                if !changes.isEmpty { steps.append(MagnetsStep(technique: .allNeeded, changes: changes, lines: [line], pole: pole)) }
            }
        }
        return steps
    }

    /// Compara todas as formas de completar cada fileira.
    private mutating func lineSteps() -> [MagnetsStep] {
        let full = fullLines()
        var steps: [MagnetsStep] = []
        for (line, touches) in structure.touches.enumerated() {
            let clues = MagnetsPole.allCases.map { structure.board.clue(ofLine: line, $0) }
            guard clues != [nil, nil], touches.contains(where: { !marks[$0.tile].isDecided }) else { continue }
            let options = touches.map { choices($0.tile, full) }
            var possible = Array(repeating: Choices(0), count: touches.count)
            /// Se há como completar a partir daqui. Guarda em `possible` o que aparece em alguma forma completa.
            var known: [Int: Bool] = [:]
            func complete(_ place: Int, _ plus: Int, _ minus: Int, _ last: MagnetsPole?) -> Bool {
                guard place < touches.count else { return (clues[0] ?? plus) == plus && (clues[1] ?? minus) == minus }
                let key = ((place * 16 + plus) * 16 + minus) * 3 + (last.map { $0.rawValue + 1 } ?? 0)
                if let answer = known[key] { return answer }
                var answer = false
                for bit in [Choices(1), 2, 4] where options[place] & bit != 0 {
                    let mark = Self.options[bit.trailingZeroBitCount], cells = touches[place].cells
                    let poles = cells.map { mark.pole(isFirst: isFirst($0)) }
                    if let last, poles[0] == last { continue }
                    if complete(
                        place + 1, plus + poles.count { $0 == .plus }, minus + poles.count { $0 == .minus }, poles.last!) {
                        possible[place] |= bit
                        answer = true
                    }
                }
                known[key] = answer
                return answer
            }
            guard complete(0, 0, 0, nil) else {
                broken = .line(line)
                return []
            }
            let changes = touches.indices.compactMap { news(touches[$0].tile, possible[$0]) }
            if !changes.isEmpty { steps.append(MagnetsStep(technique: .lineChoices, changes: changes, lines: [line])) }
        }
        return steps
    }

    // MARK: Raciocínio

    /// Tudo o que uma regra conclui agora. Um absurdo fica em `broken`.
    private mutating func steps(_ rule: Int) -> [MagnetsStep] {
        switch rule {
        case 0: neededSteps()
        case 1: choiceSteps()
        default: lineSteps()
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

    /// Derruba, uma a uma, as possibilidades de uma peça. Só conta o que dá para anotar: a resposta, ou que ali há um ímã.
    private func refute(_ tile: Int, _ full: [[Bool]]) -> (step: MagnetsStep, chainLength: Int)? {
        let left = choices(tile, full)
        var alive = left, work = 0, breaks: [Choices: MagnetsBreak] = [:], works: [Choices: Int] = [:]
        for bit in [Choices(4), 1, 2] where left & bit != 0 {
            var trial = self
            trial.chainLength = 0
            trial.apply([.init(tile: tile, mark: Self.options[bit.trailingZeroBitCount])])
            if trial.broken != nil || !trial.propagate() {
                alive &= ~bit
                breaks[bit] = trial.broken
                works[bit] = trial.chainLength + 1
                work += trial.chainLength + 1
            }
        }
        guard alive != left, let change = news(tile, alive) else { return nil }
        let first = [Choices(4), 1, 2].first { breaks[$0] != nil }!
        return (MagnetsStep(technique: .refuted, changes: [change], absurdity: breaks[first], rejectedCount: breaks.count), work)
    }

    /// A suposição mais fácil de acompanhar: menos possibilidades a derrubar e, depois, a cadeia mais curta.
    private func shortestRefutation() -> MagnetsStep? {
        let full = fullLines()
        return marks.indices.filter { !marks[$0].isDecided }.compactMap { refute($0, full) }
            .min { ($0.step.rejectedCount, $0.chainLength) < ($1.step.rejectedCount, $1.chainLength) }?.step
    }

    /// Todas as suposições que levam a um absurdo, cada uma já com o que as outras ensinaram.
    /// Devolve `false` se nenhuma ensinou nada.
    private mutating func refuteAll() -> Bool {
        var changed = false
        for tile in marks.indices where !marks[tile].isDecided && broken == nil {
            guard let refutation = refute(tile, fullLines()) else { continue }
            apply(refutation.step.changes)
            _ = propagate()
            changed = true
        }
        return changed
    }

    /// A próxima conclusão, sempre pela técnica mais simples. Pode descobrir um absurdo, que fica em `broken`.
    mutating func nextStep(upTo difficulty: MagnetsDifficulty) -> MagnetsStep? {
        guard broken == nil else { return nil }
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
    mutating func deduceAll(upTo difficulty: MagnetsDifficulty) -> Bool {
        while propagate() {
            guard openCount > 0, difficulty >= .medium else { return true }
            let steps = steps(2)
            guard broken == nil else { return false }
            if steps.isEmpty, difficulty < .hard || !refuteAll() { return true }
            for step in steps where broken == nil { apply(step.changes) }
        }
        return false
    }

    /// A peça com menos possibilidades e quais são, para dividir a busca.
    var branches: (tile: Int, marks: [MagnetsMark])? {
        let full = fullLines()
        return marks.indices.filter { !marks[$0].isDecided }.map { tile in
            let left = choices(tile, full)
            return (tile, Self.options.enumerated().filter { left >> Choices($0.offset) & 1 == 1 }.map(\.element))
        }.min { $0.1.count < $1.1.count }
    }
}
