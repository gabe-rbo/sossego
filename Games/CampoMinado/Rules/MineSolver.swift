/// Tudo o que o jogador enxerga. O raciocínio parte só daqui, nunca das minas.
public struct MineView: Equatable, Sendable {
    public let field: MineField
    public let mineCount: Int
    /// O número de cada casa aberta; `nil` nas fechadas.
    public var numbers: [Int?]

    public init(field: MineField, mineCount: Int, numbers: [Int?]) {
        self.field = field
        self.mineCount = mineCount
        self.numbers = numbers
    }
}

/// Uma conclusão: casas seguras ou casas com mina.
public struct MineStep: Equatable, Sendable {
    public enum Technique: Int, Sendable {
        /// Um número sozinho.
        case count
        /// O total de minas, sozinho.
        case total
        /// Dois números que dividem casas.
        case pair
        /// Um número e o total de minas.
        case pairWithTotal
        /// Uma suposição que leva a um absurdo.
        case supposition

        public var difficulty: MineDifficulty {
            switch self {
            case .count, .total: .easy
            case .pair, .pairWithTotal: .medium
            case .supposition: .hard
            }
        }
    }

    public let technique: Technique
    public let safe: [Int]
    public let mines: [Int]
    /// Os números que justificam a conclusão.
    public let evidence: [Int]
}

/// O que se sabe até agora: os números à mostra e as minas já deduzidas.
struct MineKnowledge {
    var view: MineView
    /// Casas em que já se provou haver mina.
    private(set) var isMine: [Bool]

    init(_ view: MineView) {
        self.view = view
        isMine = Array(repeating: false, count: view.field.count)
    }

    mutating func markMines(_ cells: [Int]) { for i in cells { isMine[i] = true } }

    /// As casas sobre as quais ainda não se sabe nada.
    private var unknown: [Int] { view.numbers.indices.filter { view.numbers[$0] == nil && !isMine[$0] } }

    private struct Constraint {
        var cells: [Int]
        var mines: Int
        /// A casa do número, ou `nil` no total de minas.
        var source: Int?
    }

    private func constraints() -> (local: [Constraint], total: Constraint) {
        var local: [Constraint] = []
        for i in view.numbers.indices {
            guard let number = view.numbers[i] else { continue }
            var cells: [Int] = [], known = 0
            for j in view.field.neighbors(of: i) where view.numbers[j] == nil {
                if isMine[j] { known += 1 } else { cells.append(j) }
            }
            if !cells.isEmpty { local.append(Constraint(cells: cells, mines: number - known, source: i)) }
        }
        let total = Constraint(cells: unknown, mines: view.mineCount - isMine.count { $0 }, source: nil)
        return (local, total)
    }

    /// Todas as conclusões de um número sozinho, de uma vez. Só acelera o gerador: chega ao mesmo lugar
    /// que repetir `nextStep`, sem refazer as contas a cada casa.
    func sweep() -> (safe: [Int], mines: [Int]) {
        var safe: [Int] = [], mines: [Int] = []
        for i in view.numbers.indices {
            guard let number = view.numbers[i] else { continue }
            var known = 0, open = 0
            let around = view.field.neighbors(of: i)
            for j in around where view.numbers[j] == nil {
                if isMine[j] { known += 1 } else { open += 1 }
            }
            guard open > 0, known == number || known + open == number else { continue }
            for j in around where view.numbers[j] == nil && !isMine[j] {
                if known == number { safe.append(j) } else { mines.append(j) }
            }
        }
        return (safe, mines)
    }

    /// A conclusão mais simples disponível, ou `nil` se o nível não basta.
    func nextStep(upTo level: MineDifficulty) -> MineStep? {
        let (local, total) = constraints()
        guard !total.cells.isEmpty else { return nil }
        for c in local {
            if let step = direct(c, .count, [c.source!]) { return step }
        }
        if let step = direct(total, .total, []) { return step }
        guard level >= .medium else { return nil }
        if let step = pairStep(local) { return step }
        if let step = totalPairStep(local, total) { return step }
        guard level >= .hard else { return nil }
        return suppositionStep(local, total)
    }

    private func direct(_ c: Constraint, _ technique: MineStep.Technique, _ evidence: [Int]) -> MineStep? {
        if c.mines == 0 { return MineStep(technique: technique, safe: c.cells, mines: [], evidence: evidence) }
        if c.mines == c.cells.count { return MineStep(technique: technique, safe: [], mines: c.cells, evidence: evidence) }
        return nil
    }

    /// Dois números que dividem casas: quantas minas podem estar na parte comum limita as partes próprias.
    private func pairStep(_ local: [Constraint]) -> MineStep? {
        var touching: [Int: [Int]] = [:]
        for (k, c) in local.enumerated() { for i in c.cells { touching[i, default: []].append(k) } }
        for (a, c) in local.enumerated() {
            var seen: Set<Int> = [a]
            for i in c.cells {
                for b in touching[i] ?? [] where seen.insert(b).inserted {
                    if let step = compare(c, local[b], .pair, [c.source!, local[b].source!]) { return step }
                }
            }
        }
        return nil
    }

    private func totalPairStep(_ local: [Constraint], _ total: Constraint) -> MineStep? {
        for c in local {
            if let step = compare(total, c, .pairWithTotal, [c.source!]) { return step }
        }
        return nil
    }

    /// Conclui sobre as casas de `a` que `b` não vê.
    private func compare(_ a: Constraint, _ b: Constraint, _ technique: MineStep.Technique, _ evidence: [Int]) -> MineStep? {
        let shared = a.cells.filter(b.cells.contains)
        guard !shared.isEmpty else { return nil }
        let own = a.cells.filter { !b.cells.contains($0) }
        guard !own.isEmpty else { return nil }
        let other = b.cells.count - shared.count
        let fewest = max(0, a.mines - own.count, b.mines - other)
        let most = min(shared.count, a.mines, b.mines)
        guard fewest <= most else { return nil }
        if a.mines - fewest == 0 {
            return MineStep(technique: technique, safe: own, mines: [], evidence: evidence)
        }
        if a.mines - most == own.count {
            return MineStep(technique: technique, safe: [], mines: own, evidence: evidence)
        }
        return nil
    }

    private func suppositionStep(_ local: [Constraint], _ total: Constraint) -> MineStep? {
        var touching = Array(repeating: [Int](), count: view.field.count)
        var candidates: [Int] = []
        for (k, c) in local.enumerated() {
            for i in c.cells {
                if touching[i].isEmpty { candidates.append(i) }
                touching[i].append(k)
            }
        }
        // Uma casa longe de todo número representa as outras: só o total fala delas.
        if let far = total.cells.first(where: { touching[$0].isEmpty }) { candidates.append(far) }
        var scratch = Scratch(cells: view.field.count)
        for i in candidates {
            for assumption in [true, false] {
                if let broken = contradiction(assuming: assumption, at: i, local, total, touching, &scratch) {
                    return MineStep(
                        technique: .supposition, safe: assumption ? [i] : [], mines: assumption ? [] : [i],
                        evidence: broken.map { [$0] } ?? [])
                }
            }
        }
        return nil
    }

    /// Memória reaproveitada entre as suposições: -1 é casa sem valor suposto.
    private struct Scratch {
        var value: [Int8]
        var assigned: [Int] = []
        init(cells: Int) { value = Array(repeating: -1, count: cells) }
    }

    /// Supõe e segue só as consequências diretas. Se uma regra ficar impossível, devolve o seu número
    /// (`.some(nil)` no total). Se nada se contradisser, `nil`.
    private func contradiction(
        assuming isMineThere: Bool, at cell: Int, _ local: [Constraint], _ total: Constraint,
        _ touching: [[Int]], _ scratch: inout Scratch
    ) -> Int?? {
        for i in scratch.assigned { scratch.value[i] = -1 }
        scratch.assigned.removeAll(keepingCapacity: true)
        var supposedMines = 0
        var queue: [Int] = []

        func assign(_ i: Int, _ isMine: Bool) {
            scratch.value[i] = isMine ? 1 : 0
            scratch.assigned.append(i)
            if isMine { supposedMines += 1 }
            queue.append(contentsOf: touching[i])
        }

        assign(cell, isMineThere)
        while true {
            while let k = queue.popLast() {
                let c = local[k]
                var mines = 0, open = 0
                for i in c.cells {
                    switch scratch.value[i] {
                    case 1: mines += 1
                    case 0: break
                    default: open += 1
                    }
                }
                if mines > c.mines || mines + open < c.mines { return .some(c.source) }
                if open > 0, mines == c.mines || mines + open == c.mines {
                    let value = mines != c.mines
                    for i in c.cells where scratch.value[i] < 0 { assign(i, value) }
                }
            }
            // O total só conclui algo quando as minas acabam ou quando sobram tantas quanto casas.
            let open = total.cells.count - scratch.assigned.count
            if supposedMines > total.mines || supposedMines + open < total.mines { return .some(nil) }
            guard open > 0, supposedMines == total.mines || supposedMines + open == total.mines else { return nil }
            let value = supposedMines != total.mines
            for i in total.cells where scratch.value[i] < 0 { assign(i, value) }
        }
    }
}

public enum MineSolver {
    /// A próxima conclusão a partir do que se vê.
    public static func nextStep(from view: MineView, upTo level: MineDifficulty = .hard) -> MineStep? {
        MineKnowledge(view).nextStep(upTo: level)
    }
}
