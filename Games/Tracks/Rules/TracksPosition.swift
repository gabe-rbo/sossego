import GraphKit
import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum TracksTechnique: CaseIterable, Sendable {
    /// A casa já tem os dois trilhos.
    case cellComplete
    /// O trilho da casa só tem dois caminhos possíveis.
    case cellNeedsBoth
    /// A casa tem menos de dois caminhos livres.
    case deadEnd
    /// A fileira já tem todas as casas com trilho.
    case lineComplete
    /// A fileira precisa de todas as casas que restam.
    case lineNeedsAll
    /// Fecharia um círculo.
    case loop
    /// Falta uma casa só na fileira, então duas vazias não podem se ligar.
    case lineLastOne
    /// Ligaria a entrada à saída cedo demais.
    case earlyArrival
    /// Supor um trilho, ou a falta dele, leva a um absurdo.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: TracksDifficulty {
        switch self {
        case .cellComplete, .cellNeedsBoth, .deadEnd, .lineComplete, .lineNeedsAll, .loop: .easy
        case .lineLastOne, .earlyArrival: .medium
        case .refuted: .hard
        }
    }
}

/// Um absurdo. As casas são índices lineares.
public enum TracksBreak: Equatable, Sendable {
    /// O número da fileira não pode mais ser cumprido.
    case line(Int)
    /// A casa teria mais de dois trilhos.
    case fork(Int)
    /// O trilho acabaria na casa.
    case stop(Int)
    case loop([Int])
    /// A casa, ou a passagem, teria de ter e não ter trilho.
    case clash([Int])
}

/// Uma conclusão justificada.
public struct TracksStep: Equatable, Sendable {
    public let technique: TracksTechnique
    public let changes: [TracksMove.Change]
    /// A fileira que justifica: primeiro as linhas, depois as colunas.
    public var line: Int?
    /// As casas que justificam.
    public var evidence: [Int] = []
    /// O que a suposição contrária quebraria.
    public var absurdity: TracksBreak?
}

/// O que se sabe em um momento do raciocínio. Os índices são os de `TracksState.marks`.
struct TracksPosition: Sendable {
    /// O que não muda durante o raciocínio.
    final class Structure: Sendable {
        let board: TracksBoard
        let edgeCount: Int
        /// As duas casas de cada passagem.
        let ends: [(Int, Int)]
        /// As passagens de cada casa.
        let around: [[Int]]
        /// Quantas vezes a linha cruza a borda em cada casa.
        let gates: [Int]
        let lines: [[Int]]
        /// Por fileira, as passagens entre duas casas dela.
        let inside: [[Int]]
        let entry: Int
        let exit: Int
        let total: Int

        init(_ board: TracksBoard) {
            self.board = board
            edgeCount = board.edgeCount
            ends = (0..<board.edgeCount).map { (board.size.index(board.ends(of: $0).0), board.size.index(board.ends(of: $0).1)) }
            around = board.size.points.map(board.edges(around:))
            entry = board.size.index(board.entry)
            exit = board.size.index(board.exit)
            gates = board.size.points.map { ($0 == board.entry ? 1 : 0) + ($0 == board.exit ? 1 : 0) }
            lines = (0..<board.lineCount).map(board.cells(ofLine:))
            inside = lines.enumerated().map { line, cells in
                cells.dropLast().map { board.edge(from: board.size.point($0), line < board.size.rows ? .right : .down)! }
            }
            total = board.rowClues.reduce(0, +)
        }
    }

    let structure: Structure
    private(set) var marks: [TracksMark]
    /// Quantas passagens e casas ainda estão em aberto.
    private(set) var openCount: Int
    private(set) var broken: TracksBreak?
    /// Passos dados por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0
    /// As casas já ligadas por trilhos.
    private var chains: DisjointSets

    init(_ structure: Structure) {
        self.structure = structure
        marks = Array(repeating: .empty, count: structure.edgeCount + structure.board.size.count)
        openCount = marks.count
        chains = DisjointSets(count: structure.board.size.count)
        var changes = TracksState.printed(on: structure.board).enumerated().compactMap { place, mark in
            mark.map { TracksMove.Change(place: place, mark: $0) }
        }
        changes += [structure.entry, structure.exit].map { .init(place: structure.edgeCount + $0, mark: .track) }
        apply(changes)
    }

    var isComplete: Bool { openCount == 0 && broken == nil }
    /// As passagens em aberto.
    var openEdges: Int { marks[..<structure.edgeCount].count { $0 == .empty } }

    private func note(_ cell: Int) -> TracksMark { marks[structure.edgeCount + cell] }
    private func chain(of cell: Int) -> [Int] {
        structure.around.indices.filter { chains.areJoined($0, cell) }
    }

    // MARK: Fatos

    mutating func apply(_ changes: [TracksMove.Change]) { for change in changes where broken == nil { set(change.place, change.mark) } }

    private mutating func set(_ place: Int, _ mark: TracksMark) {
        guard marks[place] != mark, broken == nil else { return }
        let isEdge = place < structure.edgeCount
        let cells = isEdge ? [structure.ends[place].0, structure.ends[place].1] : [place - structure.edgeCount]
        guard marks[place] == .empty else {
            broken = .clash(cells)
            return
        }
        marks[place] = mark
        openCount -= 1
        if isEdge, mark == .track {
            guard chains.join(cells[0], cells[1]) else {
                broken = .loop(chain(of: cells[0]))
                return
            }
            // Um trilho põe as duas casas na linha.
            for cell in cells { set(structure.edgeCount + cell, .track) }
        } else if !isEdge, mark == .blocked {
            // Nada passa por uma casa sem trilho.
            for edge in structure.around[cells[0]] { set(edge, .blocked) }
        }
    }

    // MARK: Regras

    private mutating func cellSteps() -> [TracksStep] {
        var steps: [TracksStep] = []
        for (cell, edges) in structure.around.enumerated() {
            let laid = structure.gates[cell] + edges.count { marks[$0] == .track }
            let free = edges.filter { marks[$0] == .empty }
            guard laid <= 2 else {
                broken = .fork(cell)
                return []
            }
            switch note(cell) {
            case .blocked: break
            case .empty:
                if free.count < 2 {
                    steps.append(TracksStep(technique: .deadEnd, changes: [.init(place: structure.edgeCount + cell, mark: .blocked)]))
                }
            case .track:
                guard laid + free.count >= 2 else {
                    broken = .stop(cell)
                    return []
                }
                if free.isEmpty { continue }
                if laid == 2 {
                    steps.append(TracksStep(
                        technique: .cellComplete, changes: free.map { .init(place: $0, mark: .blocked) }, evidence: [cell]))
                } else if laid + free.count == 2 {
                    steps.append(TracksStep(
                        technique: .cellNeedsBoth, changes: free.map { .init(place: $0, mark: .track) }, evidence: [cell]))
                }
            }
        }
        return steps
    }

    private mutating func lineSteps() -> [TracksStep] {
        var steps: [TracksStep] = []
        for (line, cells) in structure.lines.enumerated() {
            let clue = structure.board.clue(ofLine: line)
            let tracks = cells.count { note($0) == .track }, free = cells.filter { note($0) == .empty }
            guard tracks <= clue, tracks + free.count >= clue else {
                broken = .line(line)
                return []
            }
            guard !free.isEmpty, tracks == clue || tracks + free.count == clue else { continue }
            let isFull = tracks == clue
            steps.append(TracksStep(
                technique: isFull ? .lineComplete : .lineNeedsAll,
                changes: free.map { .init(place: structure.edgeCount + $0, mark: isFull ? .blocked : .track) }, line: line))
        }
        return steps
    }

    private func loopSteps() -> [TracksStep] {
        (0..<structure.edgeCount).compactMap { edge in
            let (a, b) = structure.ends[edge]
            guard marks[edge] == .empty, chains.areJoined(a, b) else { return nil }
            return TracksStep(technique: .loop, changes: [.init(place: edge, mark: .blocked)], evidence: chain(of: a))
        }
    }

    private func globalSteps() -> [TracksStep] {
        var steps: [TracksStep] = []
        for (line, cells) in structure.lines.enumerated()
        where structure.board.clue(ofLine: line) - cells.count(where: { note($0) == .track }) == 1 {
            let edges = structure.inside[line].filter { edge in
                marks[edge] == .empty && note(structure.ends[edge].0) == .empty && note(structure.ends[edge].1) == .empty
            }
            if !edges.isEmpty {
                steps.append(TracksStep(technique: .lineLastOne, changes: edges.map { .init(place: $0, mark: .blocked) }, line: line))
            }
        }
        let (entry, exit) = (chains.root(of: structure.entry), chains.root(of: structure.exit))
        if entry != exit, chains.size(of: entry) + chains.size(of: exit) < structure.total {
            let edges = (0..<structure.edgeCount).filter { edge in
                let ends = (chains.root(of: structure.ends[edge].0), chains.root(of: structure.ends[edge].1))
                return marks[edge] == .empty && (ends == (entry, exit) || ends == (exit, entry))
            }
            if !edges.isEmpty {
                steps.append(TracksStep(technique: .earlyArrival, changes: edges.map { .init(place: $0, mark: .blocked) }))
            }
        }
        return steps
    }

    // MARK: Raciocínio

    /// Tudo o que uma regra conclui agora. Um absurdo fica em `broken`.
    private mutating func steps(_ rule: Int) -> [TracksStep] {
        switch rule {
        case 0: cellSteps()
        case 1: lineSteps()
        case 2: loopSteps()
        default: globalSteps()
        }
    }

    /// Repete as regras fáceis. Devolve `false` se achou um absurdo.
    mutating func propagate() -> Bool {
        var changed = true
        while changed, broken == nil {
            changed = false
            for rule in 0..<3 where broken == nil {
                for step in steps(rule) where broken == nil {
                    apply(step.changes)
                    chainLength += 1
                    changed = true
                }
            }
        }
        return broken == nil
    }

    private func refute(_ mark: TracksMark, at place: Int) -> (step: TracksStep, chainLength: Int)? {
        var trial = self
        trial.chainLength = 0
        trial.set(place, mark)
        guard trial.broken != nil || !trial.propagate() else { return nil }
        return (TracksStep(
            technique: .refuted, changes: [.init(place: place, mark: mark == .track ? .blocked : .track)],
            absurdity: trial.broken), trial.chainLength)
    }

    /// A suposição de cadeia mais curta, a mais fácil de acompanhar.
    private func shortestRefutation() -> TracksStep? {
        var best: (step: TracksStep, chainLength: Int)?
        for place in marks.indices where marks[place] == .empty {
            for mark in [TracksMark.track, .blocked] {
                if let refutation = refute(mark, at: place), refutation.chainLength < best?.chainLength ?? .max { best = refutation }
            }
        }
        return best?.step
    }

    /// Todas as suposições que levam a um absurdo, cada uma já com o que as outras ensinaram.
    /// Devolve `false` se nenhuma ensinou nada.
    private mutating func refuteAll() -> Bool {
        var changed = false
        for place in marks.indices {
            for mark in [TracksMark.track, .blocked] where marks[place] == .empty && broken == nil {
                guard let refutation = refute(mark, at: place) else { continue }
                apply(refutation.step.changes)
                _ = propagate()
                changed = true
            }
        }
        return changed
    }

    /// A próxima conclusão, sempre pela técnica mais simples. Pode descobrir um absurdo, que fica em `broken`.
    mutating func nextStep(upTo difficulty: TracksDifficulty) -> TracksStep? {
        // Mesmo com tudo decidido, as regras ainda conferem se nada foi quebrado.
        guard broken == nil else { return nil }
        for rule in 0..<(difficulty >= .medium ? 4 : 3) {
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
    mutating func deduceAll(upTo difficulty: TracksDifficulty) -> Bool {
        while propagate() {
            guard openCount > 0, difficulty >= .medium else { return true }
            let steps = steps(3)
            if steps.isEmpty, difficulty < .hard || !refuteAll() { return true }
            for step in steps where broken == nil { apply(step.changes) }
        }
        return false
    }

    /// Uma passagem em aberto em uma casa com trilho e poucos caminhos, para dividir a busca.
    var branchingEdge: Int? {
        structure.around.indices.filter { note($0) == .track }
            .map { cell in structure.around[cell].filter { marks[$0] == .empty } }.filter { !$0.isEmpty }
            .min { $0.count < $1.count }?.first
            ?? (0..<structure.edgeCount).first { marks[$0] == .empty }
    }
}
