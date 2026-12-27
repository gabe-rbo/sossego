import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum UndeadTechnique: CaseIterable, Sendable {
    /// A pista já vê todos os que pode: o resto do caminho não aparece para ela.
    case clueFull
    /// A pista precisa ver tudo o que ainda pode aparecer.
    case clueNeedsAll
    /// O total de um tipo já foi alcançado.
    case totalReached
    /// Os lugares que restam para um tipo são exatamente os que faltam.
    case totalNeedsAll
    /// Todas as formas de completar o caminho concordam, com as duas pontas juntas.
    case bothEnds
    /// Supor o monstro leva a um absurdo.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: UndeadDifficulty {
        switch self {
        case .clueFull, .clueNeedsAll, .totalReached, .totalNeedsAll: .easy
        case .bothEnds: .medium
        case .refuted: .hard
        }
    }
}

/// Um absurdo.
public enum UndeadBreak: Equatable, Sendable {
    case clueTooMany(Int)
    case clueTooFew(Int)
    case totalTooMany(UndeadMonster)
    case totalTooFew(UndeadMonster)
    /// Não há como satisfazer as duas pontas de um olhar.
    case sightline(Int)
    /// Nenhum monstro serve aqui.
    case cell(Int)
}

/// Uma conclusão justificada.
public struct UndeadStep: Equatable, Sendable {
    public let technique: UndeadTechnique
    public let changes: [UndeadMove.Change]
    /// As pistas que justificam.
    public var clues: [Int] = []
    /// O tipo de que trata a conta, ou o que foi suposto.
    public var monster: UndeadMonster?
    /// O que a suposição quebraria.
    public var absurdity: UndeadBreak?
}

/// O que se sabe em um momento do raciocínio.
struct UndeadPosition: Sendable {
    /// O que não muda durante o raciocínio.
    final class Structure: Sendable {
        /// O que uma pista vê de cada casa do caminho.
        struct View: Sendable {
            let clue: Int
            let need: Int
            /// Os tipos que aparecem, um bit por tipo.
            let stops: [(cell: Int, seen: UInt8)]
        }

        let board: UndeadBoard
        let sightlines: [UndeadSightline]
        /// Duas por olhar, na ordem dele.
        let views: [View]
        let cells: [Int]

        init(_ board: UndeadBoard) {
            self.board = board
            sightlines = board.sightlines
            cells = board.mirrors.indices.filter { board.mirrors[$0] == nil }
            views = sightlines.flatMap { line in
                (0..<2).map { end in
                    View(clue: line.clues[end], need: board.clues[line.clues[end]], stops: line.stops.map { stop in
                        (stop.cell, UndeadMonster.allCases.reduce(0) { $1.isSeen(reflected: stop.isReflected[end]) ? $0 | 1 << $1.rawValue : $0 })
                    })
                }
            }
        }
    }

    let structure: Structure
    /// Os tipos possíveis em cada casa, um bit por tipo. Os espelhos ficam com 7 e nunca são consultados.
    private(set) var choices: [UInt8]
    private(set) var broken: UndeadBreak?
    /// Passos dados por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0

    init(_ structure: Structure, _ marks: [UndeadMark]? = nil) {
        self.structure = structure
        choices = marks?.map(\.bits) ?? Array(repeating: 7, count: structure.board.size.count)
    }

    init(_ board: UndeadBoard) { self.init(Structure(board)) }

    var openCount: Int { structure.cells.count { choices[$0].nonzeroBitCount != 1 } }
    var marks: [UndeadMark] { choices.map { UndeadMark(bits: $0) ?? .empty } }

    // MARK: Fatos

    /// Descarta o que não está em `mark`.
    mutating func apply(_ changes: [UndeadMove.Change]) {
        for change in changes where broken == nil {
            choices[change.cell] &= change.mark.bits
            if choices[change.cell] == 0 { broken = .cell(change.cell) }
        }
    }

    // MARK: Regras

    /// Uma pista de cada vez.
    private mutating func clueSteps() -> [UndeadStep] {
        var steps: [UndeadStep] = []
        for view in structure.views {
            var low = 0, high = 0
            for stop in view.stops {
                if choices[stop.cell] & stop.seen != 0 { high += 1 }
                if choices[stop.cell] & ~stop.seen == 0 { low += 1 }
            }
            guard low <= view.need else { broken = .clueTooMany(view.clue); return [] }
            guard high >= view.need else { broken = .clueTooFew(view.clue); return [] }
            guard low < high, low == view.need || high == view.need else { continue }
            let isFull = low == view.need
            // Só mudam as casas em que ainda cabem os dois casos.
            let changes = view.stops.compactMap { stop -> UndeadMove.Change? in
                let (seen, unseen) = (choices[stop.cell] & stop.seen, choices[stop.cell] & ~stop.seen)
                return seen == 0 || unseen == 0 ? nil : .init(cell: stop.cell, mark: UndeadMark(bits: isFull ? unseen : seen)!)
            }
            steps.append(UndeadStep(technique: isFull ? .clueFull : .clueNeedsAll, changes: changes, clues: [view.clue]))
        }
        return steps
    }

    private mutating func totalSteps() -> [UndeadStep] {
        var steps: [UndeadStep] = []
        for monster in UndeadMonster.allCases {
            let bit: UInt8 = 1 << monster.rawValue, total = structure.board.totals[monster.rawValue]
            let sure = structure.cells.count { choices[$0] == bit }, possible = structure.cells.filter { choices[$0] & bit != 0 }
            guard sure <= total else { broken = .totalTooMany(monster); return [] }
            guard possible.count >= total else { broken = .totalTooFew(monster); return [] }
            guard sure < possible.count, sure == total || possible.count == total else { continue }
            let isReached = sure == total
            let changes = possible.filter { choices[$0] != bit }.map {
                UndeadMove.Change(cell: $0, mark: UndeadMark(bits: isReached ? choices[$0] & ~bit : bit)!)
            }
            steps.append(UndeadStep(technique: isReached ? .totalReached : .totalNeedsAll, changes: changes, monster: monster))
        }
        return steps
    }

    /// Compara todas as formas de satisfazer as duas pontas de cada olhar.
    private mutating func sightlineSteps() -> [UndeadStep] {
        var steps: [UndeadStep] = []
        for (index, line) in structure.sightlines.enumerated() {
            let near = structure.views[index * 2], far = structure.views[index * 2 + 1], count = line.stops.count
            guard line.stops.contains(where: { choices[$0.cell].nonzeroBitCount > 1 }) else { continue }
            let width = far.need + 1
            /// As contas que uma casa acrescenta, para cada tipo.
            func gain(_ place: Int, _ kind: Int) -> (Int, Int) {
                (Int(near.stops[place].seen >> kind & 1), Int(far.stops[place].seen >> kind & 1))
            }
            // `ahead[i]`: as contas alcançáveis com as casas antes de `i`. Depois, de trás para a frente, o que ainda fecha.
            var ahead = [Set<Int>](repeating: [], count: count + 1)
            ahead[0] = [0]
            for place in 0..<count {
                for sum in ahead[place] {
                    for kind in 0..<3 where choices[near.stops[place].cell] >> kind & 1 == 1 {
                        let (a, b) = gain(place, kind), first = sum / width + a, second = sum % width + b
                        if first <= near.need, second <= far.need { ahead[place + 1].insert(first * width + second) }
                    }
                }
            }
            var goals: Set<Int> = [near.need * width + far.need], possible = Array(repeating: UInt8(0), count: count)
            guard !ahead[count].isDisjoint(with: goals) else { broken = .sightline(index); return [] }
            for place in (0..<count).reversed() {
                var earlier: Set<Int> = []
                for goal in goals {
                    for kind in 0..<3 where choices[near.stops[place].cell] >> kind & 1 == 1 {
                        let (a, b) = gain(place, kind), first = goal / width - a, second = goal % width - b
                        guard first >= 0, second >= 0, ahead[place].contains(first * width + second) else { continue }
                        possible[place] |= 1 << kind
                        earlier.insert(first * width + second)
                    }
                }
                goals = earlier
            }
            let changes = line.stops.indices.filter { possible[$0] != choices[line.stops[$0].cell] }.map {
                UndeadMove.Change(cell: line.stops[$0].cell, mark: UndeadMark(bits: possible[$0])!)
            }
            if !changes.isEmpty { steps.append(UndeadStep(technique: .bothEnds, changes: changes, clues: line.clues)) }
        }
        return steps
    }

    // MARK: Raciocínio

    /// Tudo o que uma regra conclui agora. Um absurdo fica em `broken`.
    private mutating func steps(_ rule: Int) -> [UndeadStep] {
        switch rule {
        case 0: clueSteps()
        case 1: totalSteps()
        default: sightlineSteps()
        }
    }

    /// Repete as regras de um nível, sem suposições. Devolve `false` se achou um absurdo.
    mutating func propagate(upTo difficulty: UndeadDifficulty = .easy) -> Bool {
        let rules = difficulty == .easy ? 2 : 3
        var rule = 0
        while rule < rules, broken == nil {
            let found = steps(rule)
            for step in found {
                apply(step.changes)
                chainLength += 1
            }
            rule = found.isEmpty ? rule + 1 : 0
        }
        return broken == nil
    }

    /// Supõe um monstro e segue as regras fáceis. Devolve o passo que o descarta, se der em absurdo.
    private func refute(_ monster: UndeadMonster, at cell: Int) -> (step: UndeadStep, chainLength: Int)? {
        var trial = self
        trial.chainLength = 0
        trial.apply([.init(cell: cell, mark: UndeadMark(monster))])
        guard !trial.propagate() else { return nil }
        let change = UndeadMove.Change(cell: cell, mark: UndeadMark(bits: choices[cell] & ~(1 << monster.rawValue))!)
        return (UndeadStep(technique: .refuted, changes: [change], monster: monster, absurdity: trial.broken), trial.chainLength)
    }

    /// A próxima conclusão pela técnica mais simples, ou `nil` se o nível não basta, se acabou ou se há um absurdo.
    ///
    /// Entre várias conclusões da mesma técnica, prefere a que decide mais casas e muda menos coisas de uma vez.
    mutating func nextStep(upTo difficulty: UndeadDifficulty) -> UndeadStep? {
        guard broken == nil else { return nil }
        for rule in 0..<(difficulty == .easy ? 2 : 3) {
            let found = steps(rule)
            guard broken == nil else { return nil }
            func score(_ step: UndeadStep) -> Int { step.changes.count { $0.mark.isDecided } * 10 - step.changes.count }
            if let best = found.max(by: { score($0) < score($1) }) { return best }
        }
        guard difficulty == .hard else { return nil }
        var best: (step: UndeadStep, chainLength: Int)?
        for cell in structure.cells where choices[cell].nonzeroBitCount > 1 {
            for monster in UndeadMonster.allCases where choices[cell] >> monster.rawValue & 1 == 1 {
                if let found = refute(monster, at: cell), found.chainLength < best?.chainLength ?? .max { best = found }
            }
        }
        return best?.step
    }

    /// Vai até onde o nível chega. Devolve `false` se achou um absurdo.
    mutating func deduceAll(upTo difficulty: UndeadDifficulty) -> Bool {
        guard propagate(upTo: difficulty) else { return false }
        guard difficulty == .hard else { return true }
        var changed = true
        while changed {
            changed = false
            for cell in structure.cells {
                for monster in UndeadMonster.allCases where choices[cell].nonzeroBitCount > 1 && choices[cell] >> monster.rawValue & 1 == 1 {
                    guard let found = refute(monster, at: cell) else { continue }
                    apply(found.step.changes)
                    guard propagate(upTo: .medium) else { return false }
                    changed = true
                }
            }
        }
        return true
    }
}
