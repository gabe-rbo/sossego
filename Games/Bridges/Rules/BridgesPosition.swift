import GraphKit
import SuiteCore

// O raciocínio do solucionador.
//
// Para cada ligação guarda-se o mínimo e o máximo de pontes possíveis. A soma dos mínimos de uma ilha não
// pode passar do número dela, nem a soma dos máximos ficar abaixo. Uma ligação com ponte certa fecha as que
// a cruzam, e nenhum grupo de ilhas pode ficar sem saída.

/// O que não muda durante o raciocínio. Ilhas e ligações são índices.
struct BridgesConstraints: Sendable {
    let islands: [GridPoint]
    let counts: [Int]
    /// As duas ilhas de cada ligação.
    let ends: [(a: Int, b: Int)]
    let links: [[Int]]
    let crossings: [[Int]]

    init(_ board: BridgesBoard) {
        let indices = Dictionary(uniqueKeysWithValues: board.islands.enumerated().map { ($1, $0) })
        islands = board.islands
        counts = board.islands.map { board.count(at: $0)! }
        ends = board.links.map { (indices[$0.start]!, indices[$0.end]!) }
        links = board.islands.map(board.links)
        crossings = board.crossings
    }
}

/// Uma conclusão: novos limites para algumas ligações.
struct BridgesStep {
    var technique: BridgesTechnique
    var limits: [(link: Int, range: ClosedRange<Int>)]
    /// Ilhas que justificam a conclusão.
    var evidence: [Int]
}

struct BridgesPosition: Sendable {
    enum Break: Sendable {
        case island(Int)
        /// Ilhas de um grupo sem saída.
        case group([Int])
    }

    let constraints: BridgesConstraints
    private(set) var low: [Int]
    private(set) var high: [Int]
    /// Ilhas com ponte certa entre si.
    private var groups: DisjointSets
    private(set) var undecided: Int
    /// A primeira exigência que ficou impossível.
    private(set) var broken: Break?
    /// Conclusões diretas aplicadas por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0
    /// Ilhas que mudaram e precisam ser reexaminadas.
    private var queue: [Int]

    init(_ board: BridgesBoard) {
        constraints = BridgesConstraints(board)
        low = Array(repeating: 0, count: board.links.count)
        high = Array(repeating: BridgesRules.mostBridges, count: board.links.count)
        groups = DisjointSets(count: board.islands.count)
        undecided = low.count
        queue = Array(board.islands.indices)
    }

    /// Sem absurdo e com todas as ligações decididas, `low` é uma solução.
    var isComplete: Bool { undecided == 0 }

    // MARK: Fatos

    /// Aperta os limites de uma ligação. Pontes não se cruzam, então uma ponte certa fecha as que a atravessam.
    mutating func limit(_ link: Int, to range: ClosedRange<Int>) {
        let (newLow, newHigh) = (max(low[link], range.lowerBound), min(high[link], range.upperBound))
        guard newLow != low[link] || newHigh != high[link] else { return }
        let (a, b) = constraints.ends[link]
        guard newLow <= newHigh else {
            broken = broken ?? .island(a)
            return
        }
        let isFirstBridge = low[link] == 0 && newLow > 0
        if low[link] < high[link], newLow == newHigh { undecided -= 1 }
        low[link] = newLow
        high[link] = newHigh
        queue.append(a)
        queue.append(b)
        if isFirstBridge {
            groups.join(a, b)
            for other in constraints.crossings[link] {
                if low[other] > 0 { broken = broken ?? .island(constraints.ends[other].a) } else { limit(other, to: 0...0) }
            }
        }
    }

    mutating func apply(_ step: BridgesStep) {
        for (link, range) in step.limits { limit(link, to: range) }
    }

    // MARK: Fácil: a conta de uma ilha

    private func isBroken(_ island: Int) -> Bool {
        let links = constraints.links[island], count = constraints.counts[island]
        return links.reduce(0) { $0 + low[$1] } > count || links.reduce(0) { $0 + high[$1] } < count
    }

    var hasBrokenConstraint: Bool { broken != nil || constraints.islands.indices.contains(where: isBroken) }

    /// Cada ligação recebe ao menos o que as outras não conseguem dar e no máximo o que elas deixam livre.
    private func countStep(at island: Int) -> BridgesStep? {
        let links = constraints.links[island], count = constraints.counts[island]
        let least = links.reduce(0) { $0 + low[$1] }, most = links.reduce(0) { $0 + high[$1] }
        guard least < most, least <= count, count <= most else { return nil }
        let raised = links.filter { count - (most - high[$0]) > low[$0] }
        if !raised.isEmpty {
            return BridgesStep(
                technique: .islandNeeds, limits: raised.map { ($0, count - (most - high[$0]) ... high[$0]) },
                evidence: [island])
        }
        let lowered = links.filter { count - (least - low[$0]) < high[$0] }
        guard !lowered.isEmpty else { return nil }
        return BridgesStep(
            technique: .islandLimits, limits: lowered.map { ($0, low[$0] ... count - (least - low[$0])) },
            evidence: [island])
    }

    /// Aplica todas as conclusões diretas. Devolve `false` se achou um absurdo.
    mutating func propagate() -> Bool {
        var next = 0
        while broken == nil, next < queue.count {
            let island = queue[next]
            next += 1
            if isBroken(island) {
                broken = .island(island)
            } else if let step = countStep(at: island) {
                apply(step)
                chainLength += 1
                queue.append(island)
            }
        }
        queue.removeAll(keepingCapacity: true)
        if broken == nil { checkGroups() }
        return broken == nil
    }

    // MARK: Médio: grupos sem saída

    private func members(_ root: Int) -> [Int] { constraints.islands.indices.filter { groups.root(of: $0) == root } }

    /// Para cada raiz de grupo, as ligações que ainda podem levar para fora dele.
    private func exits() -> [[Int]] {
        var exits = Array(repeating: [Int](), count: constraints.islands.count)
        for (link, (a, b)) in constraints.ends.enumerated() where high[link] > 0 {
            let (rootA, rootB) = (groups.root(of: a), groups.root(of: b))
            if rootA != rootB {
                exits[rootA].append(link)
                exits[rootB].append(link)
            }
        }
        return exits
    }

    /// Acusa um grupo sem saída, se nem todas as ilhas estão nele.
    mutating func checkGroups() {
        guard broken == nil else { return }
        let exits = exits()
        let sealed = constraints.islands.indices.first {
            groups.root(of: $0) == $0 && exits[$0].isEmpty && groups.size(of: $0) < constraints.islands.count
        }
        if let sealed { broken = .group(members(sealed)) }
    }

    private func groupStep() -> BridgesStep? {
        let total = constraints.islands.count
        for (root, exits) in exits().enumerated() where exits.count == 1 && low[exits[0]] == 0 {
            guard groups.root(of: root) == root, groups.size(of: root) < total else { continue }
            return BridgesStep(technique: .onlyExit, limits: [(exits[0], 1...high[exits[0]])], evidence: members(root))
        }

        /// Quantas pontes ainda faltam em cada grupo, na posição da raiz.
        var need = Array(repeating: 0, count: total)
        for island in constraints.islands.indices {
            need[groups.root(of: island)] +=
                constraints.counts[island] - constraints.links[island].reduce(0) { $0 + low[$1] }
        }
        for (link, (a, b)) in constraints.ends.enumerated() where low[link] < high[link] {
            let roots = Set([groups.root(of: a), groups.root(of: b)])
            guard roots.reduce(0, { $0 + groups.size(of: $1) }) < total else { continue }
            // Cada ponte completa duas unidades. Com `added` a mais, o grupo ficaria cheio e separado.
            let missing = roots.reduce(0) { $0 + need[$1] }
            let added = missing / 2
            guard missing % 2 == 0, added > 0, low[link] + added <= high[link] else { continue }
            return BridgesStep(
                technique: .wouldIsolate, limits: [(link, low[link] ... low[link] + added - 1)],
                evidence: roots.flatMap(members).sorted())
        }
        return nil
    }

    // MARK: Difícil: uma suposição e suas consequências diretas

    /// Supõe um limite para uma ligação. Se isso leva a um absurdo, vale `conclusion`.
    private func refute(
        _ range: ClosedRange<Int>, at link: Int, conclusion: ClosedRange<Int>
    ) -> (step: BridgesStep, chainLength: Int)? {
        var trial = self
        trial.chainLength = 0
        trial.limit(link, to: range)
        guard !trial.propagate(), let broken = trial.broken else { return nil }
        let evidence = switch broken {
        case .island(let island): [island]
        case .group(let members): members
        }
        return (BridgesStep(technique: .refuted, limits: [(link, conclusion)], evidence: evidence), trial.chainLength)
    }

    /// Supõe o mínimo e o máximo da ligação. Os valores do meio saem das duas pontas.
    private func refutations(at link: Int) -> [(step: BridgesStep, chainLength: Int)] {
        let (least, most) = (low[link], high[link])
        guard least < most else { return [] }
        return [
            refute(least...least, at: link, conclusion: least + 1 ... most),
            refute(most...most, at: link, conclusion: least ... most - 1),
        ].compactMap(\.self)
    }

    // MARK: Uso

    /// A próxima conclusão, sempre pela técnica mais simples. Entre as da conta, prefere as que pedem pontes.
    func nextStep(upTo difficulty: BridgesDifficulty) -> BridgesStep? {
        let counts = constraints.islands.indices.lazy.compactMap(countStep)
        if let step = counts.first(where: { $0.technique == .islandNeeds }) ?? counts.first { return step }
        if difficulty >= .medium, let step = groupStep() { return step }
        guard difficulty >= .hard else { return nil }
        // A suposição de cadeia mais curta é a mais fácil de acompanhar.
        return low.indices.flatMap(refutations).min { $0.chainLength < $1.chainLength }?.step
    }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que repetir `nextStep`, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    mutating func deduceAll(upTo difficulty: BridgesDifficulty) -> Bool {
        guard propagate() else { return false }
        while !isComplete, difficulty >= .medium {
            if let step = groupStep() {
                apply(step)
                guard propagate() else { return false }
                continue
            }
            guard difficulty >= .hard else { break }
            var isStuck = true
            for link in low.indices {
                guard let found = refutations(at: link).first else { continue }
                isStuck = false
                apply(found.step)
                guard propagate() else { return false }
            }
            if isStuck { break }
        }
        return true
    }

    /// Uma boa ligação para dividir a busca: da ilha com menos folga entre as que têm algo a decidir.
    var branchingLink: Int? {
        func slack(_ island: Int) -> Int {
            constraints.links[island].reduce(0) { $0 + high[$1] - low[$1] }
        }
        let tightest = constraints.islands.indices.filter { slack($0) > 0 }.min { slack($0) < slack($1) }
        return tightest.flatMap { constraints.links[$0].first { low[$0] < high[$0] } }
    }
}
