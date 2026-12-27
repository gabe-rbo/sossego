import SuiteCore

// O raciocínio do solucionador.
//
// Cada traço está em aberto, tem linha ou está vazio. Contam-se as linhas em cada casa (zero ou duas) e guardam-se
// as pontas de cada caminho para saber quando um traço fecharia um laço. Em volta de cada pérola, comparam-se as poucas
// formas de passar por ela. Um laço só pode fechar se nada fica de fora: nem outra linha, nem uma pérola.

/// Uma conclusão sobre um ou mais traços e o que a justifica.
struct PearlStep {
    var technique: PearlTechnique
    var changes: [(edge: Int, isLine: Bool)]
    var pearl: Int?
    var cells: [Int] = []
    /// Linhas do caminho que não pode fechar.
    var path: [Int] = []
}

struct PearlPosition: Sendable {
    enum Break: Equatable, Sendable {
        case pearl(Int)
        case cell(Int)
        /// Este traço fechou um laço antes da hora.
        case loop(Int)
        /// Não sobrou lugar para nenhum laço.
        case nothingLeft
    }

    let constraints: PearlConstraints
    private var marks: [PearlEdge]
    private var cellLines: [Int8]
    private var cellOpen: [Int8]
    /// Em cada ponta de caminho, a outra ponta. Só vale para casas com menos de duas linhas.
    private var farEnd: [Int]
    private var pathCount = 0
    /// Pérolas por onde ainda não passa nenhuma linha.
    private var unmetPearls: Int
    private(set) var undecided: Int
    /// O laço fechou com tudo cumprido.
    private(set) var isComplete = false
    /// A primeira exigência que ficou impossível.
    private(set) var broken: Break?
    /// Conclusões diretas aplicadas por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0
    /// Casas (`i`) e pérolas (`~i`) que mudaram e precisam ser reexaminadas.
    private var queue: [Int] = []
    /// Só linhas novas podem criar um caminho prestes a fechar.
    private var hasNewLines = false

    init(_ board: PearlBoard) {
        constraints = PearlConstraints(board)
        let count = board.size.count
        marks = Array(repeating: .open, count: board.edgeCount)
        cellLines = Array(repeating: 0, count: count)
        cellOpen = board.size.points.map { Int8(board.size.neighbors(of: $0).count) }
        farEnd = Array(0..<count)
        unmetPearls = board.pearls.count { $0 != nil }
        undecided = board.edgeCount
        queue = Array(0..<count) + board.pearls.indices.filter { board.pearls[$0] != nil }.map(~)
    }

    /// Só faz sentido quando o traço já está decidido.
    func hasLine(_ edge: Int) -> Bool { marks[edge] == .line }
    func isOpen(_ edge: Int) -> Bool { marks[edge] == .open }

    // MARK: Fatos

    mutating func set(_ edge: Int, isLine: Bool) {
        let (a, b) = (constraints.edgeCells[edge * 2], constraints.edgeCells[edge * 2 + 1])
        guard marks[edge] == .open else {
            if (marks[edge] == .line) != isLine { broken = broken ?? .cell(a) }
            return
        }
        marks[edge] = isLine ? .line : .blank
        undecided -= 1
        for cell in [a, b] {
            cellOpen[cell] -= 1
            queue.append(cell)
            for pearl in constraints.pearlsNear[cell] { queue.append(~pearl) }
        }
        if isLine, broken == nil { addLine(edge, a, b) }
    }

    private mutating func addLine(_ edge: Int, _ a: Int, _ b: Int) {
        hasNewLines = true
        let (before, after) = (cellLines[a], cellLines[b])
        cellLines[a] += 1
        cellLines[b] += 1
        guard before < 2, after < 2 else {
            broken = broken ?? .cell(before < 2 ? b : a)
            return
        }
        if before == 0, constraints.pearls[a] != nil { unmetPearls -= 1 }
        if after == 0, constraints.pearls[b] != nil { unmetPearls -= 1 }
        let (farA, farB) = (farEnd[a], farEnd[b])
        if farA == b {
            guard pathCount == 1, unmetPearls == 0 else {
                broken = broken ?? .loop(edge)
                return
            }
            close()
            return
        }
        farEnd[farA] = farB
        farEnd[farB] = farA
        pathCount += 1 - Int(before) - Int(after)
    }

    /// O laço fechou e nada mais pode ter linha. Só é solução se ele passa direito por todas as pérolas.
    private mutating func close() {
        for edge in marks.indices where marks[edge] == .open { marks[edge] = .blank }
        undecided = 0
        queue.removeAll(keepingCapacity: true)
        if let pearl = brokenPearl { broken = .pearl(pearl) } else { isComplete = true }
    }

    mutating func apply(_ step: PearlStep) {
        for (edge, isLine) in step.changes { set(edge, isLine: isLine) }
    }

    // MARK: Fácil: uma pérola, uma casa ou um caminho

    private func openEdges(at cell: Int) -> [Int] {
        (cell * 4 ..< cell * 4 + 4).lazy.map { constraints.cellEdges[$0] }.filter { $0 >= 0 && marks[$0] == .open }
    }

    /// `true` se os traços abertos têm linha, `false` se ficam vazios, `nil` se ainda não se sabe.
    /// Uma casa tem zero ou duas linhas.
    private func conclusion(for cell: Int) -> Bool? {
        let (lines, open) = (cellLines[cell], cellOpen[cell])
        guard open > 0 else { return nil }
        return lines == 2 ? false : open == 1 ? lines == 1 : nil
    }

    private func isBroken(_ cell: Int) -> Bool { cellLines[cell] > 2 || cellLines[cell] == 1 && cellOpen[cell] == 0 }

    /// A primeira pérola por onde o laço não tem mais como passar.
    private var brokenPearl: Int? {
        constraints.pearls.indices.first { constraints.commonPassage(at: $0, isWide: false, marks) == nil }
    }

    /// Se o traço liga as duas pontas do mesmo caminho e isso deixaria algo de fora.
    /// Se nada ficasse de fora poderia ser uma solução, e então não se conclui nada.
    private func wouldCloseEarly(_ edge: Int) -> Bool {
        let (a, b) = (constraints.edgeCells[edge * 2], constraints.edgeCells[edge * 2 + 1])
        guard marks[edge] == .open, cellLines[a] == 1, cellLines[b] == 1, farEnd[a] == b else { return false }
        return pathCount > 1 || unmetPearls > 0
    }

    /// Aplica todas as conclusões diretas. Devolve `false` se achou um absurdo.
    mutating func propagate() -> Bool {
        var next = 0
        while broken == nil, !isComplete {
            if next < queue.count {
                let item = queue[next]
                next += 1
                if item < 0 {
                    guard let passage = constraints.commonPassage(at: ~item, isWide: false, marks) else {
                        broken = .pearl(~item)
                        break
                    }
                    let changes = constraints.changes(passage, at: ~item)
                    if !changes.isEmpty { chainLength += 1 }
                    for (edge, isLine) in changes where broken == nil && !isComplete { set(edge, isLine: isLine) }
                } else if isBroken(item) {
                    broken = .cell(item)
                } else if let isLine = conclusion(for: item) {
                    chainLength += 1
                    for edge in openEdges(at: item) where broken == nil && !isComplete { set(edge, isLine: isLine) }
                }
                continue
            }
            guard hasNewLines else { break }
            hasNewLines = false
            for edge in marks.indices where wouldCloseEarly(edge) {
                chainLength += 1
                set(edge, isLine: false)
            }
        }
        queue.removeAll(keepingCapacity: true)
        checkRoom()
        return broken == nil
    }

    /// Tudo vazio não é solução.
    private mutating func checkRoom() {
        if broken == nil, undecided == 0, !isComplete { broken = .nothingLeft }
    }

    /// Procura qualquer absurdo já visível, sem deduzir nada.
    mutating func check() {
        guard broken == nil, !isComplete else { return }
        if let pearl = brokenPearl {
            broken = .pearl(pearl)
        } else if let cell = cellLines.indices.first(where: isBroken) {
            broken = .cell(cell)
        } else {
            checkRoom()
        }
    }

    // MARK: Uma pérola, ou uma pérola e as casas vizinhas

    private func pearlChanges(_ cell: Int, isWide: Bool) -> [(edge: Int, isLine: Bool)] {
        constraints.commonPassage(at: cell, isWide: isWide, marks).map { constraints.changes($0, at: cell) } ?? []
    }

    /// Prefere as pérolas que mostram alguma linha.
    private func pearlStep(isWide: Bool, needsLine: Bool) -> PearlStep? {
        for cell in constraints.pearls.indices where constraints.pearls[cell] != nil {
            let changes = pearlChanges(cell, isWide: isWide)
            if changes.contains(where: { $0.isLine || !needsLine }) {
                return PearlStep(technique: isWide ? .pearlAndNeighbors : .pearl, changes: changes, pearl: cell)
            }
        }
        return nil
    }

    // MARK: Difícil: uma suposição e suas consequências diretas

    /// Supõe um valor para o traço. Se isso leva a um absurdo, vale o contrário.
    private func refute(_ edge: Int, isLine: Bool) -> PearlPosition? {
        var trial = self
        trial.chainLength = 0
        trial.set(edge, isLine: isLine)
        return trial.propagate() ? nil : trial
    }

    private func refutationStep() -> PearlStep? {
        var best: (edge: Int, isLine: Bool, trial: PearlPosition)?
        for edge in marks.indices where marks[edge] == .open {
            for isLine in [true, false] {
                guard let trial = refute(edge, isLine: isLine), trial.chainLength < best?.trial.chainLength ?? .max
                else { continue }
                best = (edge, isLine, trial)
            }
        }
        return best.map { edge, isLine, trial in
            var step = PearlStep(technique: .refuted, changes: [(edge, !isLine)])
            switch trial.broken! {
            case .pearl(let pearl): step.pearl = pearl
            case .cell(let cell): step.cells = [cell]
            case .loop(let last): step.path = trial.path(closedBy: last)
            case .nothingLeft: break
            }
            return step
        }
    }

    /// As linhas entre as duas pontas de um traço, sem contar com ele.
    private func path(closedBy edge: Int) -> [Int] {
        var path: [Int] = []
        var (cell, last) = (constraints.edgeCells[edge * 2], edge)
        while true {
            let next = (0..<4).lazy.map { constraints.cellEdges[cell * 4 + $0] }
                .first { $0 >= 0 && $0 != last && marks[$0] == .line }
            guard let next, next != edge else { return path }
            path.append(next)
            let (a, b) = (constraints.edgeCells[next * 2], constraints.edgeCells[next * 2 + 1])
            (cell, last) = (a == cell ? b : a, next)
        }
    }

    // MARK: Uso

    /// A próxima conclusão, sempre pela técnica mais simples. Traços vazios que saem do mesmo argumento vêm todos
    /// juntos, porque são muitos e pouco interessantes.
    func nextStep(upTo difficulty: PearlDifficulty) -> PearlStep? {
        let cells = cellLines.indices
        if let step = pearlStep(isWide: false, needsLine: true) { return step }
        if let cell = cells.first(where: { conclusion(for: $0) == true }) {
            return PearlStep(technique: .lineContinues, changes: openEdges(at: cell).map { ($0, true) }, cells: [cell])
        }
        func blanks(_ cells: [Int]) -> [(edge: Int, isLine: Bool)] {
            Set(cells.flatMap(openEdges)).sorted().map { ($0, false) }
        }
        let full = cells.filter { cellLines[$0] == 2 && cellOpen[$0] > 0 }
        if !full.isEmpty { return PearlStep(technique: .cellComplete, changes: blanks(full), cells: full) }
        let dead = cells.filter { conclusion(for: $0) == false }
        if !dead.isEmpty { return PearlStep(technique: .deadEnd, changes: blanks(dead), cells: dead) }
        if let step = pearlStep(isWide: false, needsLine: false) { return step }
        if let edge = marks.indices.first(where: wouldCloseEarly) {
            return PearlStep(technique: .wouldCloseLoop, changes: [(edge, false)], path: path(closedBy: edge))
        }
        guard difficulty >= .medium else { return nil }
        if let step = pearlStep(isWide: true, needsLine: true) ?? pearlStep(isWide: true, needsLine: false) { return step }
        return difficulty >= .hard ? refutationStep() : nil
    }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que repetir `nextStep`, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    mutating func deduceAll(upTo difficulty: PearlDifficulty) -> Bool {
        guard propagate() else { return false }
        while !isComplete, difficulty >= .medium {
            var isStuck = true
            for cell in constraints.pearls.indices where !isComplete && constraints.pearls[cell] != nil {
                let changes = pearlChanges(cell, isWide: true)
                guard !changes.isEmpty else { continue }
                isStuck = false
                for (edge, isLine) in changes { set(edge, isLine: isLine) }
                guard propagate() else { return false }
            }
            if !isStuck { continue }
            guard difficulty >= .hard else { break }
            let before = undecided
            guard refuteAll() else { return false }
            if undecided == before { break }
        }
        return true
    }

    /// Passa uma vez por todos os traços abertos, supondo linha e vazio em cada um.
    /// Devolve `false` se achou um absurdo que não depende de suposição.
    mutating func refuteAll() -> Bool {
        for edge in marks.indices where marks[edge] == .open {
            let isLine: Bool
            if refute(edge, isLine: true) != nil {
                isLine = false
            } else if refute(edge, isLine: false) != nil {
                isLine = true
            } else {
                continue
            }
            set(edge, isLine: isLine)
            guard propagate() else { return false }
        }
        return true
    }

    /// Um bom traço para dividir a busca: a continuação de um caminho ou, sem nenhum, uma saída de uma pérola.
    var branchingEdge: Int? {
        let ends = cellLines.indices.filter { cellLines[$0] == 1 && cellOpen[$0] > 0 }
        if let end = ends.min(by: { cellOpen[$0] < cellOpen[$1] }) { return openEdges(at: end).first }
        let pearls = constraints.pearls.indices.filter { constraints.pearls[$0] != nil && cellOpen[$0] > 0 }
        if let cell = pearls.min(by: { cellOpen[$0] < cellOpen[$1] }) { return openEdges(at: cell).first }
        return marks.firstIndex(of: .open)
    }
}
