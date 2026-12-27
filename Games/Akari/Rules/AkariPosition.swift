import SuiteCore

// O raciocínio do solucionador.
//
// Cada casa do tabuleiro impõe uma exigência sobre um grupo de casas, o seu alcance:
//   - branca: ao menos 1 lâmpada entre ela mesma e as casas que ela vê;
//   - pista k: exatamente k lâmpadas entre as vizinhas brancas;
//   - preta sem número: nada.
// "Uma lâmpada não ilumina outra" já entra ao colocar cada lâmpada: tudo o que ela vê é descartado.
//
// Para cada exigência bastam duas contas: `need`, quantas lâmpadas faltam, e `open`, quantas casas
// do alcance ainda podem recebê-las. A folga é `open - need`.

/// As exigências de um tabuleiro. Casas são índices lineares.
struct AkariConstraints: Sendable {
    let size: GridSize
    let isWhite: [Bool]
    /// O alcance da exigência de cada casa.
    let scope: [[Int]]
    /// Exigências cujo alcance contém a casa. Vazio nas pretas.
    let affected: [[Int]]
    /// `nil` nas brancas e nas pretas sem número. O gerador apaga pistas aqui.
    var clues: [Int?]
    /// Trechos contínuos de casas brancas: duas casas se veem se dividem a fileira ou a coluna.
    private let rowRun: [Int]
    private let columnRun: [Int]

    init(_ board: AkariBoard) {
        let size = board.size
        let white = board.cells.map { $0 == .white }
        var scope: [[Int]] = []
        var affected: [[Int]] = []
        for (i, p) in size.points.enumerated() {
            let neighbors = size.neighbors(of: p).map(size.index)
            if white[i] {
                let reach = [i] + board.cellsSeen(from: p).map(size.index)
                scope.append(reach)
                affected.append(reach + neighbors.filter { !white[$0] })
            } else {
                scope.append(neighbors.filter { white[$0] })
                affected.append([])
            }
        }
        // O trecho leva o nome da sua primeira casa.
        var rowRun = Array(0..<size.count)
        var columnRun = rowRun
        for (i, p) in size.points.enumerated() where white[i] {
            if p.column > 0, white[i - 1] { rowRun[i] = rowRun[i - 1] }
            if p.row > 0, white[i - size.columns] { columnRun[i] = columnRun[i - size.columns] }
        }
        self.size = size
        self.isWhite = white
        self.scope = scope
        self.affected = affected
        self.rowRun = rowRun
        self.columnRun = columnRun
        clues = board.cells.map { if case .black(let clue) = $0 { clue } else { nil } }
    }

    /// As duas casas precisam ser brancas.
    func sees(_ a: Int, _ b: Int) -> Bool { rowRun[a] == rowRun[b] || columnRun[a] == columnRun[b] }
}

/// Uma conclusão com índices lineares. `AkariDeduction` é a versão pública.
struct AkariStep {
    var technique: AkariTechnique
    var lamps: [Int] = []
    var crosses: [Int] = []
    /// A casa cuja exigência justifica a conclusão.
    var evidence: Int
}

/// O que já se sabe sobre cada casa, com as deduções possíveis a partir daí.
struct AkariPosition: Sendable {
    enum Fact: UInt8, Sendable { case unknown, lamp, noLamp }

    let constraints: AkariConstraints
    private(set) var facts: [Fact]
    /// Lâmpadas e casas em aberto no alcance de cada exigência.
    private var lampCount: [Int]
    private var openCount: [Int]
    private(set) var unknownCount: Int
    /// A primeira exigência que ficou impossível durante `propagate`.
    private(set) var broken: Int?
    /// Conclusões diretas aplicadas por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0
    /// Exigências que mudaram e precisam ser reexaminadas.
    private var queue: [Int]

    init(_ constraints: AkariConstraints) {
        self.constraints = constraints
        facts = constraints.isWhite.map { $0 ? .unknown : .noLamp }
        lampCount = Array(repeating: 0, count: facts.count)
        openCount = constraints.scope.map(\.count)
        unknownCount = constraints.isWhite.count { $0 }
        queue = Array(facts.indices)
    }

    /// Sem exigência impossível e sem casas em aberto, `facts` é uma solução.
    var isComplete: Bool { unknownCount == 0 }
    var lamps: [Int] { facts.indices.filter { facts[$0] == .lamp } }

    // MARK: Fatos

    mutating func placeLamp(_ cell: Int) {
        precondition(facts[cell] == .unknown, "Só uma casa em aberto pode receber lâmpada.")
        settle(cell, .lamp)
        for other in constraints.scope[cell] { exclude(other) }
    }

    /// Registra que a casa não tem lâmpada. Não faz nada se isso já era sabido.
    mutating func exclude(_ cell: Int) {
        if facts[cell] == .unknown { settle(cell, .noLamp) }
    }

    mutating func apply(_ step: AkariStep) {
        step.lamps.forEach { placeLamp($0) }
        step.crosses.forEach { exclude($0) }
    }

    private mutating func settle(_ cell: Int, _ fact: Fact) {
        facts[cell] = fact
        unknownCount -= 1
        for i in constraints.affected[cell] {
            openCount[i] -= 1
            if fact == .lamp { lampCount[i] += 1 }
            queue.append(i)
        }
    }

    // MARK: Exigências

    /// Lâmpadas que ainda faltam, ou `nil` se a casa não exige mais nada.
    /// Uma pista completa devolve 0: ela ainda proíbe lâmpadas nas vizinhas em aberto.
    private func need(_ i: Int) -> Int? {
        if constraints.isWhite[i] { return lampCount[i] == 0 ? 1 : nil }
        return constraints.clues[i].map { $0 - lampCount[i] }
    }

    private func isBroken(_ i: Int) -> Bool {
        guard let need = need(i) else { return false }
        return need < 0 || need > openCount[i]
    }

    private func openCells(_ i: Int) -> [Int] { constraints.scope[i].filter { facts[$0] == .unknown } }

    var hasBrokenConstraint: Bool { facts.indices.contains(where: isBroken) }

    /// A casa sem luz com menos lugares possíveis para a lâmpada que a ilumina, com esses lugares.
    var tightestDarkCell: (cell: Int, open: [Int])? {
        facts.indices
            .filter { constraints.isWhite[$0] && lampCount[$0] == 0 }
            .min { openCount[$0] < openCount[$1] }
            .map { ($0, openCells($0)) }
    }

    // MARK: Fácil: uma exigência de cada vez

    /// Com folga zero, todas as casas em aberto têm lâmpada. Sem lâmpadas a colocar, nenhuma tem.
    private func directStep(at i: Int) -> AkariStep? {
        guard openCount[i] > 0, let need = need(i) else { return nil }
        if need == 0 {
            return AkariStep(technique: .clueComplete, crosses: openCells(i), evidence: i)
        }
        if need == openCount[i] {
            let technique: AkariTechnique = constraints.isWhite[i] ? .onlyLightSource : .clueNeedsAll
            return AkariStep(technique: technique, lamps: openCells(i), evidence: i)
        }
        return nil
    }

    /// Aplica todas as conclusões diretas. Devolve `false` se alguma exigência ficou impossível.
    mutating func propagate() -> Bool {
        var next = 0
        while next < queue.count {
            let i = queue[next]
            next += 1
            if isBroken(i) {
                broken = i
                return false
            }
            if let step = directStep(at: i) {
                apply(step)
                chainLength += 1
            }
        }
        queue.removeAll(keepingCapacity: true)
        return true
    }

    // MARK: Médio: a lâmpada que quebra uma regra na mesma hora

    /// Uma lâmpada em `x`, fora do alcance da exigência, descarta as casas em aberto que `x` vê.
    /// Se elas são mais que a folga, a exigência ficaria impossível e `x` não tem lâmpada.
    private func immediateStep(at i: Int) -> AkariStep? {
        guard let need = need(i), need > 0 else { return nil }
        let open = openCells(i)
        let slack = open.count - need
        // `x` deixa de ver no máximo `need - 1` das casas, logo vê ao menos uma das `need` primeiras.
        var crosses: [Int] = []
        for source in open.prefix(need) {
            for x in constraints.scope[source]
            where facts[x] == .unknown && !open.contains(x) && !crosses.contains(x)
                && open.count(where: { constraints.sees(x, $0) }) > slack {
                crosses.append(x)
            }
        }
        guard !crosses.isEmpty else { return nil }
        let technique: AkariTechnique = constraints.isWhite[i] ? .wouldBlockLight : .wouldStarveClue
        return AkariStep(technique: technique, crosses: crosses.sorted(), evidence: i)
    }

    // MARK: Difícil: uma suposição e suas consequências diretas

    /// Supõe `fact` em uma casa em aberto. Se isso leva a um absurdo, vale o contrário.
    private func refute(_ fact: Fact, at cell: Int) -> (step: AkariStep, chainLength: Int)? {
        var trial = self
        trial.chainLength = 0
        if fact == .lamp { trial.placeLamp(cell) } else { trial.exclude(cell) }
        guard !trial.propagate(), let evidence = trial.broken else { return nil }
        let step = fact == .lamp
            ? AkariStep(technique: .lampRefuted, crosses: [cell], evidence: evidence)
            : AkariStep(technique: .crossRefuted, lamps: [cell], evidence: evidence)
        return (step, trial.chainLength)
    }

    /// A suposição de cadeia mais curta, a mais fácil de acompanhar.
    private func shortestRefutation() -> AkariStep? {
        var best: (step: AkariStep, chainLength: Int)?
        for cell in facts.indices where facts[cell] == .unknown {
            for fact in [Fact.lamp, .noLamp] {
                if let found = refute(fact, at: cell), found.chainLength < best?.chainLength ?? .max { best = found }
            }
        }
        return best?.step
    }

    // MARK: Uso

    /// A próxima conclusão, sempre pela técnica mais simples. Entre as diretas, prefere lâmpadas.
    func nextStep(upTo difficulty: AkariDifficulty) -> AkariStep? {
        let direct = facts.indices.lazy.compactMap(directStep)
        if let step = direct.first(where: { !$0.lamps.isEmpty }) ?? direct.first { return step }
        if difficulty >= .medium, let step = facts.indices.lazy.compactMap(immediateStep).first { return step }
        return difficulty >= .hard ? shortestRefutation() : nil
    }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que repetir `nextStep`, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    mutating func deduceAll(upTo difficulty: AkariDifficulty) -> Bool {
        guard propagate() else { return false }
        guard difficulty >= .medium else { return true }

        // Percorre as casas em círculo até uma volta inteira sem novidade.
        var cell = 0
        var idle = 0
        while !isComplete, idle < facts.count {
            let step = immediateStep(at: cell)
            if let step { apply(step) }
            idle = step == nil ? idle + 1 : 0
            guard propagate() else { return false }
            cell = (cell + 1) % facts.count
        }
        guard difficulty >= .hard else { return true }

        idle = 0
        while !isComplete, idle < facts.count {
            var step: AkariStep?
            if facts[cell] == .unknown {
                step = (refute(.lamp, at: cell) ?? refute(.noLamp, at: cell))?.step
            }
            if let step { apply(step) }
            idle = step == nil ? idle + 1 : 0
            guard propagate() else { return false }
            cell = (cell + 1) % facts.count
        }
        return true
    }
}
