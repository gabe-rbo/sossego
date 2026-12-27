import SuiteCore

// O raciocínio do solucionador.
//
// Para cada galáxia guarda-se onde ela ainda pode estar: `allowed`. Uma casa só serve se a do outro lado do ponto
// também serve, e se há caminho dela até o ponto por casas que servem. Tudo isso se refaz a partir das casas já
// decididas, então o solucionador nunca sabe mais do que se vê no tabuleiro.

/// As exigências de um tabuleiro. Casas são bits de `CellMask`, com uma coluna de sobra por linha.
struct GalaxiesConstraints: Sendable {
    let board: GalaxiesBoard
    let stride: Int
    let cells: CellMask
    let cores: [CellMask]
    /// A casa `bit` e a do outro lado do ponto somam sempre este número.
    let mirrorSums: [Int]
    /// Onde cada galáxia pode estar no tabuleiro vazio.
    let reaches: [CellMask]

    init(_ board: GalaxiesBoard) {
        let stride = board.size.columns + 1
        func mask(_ cells: [GridPoint]) -> CellMask {
            cells.reduce(into: .empty) { $0.insert($1.row * stride + $1.column) }
        }
        self.board = board
        self.stride = stride
        cells = mask(board.size.points)
        let cores = board.dots.indices.map { mask(board.core(of: $0)) }
        self.cores = cores
        mirrorSums = board.dots.map { $0.row * stride + $0.column }
        let fixed = cores.reduce(.empty, |)
        reaches = board.dots.indices.map { galaxy in
            func isFree(_ cell: GridPoint) -> Bool {
                guard board.size.contains(cell) else { return false }
                let bit = cell.row * stride + cell.column
                return !fixed.contains(bit) || cores[galaxy].contains(bit)
            }
            let open = mask(board.size.points.filter { isFree($0) && isFree(board.mirror($0, in: galaxy)) })
            return cores[galaxy].flooded(in: open, stride: stride)
        }
    }

    func bit(_ cell: GridPoint) -> Int { cell.row * stride + cell.column }
    func point(_ bit: Int) -> GridPoint { GridPoint(bit / stride, bit % stride) }
    func points(_ mask: CellMask) -> [GridPoint] {
        var points: [GridPoint] = []
        mask.forEach { points.append(point($0)) }
        return points
    }
}

/// Uma conclusão. `GalaxiesDeduction` é a versão pública.
struct GalaxiesStep {
    var technique: GalaxiesTechnique
    var galaxy: Int
    /// Sempre simétricas em torno do ponto.
    var cells: CellMask
    /// O que a suposição contrária quebraria.
    var absurdity: GalaxiesPosition.Break?
}

/// O que se sabe em um momento do raciocínio.
struct GalaxiesPosition: Sendable {
    enum Break: Sendable {
        /// Nenhuma galáxia alcança a casa.
        case cell(Int)
        /// A galáxia não consegue ficar em um só pedaço.
        case galaxy(Int)
    }

    let constraints: GalaxiesConstraints
    private(set) var owned: [CellMask]
    /// Sempre contém `owned` e é simétrica.
    private var allowed: [CellMask]
    private(set) var settled: CellMask
    /// A primeira exigência que ficou impossível.
    private(set) var broken: Break?
    /// Rodadas de conclusões diretas aplicadas por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0
    /// Casas alcançadas por uma só galáxia. Vale depois de `refresh`.
    private var single = CellMask.empty
    /// Um bit para cada galáxia que perdeu alguma casa.
    private var changed: UInt64

    init(_ constraints: GalaxiesConstraints) {
        self.constraints = constraints
        owned = constraints.cores
        allowed = constraints.reaches
        settled = constraints.cores.reduce(.empty, |)
        changed = 0
        refresh()
    }

    var undecided: CellMask { constraints.cells - settled }
    /// Sem exigência impossível e sem casas em aberto, `owned` é uma solução.
    var isComplete: Bool { undecided.isEmpty }

    private func mirrored(_ mask: CellMask, in galaxy: Int) -> CellMask {
        var result = mask
        mask.forEach { result.insert(constraints.mirrorSums[galaxy] - $0) }
        return result
    }

    // MARK: Fatos

    /// Tira casas do alcance de uma galáxia, com as que ficam do outro lado do ponto.
    private mutating func exclude(_ cells: CellMask, from galaxy: Int) {
        allowed[galaxy] -= mirrored(cells, in: galaxy)
        changed |= 1 << UInt64(galaxy)
    }

    /// Decide casas da galáxia, com as que ficam do outro lado do ponto.
    mutating func settle(_ cells: CellMask, _ galaxy: Int) {
        let cells = mirrored(cells, in: galaxy)
        owned[galaxy] |= cells
        settled |= cells
        for other in allowed.indices where other != galaxy {
            let lost = allowed[other] & cells
            if !lost.isEmpty { exclude(lost, from: other) }
        }
    }

    /// Refaz o alcance das galáxias que perderam casas e procura exigências impossíveis.
    private mutating func refresh() {
        while changed != 0 {
            let galaxy = changed.trailingZeroBitCount
            changed &= changed - 1
            allowed[galaxy] = constraints.cores[galaxy].flooded(in: allowed[galaxy], stride: constraints.stride)
            if broken == nil, !(owned[galaxy] - allowed[galaxy]).isEmpty { broken = .galaxy(galaxy) }
        }
        var (once, twice) = (CellMask.empty, CellMask.empty)
        for mask in allowed {
            twice |= once & mask
            once |= mask
        }
        if broken == nil, let missing = (constraints.cells - once).first { broken = .cell(missing) }
        single = once - twice - settled
    }

    mutating func apply(_ step: GalaxiesStep) {
        settle(step.cells, step.galaxy)
        refresh()
    }

    /// As galáxias que ainda alcançam uma casa.
    private func candidates(at bit: Int) -> [Int] { allowed.indices.filter { allowed[$0].contains(bit) } }

    /// A casa em aberto com menos galáxias possíveis, para dividir a busca, e essas galáxias.
    var branching: (cell: CellMask, galaxies: [Int])? {
        var best: (bit: Int, galaxies: [Int])?
        undecided.forEach { bit in
            guard best.map({ $0.galaxies.count > 2 }) ?? true else { return }
            let galaxies = candidates(at: bit)
            if galaxies.count < best?.galaxies.count ?? .max { best = (bit, galaxies) }
        }
        return best.map { best in
            var cell = CellMask.empty
            cell.insert(best.bit)
            return (cell, best.galaxies)
        }
    }

    // MARK: Fácil: a única galáxia que alcança a casa

    /// Todas as casas que só esta galáxia alcança, de uma vez.
    private func onlyReachStep(for galaxy: Int) -> GalaxiesStep? {
        let cells = single & allowed[galaxy]
        return cells.isEmpty ? nil
            : GalaxiesStep(technique: .onlyReach, galaxy: galaxy, cells: mirrored(cells, in: galaxy) - settled)
    }

    /// Aplica todas as conclusões diretas. Devolve `false` se alguma exigência ficou impossível.
    mutating func propagate() -> Bool {
        while true {
            refresh()
            guard broken == nil else { return false }
            guard !single.isEmpty else { return true }
            chainLength += 1
            for galaxy in allowed.indices {
                // A galáxia anterior pode ter tirado uma destas casas: a próxima volta vê o absurdo.
                let cells = single & allowed[galaxy]
                if !cells.isEmpty { settle(cells, galaxy) }
            }
        }
    }

    // MARK: Médio: por onde a galáxia tem de passar

    /// Se tirar uma casa isola do ponto um pedaço da galáxia, ela passa por essa casa.
    private func passageStep(for galaxy: Int) -> GalaxiesStep? {
        let (core, own, area, stride) = (
            constraints.cores[galaxy], owned[galaxy], allowed[galaxy], constraints.stride)
        guard core.flooded(in: own, stride: stride) != own else { return nil }
        var cells = CellMask.empty
        (area - own).forEach { bit in
            var gap = CellMask.empty
            gap.insert(bit)
            let rest = area - mirrored(gap, in: galaxy)
            if !(own - core.flooded(in: rest, stride: stride)).isEmpty { cells |= gap }
        }
        return cells.isEmpty ? nil : GalaxiesStep(technique: .passage, galaxy: galaxy, cells: cells)
    }

    // MARK: Difícil: uma suposição e suas consequências diretas

    /// Supõe que a casa não é da galáxia. Se isso leva a um absurdo, ela é.
    private func refute(_ bit: Int, _ galaxy: Int) -> (step: GalaxiesStep, chainLength: Int)? {
        var cell = CellMask.empty
        cell.insert(bit)
        var trial = self
        trial.chainLength = 0
        trial.exclude(cell, from: galaxy)
        guard !trial.propagate() else { return nil }
        let step = GalaxiesStep(
            technique: .refuted, galaxy: galaxy, cells: mirrored(cell, in: galaxy), absurdity: trial.broken)
        return (step, trial.chainLength)
    }

    /// A suposição de cadeia mais curta, a mais fácil de acompanhar.
    private func shortestRefutation() -> GalaxiesStep? {
        var best: (step: GalaxiesStep, chainLength: Int)?
        undecided.forEach { bit in
            for galaxy in candidates(at: bit) {
                if let found = refute(bit, galaxy), found.chainLength < best?.chainLength ?? .max { best = found }
            }
        }
        return best?.step
    }

    // MARK: Uso

    /// A próxima conclusão, sempre pela técnica mais simples.
    func nextStep(upTo difficulty: GalaxiesDifficulty) -> GalaxiesStep? {
        if let step = allowed.indices.lazy.compactMap(onlyReachStep).first { return step }
        if difficulty >= .medium, let step = allowed.indices.lazy.compactMap(passageStep).first { return step }
        return difficulty >= .hard ? shortestRefutation() : nil
    }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que repetir `nextStep`, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    mutating func deduceAll(upTo difficulty: GalaxiesDifficulty) -> Bool {
        guard propagate() else { return false }
        while !isComplete, difficulty >= .medium {
            var hasNews = false
            for galaxy in allowed.indices {
                guard let step = passageStep(for: galaxy) else { continue }
                settle(step.cells, galaxy)
                guard propagate() else { return false }
                hasNews = true
            }
            if hasNews { continue }
            guard difficulty >= .hard, let step = firstRefutation() else { break }
            settle(step.cells, step.galaxy)
            guard propagate() else { return false }
        }
        return true
    }

    private func firstRefutation() -> GalaxiesStep? {
        for cell in constraints.points(undecided) {
            let bit = constraints.bit(cell)
            for galaxy in candidates(at: bit) {
                if let found = refute(bit, galaxy) { return found.step }
            }
        }
        return nil
    }
}
