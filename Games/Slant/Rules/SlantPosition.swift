import GraphKit
import SuiteCore

// O raciocínio do solucionador.
//
// Há duas exigências: cada canto numerado é tocado por exatamente tantas diagonais, e nenhuma diagonal
// liga dois cantos que já estavam ligados. Para um canto bastam duas contas: `need`, quantas diagonais
// ainda faltam, e quantas casas em volta estão em aberto.

/// As exigências de um tabuleiro. Casas e cantos são índices lineares.
struct SlantConstraints: Sendable {
    struct Neighbor: Sendable {
        let cell: Int
        let touching: SlantSlope
    }

    let size: GridSize
    let corners: GridSize
    /// Casas em volta de cada canto.
    let around: [[Neighbor]]
    /// Os quatro cantos de cada casa: as pontas de `\` e depois as de `/`.
    let ends: [[Int]]
    /// `nil` nos cantos sem número. O gerador apaga números aqui.
    var clues: [Int?]

    init(_ board: SlantBoard) {
        let (size, corners) = (board.size, board.corners)
        self.size = size
        self.corners = corners
        clues = board.clues
        around = corners.points.map { corner in
            board.cells(around: corner).map { Neighbor(cell: size.index($0.cell), touching: $0.touching) }
        }
        ends = size.points.map { cell in
            SlantSlope.allCases.flatMap { slope in
                let (a, b) = SlantBoard.ends(of: slope, in: cell)
                return [corners.index(a), corners.index(b)]
            }
        }
    }

    func ends(of slope: SlantSlope, in cell: Int) -> (Int, Int) {
        slope == .falling ? (ends[cell][0], ends[cell][1]) : (ends[cell][2], ends[cell][3])
    }
}

/// Uma conclusão com índices lineares. `SlantDeduction` é a versão pública.
struct SlantStep {
    var technique: SlantTechnique
    var changes: [(cell: Int, slope: SlantSlope)]
    /// Cantos numerados que justificam a conclusão.
    var corners: [Int] = []
    /// Casas do laço que se fecharia.
    var loop: [Int] = []
}

/// O que já se sabe sobre cada casa, com as deduções possíveis a partir daí.
struct SlantPosition: Sendable {
    enum Break: Sendable {
        case corner(Int)
        /// A diagonal que fechou um laço.
        case loop(cell: Int)
    }

    let constraints: SlantConstraints
    private(set) var facts: [SlantSlope?]
    private var touchCount: [Int]
    private var openCount: [Int]
    private var links: DisjointSets
    private(set) var unknownCount: Int
    /// A primeira exigência que ficou impossível.
    private(set) var broken: Break?
    /// Conclusões diretas aplicadas por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0
    /// Cantos que mudaram e precisam ser reexaminados.
    private var queue: [Int]

    init(_ constraints: SlantConstraints) {
        self.constraints = constraints
        facts = Array(repeating: nil, count: constraints.size.count)
        touchCount = Array(repeating: 0, count: constraints.corners.count)
        openCount = constraints.around.map(\.count)
        links = DisjointSets(count: constraints.corners.count)
        unknownCount = facts.count
        queue = constraints.clues.indices.filter { constraints.clues[$0] != nil }
    }

    /// Sem exigência impossível e sem casas em aberto, `facts` é uma solução.
    var isComplete: Bool { unknownCount == 0 }

    // MARK: Fatos

    mutating func settle(_ cell: Int, _ slope: SlantSlope) {
        precondition(facts[cell] == nil, "Só uma casa em aberto pode receber diagonal.")
        facts[cell] = slope
        unknownCount -= 1
        for i in constraints.ends[cell] {
            openCount[i] -= 1
            if constraints.clues[i] != nil { queue.append(i) }
        }
        let (a, b) = constraints.ends(of: slope, in: cell)
        touchCount[a] += 1
        touchCount[b] += 1
        if !links.join(a, b), broken == nil { broken = .loop(cell: cell) }
    }

    mutating func apply(_ step: SlantStep) {
        for (cell, slope) in step.changes { settle(cell, slope) }
    }

    // MARK: Exigências

    /// Diagonais que ainda faltam em um canto numerado.
    private func need(_ corner: Int) -> Int? { constraints.clues[corner].map { $0 - touchCount[corner] } }

    private func isBroken(_ corner: Int) -> Bool {
        guard let need = need(corner) else { return false }
        return need < 0 || need > openCount[corner]
    }

    var hasBrokenConstraint: Bool { broken != nil || constraints.clues.indices.contains(where: isBroken) }

    private func open(around corner: Int) -> [SlantConstraints.Neighbor] {
        constraints.around[corner].filter { facts[$0.cell] == nil }
    }

    /// Uma boa casa para dividir a busca: ao lado do número com menos casas em aberto.
    var branchingCell: Int? {
        let tightest = constraints.clues.indices
            .filter { constraints.clues[$0] != nil && openCount[$0] > 0 }
            .min { openCount[$0] < openCount[$1] }
        return tightest.map { open(around: $0)[0].cell } ?? facts.firstIndex(of: nil)
    }

    // MARK: Fácil: um número de cada vez, sem fechar laços

    private func clueStep(at corner: Int) -> SlantStep? {
        guard openCount[corner] > 0, let need = need(corner) else { return nil }
        if need == 0 {
            return SlantStep(
                technique: .clueComplete, changes: open(around: corner).map { ($0.cell, $0.touching.opposite) },
                corners: [corner])
        }
        if need == openCount[corner] {
            return SlantStep(
                technique: .clueNeedsAll, changes: open(around: corner).map { ($0.cell, $0.touching) }, corners: [corner])
        }
        return nil
    }

    private func loopSlope(at cell: Int) -> SlantSlope? {
        guard facts[cell] == nil else { return nil }
        return SlantSlope.allCases.first { slope in
            let (a, b) = constraints.ends(of: slope, in: cell)
            return links.areJoined(a, b)
        }
    }

    private func loopStep(at cell: Int) -> SlantStep? {
        loopSlope(at: cell).map { slope in
            SlantStep(
                technique: .wouldCloseLoop, changes: [(cell, slope.opposite)], loop: loop(closedBy: slope, in: cell))
        }
    }

    /// As casas do laço que a diagonal fecha, com ela mesma. Os cantos já precisam estar ligados.
    func loop(closedBy slope: SlantSlope, in cell: Int) -> [Int] {
        let (start, goal) = constraints.ends(of: slope, in: cell)
        var arrival: [Int: (cell: Int, from: Int)] = [:]
        var frontier = [start]
        var next = 0
        while next < frontier.count, arrival[goal] == nil {
            let corner = frontier[next]
            next += 1
            for neighbor in constraints.around[corner]
            where neighbor.cell != cell && facts[neighbor.cell] == neighbor.touching {
                let (a, b) = constraints.ends(of: neighbor.touching, in: neighbor.cell)
                let other = a == corner ? b : a
                guard other != start, arrival[other] == nil else { continue }
                arrival[other] = (neighbor.cell, corner)
                frontier.append(other)
            }
        }
        var cells = [cell]
        var corner = goal
        while corner != start, let step = arrival[corner] {
            cells.append(step.cell)
            corner = step.from
        }
        return cells
    }

    /// Aplica todas as conclusões diretas. Devolve `false` se alguma exigência ficou impossível.
    mutating func propagate() -> Bool {
        var next = 0
        var linksAtLastScan = -1
        while broken == nil {
            if next < queue.count {
                let corner = queue[next]
                next += 1
                if isBroken(corner) {
                    broken = .corner(corner)
                } else if let step = clueStep(at: corner) {
                    apply(step)
                    chainLength += 1
                }
            } else if linksAtLastScan != unknownCount {
                // Cada diagonal nova pode ter ligado cantos em qualquer lugar do tabuleiro.
                linksAtLastScan = unknownCount
                for cell in facts.indices where broken == nil {
                    guard let slope = loopSlope(at: cell) else { continue }
                    settle(cell, slope.opposite)
                    chainLength += 1
                }
            } else {
                queue.removeAll(keepingCapacity: true)
                return true
            }
        }
        return false
    }

    // MARK: Médio: dois números vizinhos

    /// Uma casa entre dois cantos vizinhos sempre toca exatamente um deles. Isso prende as contas dos dois.
    private func pairStep(_ a: Int, _ b: Int) -> SlantStep? {
        guard let needA = need(a), let needB = need(b) else { return nil }
        let openA = open(around: a), openB = open(around: b)
        let shared = openA.filter { mine in openB.contains { $0.cell == mine.cell } }
        guard !shared.isEmpty else { return nil }
        let onlyA = openA.filter { mine in !shared.contains { $0.cell == mine.cell } }
        let onlyB = openB.filter { mine in !shared.contains { $0.cell == mine.cell } }

        /// Quantas das casas divididas podem tocar `a`.
        let options = (0...shared.count).filter { toA in
            (0...onlyA.count).contains(needA - toA) && (0...onlyB.count).contains(needB - (shared.count - toA))
        }
        guard let low = options.first, let high = options.last else { return nil }

        var changes: [(cell: Int, slope: SlantSlope)] = []
        if low == shared.count { changes += shared.map { ($0.cell, $0.touching) } }
        if high == 0 { changes += shared.map { ($0.cell, $0.touching.opposite) } }
        func conclude(_ cells: [SlantConstraints.Neighbor], least: Int, most: Int) {
            if least == cells.count { changes += cells.map { ($0.cell, $0.touching) } }
            else if most == 0 { changes += cells.map { ($0.cell, $0.touching.opposite) } }
        }
        conclude(onlyA, least: needA - high, most: needA - low)
        conclude(onlyB, least: needB - (shared.count - low), most: needB - (shared.count - high))
        guard !changes.isEmpty else { return nil }
        return SlantStep(technique: .neighboringClues, changes: changes, corners: [a, b])
    }

    /// Combina o canto com o vizinho da direita e com o de baixo.
    private func pairStep(at corner: Int) -> SlantStep? {
        guard constraints.clues[corner] != nil else { return nil }
        let columns = constraints.corners.columns
        if corner % columns + 1 < columns, let step = pairStep(corner, corner + 1) { return step }
        return corner + columns < constraints.clues.count ? pairStep(corner, corner + columns) : nil
    }

    // MARK: Difícil: uma suposição e suas consequências diretas

    /// Supõe uma diagonal em uma casa em aberto. Se isso leva a um absurdo, vale a outra.
    private func refute(_ slope: SlantSlope, at cell: Int) -> (step: SlantStep, chainLength: Int)? {
        var trial = self
        trial.chainLength = 0
        trial.settle(cell, slope)
        guard !trial.propagate(), let broken = trial.broken else { return nil }
        var step = SlantStep(technique: .refuted, changes: [(cell, slope.opposite)])
        switch broken {
        case .corner(let corner): step.corners = [corner]
        case .loop(let last): step.loop = trial.loop(closedBy: trial.facts[last]!, in: last)
        }
        return (step, trial.chainLength)
    }

    /// A suposição de cadeia mais curta, a mais fácil de acompanhar.
    private func shortestRefutation() -> SlantStep? {
        var best: (step: SlantStep, chainLength: Int)?
        for cell in facts.indices where facts[cell] == nil {
            for slope in SlantSlope.allCases {
                if let found = refute(slope, at: cell), found.chainLength < best?.chainLength ?? .max { best = found }
            }
        }
        return best?.step
    }

    // MARK: Uso

    /// A próxima conclusão, sempre pela técnica mais simples.
    func nextStep(upTo difficulty: SlantDifficulty) -> SlantStep? {
        if let step = constraints.clues.indices.lazy.compactMap(clueStep).first { return step }
        if let step = facts.indices.lazy.compactMap(loopStep).first { return step }
        if difficulty >= .medium, let step = constraints.clues.indices.lazy.compactMap(pairStep).first { return step }
        return difficulty >= .hard ? shortestRefutation() : nil
    }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que repetir `nextStep`, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    mutating func deduceAll(upTo difficulty: SlantDifficulty) -> Bool {
        guard propagate() else { return false }
        guard difficulty >= .medium else { return true }

        // Percorre em círculo até uma volta inteira sem novidade.
        func sweep(_ count: Int, _ find: (SlantPosition, Int) -> SlantStep?, _ position: inout SlantPosition) -> Bool {
            var (index, idle) = (0, 0)
            while !position.isComplete, idle < count {
                if let step = find(position, index) {
                    position.apply(step)
                    guard position.propagate() else { return false }
                    idle = 0
                } else {
                    idle += 1
                }
                index = (index + 1) % count
            }
            return true
        }
        guard sweep(constraints.clues.count, { $0.pairStep(at: $1) }, &self) else { return false }
        guard difficulty >= .hard else { return true }
        while !isComplete {
            let before = unknownCount
            guard sweep(facts.count, { position, cell in
                guard position.facts[cell] == nil else { return nil }
                return (position.refute(.falling, at: cell) ?? position.refute(.rising, at: cell))?.step
            }, &self), sweep(constraints.clues.count, { $0.pairStep(at: $1) }, &self) else { return false }
            if unknownCount == before { break }
        }
        return true
    }
}
