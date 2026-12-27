import GraphKit
import SuiteCore

// O raciocínio do solucionador.
//
// Para cada casa guarda-se em que posições a peça ainda pode estar. Se todas elas têm um braço para um
// lado, há ligação ali; se nenhuma tem, não há. O que se sabe de um lado vale para a vizinha.
// Além de encaixar, a rede não pode fechar circuitos nem deixar um grupo isolado.

/// As posições possíveis de uma peça: o bit `p` ligado quer dizer que a posição de `rawValue` `p` é possível.
struct NetChoices: Equatable, Sendable {
    private(set) var bits: UInt16

    init(_ pieces: [NetPiece]) { bits = pieces.reduce(0) { $0 | 1 << UInt16($1.rawValue) } }

    var count: Int { bits.nonzeroBitCount }
    var isEmpty: Bool { bits == 0 }
    /// A posição certa, se só resta uma.
    var only: NetPiece? { count == 1 ? NetPiece(rawValue: UInt8(bits.trailingZeroBitCount)) : nil }

    var pieces: [NetPiece] { (0..<16).filter { bits >> UInt16($0) & 1 == 1 }.map { NetPiece(rawValue: UInt8($0)) } }

    /// Posições com um braço para cada direção, na ordem de `GridDirection.rawValue`.
    private static let reaching: [UInt16] = (0..<4).map { d in
        (0..<16).reduce(0) { $0 | ($1 >> d & 1 == 1 ? 1 << UInt16($1) : 0) }
    }

    func canReach(_ direction: Int) -> Bool { bits & Self.reaching[direction] != 0 }
    func mustReach(_ direction: Int) -> Bool { bits & ~Self.reaching[direction] == 0 }

    mutating func require(_ direction: Int) { bits &= Self.reaching[direction] }
    mutating func forbid(_ direction: Int) { bits &= ~Self.reaching[direction] }
    mutating func remove(_ piece: NetPiece) { bits &= ~(1 << UInt16(piece.rawValue)) }
}

/// Uma conclusão com índices lineares: as posições que sobram para uma peça.
struct NetStep {
    var technique: NetTechnique
    var cell: Int
    var choices: NetChoices
    /// Casas que justificam a conclusão.
    var evidence: [Int]
}

struct NetPosition: Sendable {
    let size: GridSize
    /// Vizinha de cada casa em cada direção, ou -1 na borda: `neighbors[casa * 4 + direção]`.
    private let neighbors: [Int]
    private(set) var choices: [NetChoices]
    /// O que se sabe de cada lado de cada casa, com a mesma numeração. `nil` se ainda não se sabe.
    private var sides: [Bool?]
    /// Casas com ligação certa entre si.
    private var links: DisjointSets
    private(set) var undecided: Int
    /// Casas que mostram por que a posição ficou impossível.
    private(set) var broken: [Int]?
    private(set) var chainLength = 0
    /// Casas que mudaram, ou cujas vizinhas mudaram.
    private var queue: [Int]

    init(_ board: NetBoard) {
        size = board.size
        neighbors = board.size.points.flatMap { cell in
            GridDirection.allCases.map { direction in
                let next = cell.moved(direction)
                return board.size.contains(next) ? board.size.index(next) : -1
            }
        }
        choices = board.kinds.map { NetChoices($0.positions) }
        sides = neighbors.map { $0 < 0 ? false : nil }
        links = DisjointSets(count: size.count)
        undecided = choices.count { $0.count > 1 }
        queue = Array(choices.indices)
    }

    /// Sem absurdo e com todas as peças decididas, elas formam uma solução.
    var isComplete: Bool { undecided == 0 }

    // MARK: Fatos

    /// Reduz as posições possíveis de uma peça e avisa as vizinhas do que ficou certo.
    mutating func restrict(_ cell: Int, to remaining: NetChoices) {
        if choices[cell].count > 1, remaining.count <= 1 { undecided -= 1 }
        choices[cell] = remaining
        guard !remaining.isEmpty else {
            broken = broken ?? [cell]
            return
        }
        settleSides(of: cell)
    }

    private mutating func settleSides(of cell: Int) {
        for direction in 0..<4 where sides[cell * 4 + direction] == nil {
            let isLink: Bool
            if choices[cell].mustReach(direction) { isLink = true }
            else if !choices[cell].canReach(direction) { isLink = false }
            else { continue }
            let other = neighbors[cell * 4 + direction]
            sides[cell * 4 + direction] = isLink
            sides[other * 4 + (direction + 2) % 4] = isLink
            queue.append(other)
            if isLink, !links.join(cell, other), broken == nil { broken = group(of: cell) }
        }
    }

    // MARK: Fácil: a borda e as vizinhas

    /// Tira as posições que não combinam com o que já se sabe dos lados.
    private func sideStep(at cell: Int) -> NetStep? {
        var remaining = choices[cell]
        for direction in 0..<4 {
            switch sides[cell * 4 + direction] {
            case true?: remaining.require(direction)
            case false?: remaining.forbid(direction)
            case nil: break
            }
        }
        guard remaining != choices[cell] else { return nil }
        let evidence = (0..<4).filter { sides[cell * 4 + $0] != nil }.map { neighbors[cell * 4 + $0] }.filter { $0 >= 0 }
        return NetStep(technique: .sides, cell: cell, choices: remaining, evidence: evidence)
    }

    /// Aplica todas as conclusões diretas. Devolve `false` se achou um absurdo.
    mutating func propagate() -> Bool {
        var next = 0
        while broken == nil, next < queue.count {
            let cell = queue[next]
            next += 1
            // No começo da partida os lados de uma peça ainda não foram anunciados.
            settleSides(of: cell)
            if broken == nil, let step = sideStep(at: cell) {
                restrict(cell, to: step.choices)
                chainLength += 1
            }
        }
        queue.removeAll(keepingCapacity: true)
        if broken == nil { broken = isolatedGroup() }
        return broken == nil
    }

    // MARK: Grupos

    private func group(of cell: Int) -> [Int] { choices.indices.filter { links.areJoined($0, cell) } }

    /// Quantos lados em aberto há no grupo de cada casa, guardados na posição da raiz.
    private func openSides() -> [Int] {
        var open = Array(repeating: 0, count: choices.count)
        for side in sides.indices where sides[side] == nil { open[links.root(of: side / 4)] += 1 }
        return open
    }

    /// Um grupo sem saída, se nem todas as casas estão nele.
    private func isolatedGroup() -> [Int]? {
        let open = openSides()
        return choices.indices.first { links.root(of: $0) == $0 && open[$0] == 0 && links.size(of: $0) < choices.count }
            .map(group)
    }

    // MARK: Médio: circuitos e grupos isolados

    /// Tira as posições que, com a resposta das vizinhas, fechariam um circuito ou um grupo sem saída.
    private func groupStep(at cell: Int, _ open: [Int]) -> NetStep? {
        guard choices[cell].count > 1 else { return nil }
        let home = links.root(of: cell)
        var remaining = choices[cell]
        var evidence: Set<Int> = []
        var closesLoop = false
        for piece in choices[cell].pieces {
            var roots = [home]
            var closes = false
            for direction in 0..<4 where piece.rawValue >> direction & 1 == 1 && sides[cell * 4 + direction] == nil {
                let root = links.root(of: neighbors[cell * 4 + direction])
                if roots.contains(root) { closes = true } else { roots.append(root) }
            }
            // As saídas que restam em cada grupo tocado. Os lados desta casa ficam todos decididos, e cada
            // vizinha perde também os lados que a resposta obriga a fechar: uma ponta ligada aqui não sai mais.
            var exits = open
            exits[home] -= (0..<4).count { sides[cell * 4 + $0] == nil }
            for direction in 0..<4 where sides[cell * 4 + direction] == nil {
                let other = neighbors[cell * 4 + direction]
                let back = (direction + 2) % 4
                var answer = choices[other]
                if piece.rawValue >> direction & 1 == 1 { answer.require(back) } else { answer.forbid(back) }
                let closed = (0..<4).count { sides[other * 4 + $0] == nil && ($0 == back || !answer.canReach($0)) }
                exits[links.root(of: other)] -= closed
            }
            var sealed: [Int] = []
            if roots.reduce(0, { $0 + exits[$1] }) == 0, roots.reduce(0, { $0 + links.size(of: $1) }) < choices.count {
                sealed = roots
            }
            for direction in 0..<4 where sides[cell * 4 + direction] == nil {
                let root = links.root(of: neighbors[cell * 4 + direction])
                if !roots.contains(root), exits[root] == 0, !sealed.contains(root) { sealed.append(root) }
            }
            guard closes || !sealed.isEmpty else { continue }
            remaining.remove(piece)
            closesLoop = closesLoop || closes
            for root in closes ? roots : sealed { evidence.formUnion(group(of: root)) }
        }
        guard remaining != choices[cell] else { return nil }
        evidence.remove(cell)
        return NetStep(
            technique: closesLoop ? .wouldCloseLoop : .wouldIsolate, cell: cell, choices: remaining,
            evidence: evidence.sorted())
    }

    private func firstGroupStep() -> NetStep? {
        let open = openSides()
        return choices.indices.lazy.compactMap { groupStep(at: $0, open) }.first
    }

    // MARK: Difícil: uma suposição e suas consequências diretas

    private func refute(_ piece: NetPiece, at cell: Int) -> (step: NetStep, chainLength: Int)? {
        var trial = self
        trial.chainLength = 0
        trial.restrict(cell, to: NetChoices([piece]))
        guard !trial.propagate(), let broken = trial.broken else { return nil }
        var remaining = choices[cell]
        remaining.remove(piece)
        return (NetStep(technique: .refuted, cell: cell, choices: remaining, evidence: broken), trial.chainLength)
    }

    /// A suposição de cadeia mais curta, a mais fácil de acompanhar.
    private func shortestRefutation() -> NetStep? {
        var best: (step: NetStep, chainLength: Int)?
        for cell in choices.indices where choices[cell].count > 1 {
            for piece in choices[cell].pieces {
                if let found = refute(piece, at: cell), found.chainLength < best?.chainLength ?? .max { best = found }
            }
        }
        return best?.step
    }

    // MARK: Uso

    /// A próxima conclusão, sempre pela técnica mais simples.
    func nextStep(upTo difficulty: NetDifficulty) -> NetStep? {
        if let step = choices.indices.lazy.compactMap(sideStep).first { return step }
        if difficulty >= .medium, let step = firstGroupStep() { return step }
        return difficulty >= .hard ? shortestRefutation() : nil
    }

    /// Aplica um passo sem seguir as consequências. Antes do primeiro, chame `announce`.
    mutating func apply(_ step: NetStep) { restrict(step.cell, to: step.choices) }

    /// Registra o que as peças já dizem sozinhas dos seus lados, antes de qualquer dedução.
    mutating func announce() {
        for cell in choices.indices { settleSides(of: cell) }
        checkGroups()
    }

    mutating func checkGroups() { if broken == nil { broken = isolatedGroup() } }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que repetir `nextStep`, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    mutating func deduceAll(upTo difficulty: NetDifficulty) -> Bool {
        guard propagate() else { return false }
        while !isComplete, difficulty >= .medium {
            if let step = firstGroupStep() {
                apply(step)
                guard propagate() else { return false }
                continue
            }
            guard difficulty >= .hard else { break }
            let before = choices
            for cell in choices.indices {
                for piece in choices[cell].pieces where choices[cell].count > 1 && choices[cell].pieces.contains(piece) {
                    guard let found = refute(piece, at: cell) else { continue }
                    apply(found.step)
                    guard propagate() else { return false }
                }
            }
            if choices == before { break }
        }
        return true
    }
}
