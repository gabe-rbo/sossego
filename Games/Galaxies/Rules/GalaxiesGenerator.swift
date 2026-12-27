import SuiteCore

enum GalaxiesGenerator {
    /// Quantas trocas seguidas sem melhora antes de recomeçar do zero.
    private static let patience = 60

    /// Tenta até conseguir um tabuleiro que cumpra a definição da dificuldade pedida.
    /// Cada tentativa tem a sua própria semente, tirada da principal.
    static func board(options: GalaxiesOptions, seed: UInt64) throws -> GalaxiesBoard {
        // Mistura a dificuldade para que a mesma semente não repita o desenho em outro nível.
        var seeds = SeededGenerator(seed: seed ^ UInt64(options.difficulty.rawValue) << 56)
        while true {
            try Task.checkCancellation()
            var random = SeededGenerator(seed: seeds.next())
            if let board = try attempt(options: options, random: &random) { return board }
        }
    }

    /// Sorteia uma divisão em galáxias e refaz só os pedaços ruins, um de cada vez.
    private static func attempt(options: GalaxiesOptions, random: inout SeededGenerator) throws -> GalaxiesBoard? {
        let size = GridSize(rows: options.size.rawValue, columns: options.size.rawValue)
        var layout = Layout(size: size)
        layout.fill(&random)
        guard var draft = Draft(layout, options.difficulty) else { return nil }

        var idle = 0
        while draft.flaws > 0 {
            try Task.checkCancellation()
            guard idle < patience else { return nil }
            var changed = draft.layout
            changed.erase(around: draft.weakSpots, &random)
            changed.fill(&random)
            guard let next = Draft(changed, options.difficulty) else {
                idle += 1
                continue
            }
            idle = next.flaws < draft.flaws ? 0 : idle + 1
            if next.flaws <= draft.flaws { draft = next }
        }

        // Conferência final: a busca completa, que só usa conclusões diretas, confirma a unicidade.
        guard case .unique(let owners) = GalaxiesSolver.solutions(of: draft.board),
              GalaxiesRules.status(of: GalaxiesState(board: draft.board, owners: owners)!).isFinished
        else { return nil }
        // Um passo pode ocupar muitas casas: com poucos passos, a partida acabaria logo depois de começar.
        let steps = GalaxiesSolver.deduce(from: GalaxiesState(board: draft.board), upTo: options.difficulty).steps
        return steps.count >= size.columns - 2 ? draft.board : nil
    }
}

/// Uma divisão com a medida do que falta para virar um bom tabuleiro.
private struct Draft {
    let layout: Layout
    let board: GalaxiesBoard
    let flaws: Int
    /// Casas perto das quais vale a pena mexer.
    let weakSpots: CellMask

    init?(_ layout: Layout, _ difficulty: GalaxiesDifficulty) {
        guard let board = GalaxiesBoard(size: layout.size, dots: layout.dots) else { return nil }
        let constraints = GalaxiesConstraints(board)
        guard let open = GalaxiesSolver.undecided(constraints, upTo: difficulty) else { return nil }
        self.layout = layout
        self.board = board

        // Galáxias de uma casa dão pouca graça: poucas bastam.
        let loners = layout.loners
        let spareLoners = max(0, loners.count - layout.size.columns / 2)
        // Um nível só merece o nome se o anterior deixa em aberto ao menos um sexto das casas.
        var tooEasy = 0
        if let previous = GalaxiesDifficulty(rawValue: difficulty.rawValue - 1),
           let left = GalaxiesSolver.undecided(constraints, upTo: previous) {
            tooEasy = max(0, (board.size.count + 5) / 6 - left.count)
        }
        // As casas dos pontos já vêm ocupadas. Ao menos duas em cada cinco precisam ficar para o jogador,
        // senão a partida começa quase pronta.
        let free = GalaxiesState(board: board).owners.count { $0 == nil }
        let tooFull = max(0, (board.size.count * 2 + 4) / 5 - free)
        flaws = open.count + spareLoners + tooEasy + tooFull
        weakSpots = !open.isEmpty ? open : tooEasy + tooFull > 0 ? constraints.cells : loners
    }
}

/// Uma divisão do tabuleiro em galáxias, ainda por terminar.
private struct Layout {
    let size: GridSize
    let stride: Int
    private let cells: CellMask
    private var galaxies: [(dot: GridPoint, cells: CellMask)] = []

    init(size: GridSize) {
        self.size = size
        stride = size.columns + 1
        cells = size.points.reduce(into: .empty) { [stride] in $0.insert($1.row * stride + $1.column) }
    }

    var dots: [GridPoint] { galaxies.map(\.dot) }

    /// As galáxias de uma casa só.
    var loners: CellMask { galaxies.reduce(.empty) { $1.cells.count == 1 ? $0 | $1.cells : $0 } }

    private var free: CellMask { galaxies.reduce(cells) { $0 - $1.cells } }

    private func bits(_ mask: CellMask) -> [Int] {
        var bits: [Int] = []
        mask.forEach { bits.append($0) }
        return bits
    }

    /// Ocupa as casas livres com galáxias novas.
    mutating func fill(_ random: inout SeededGenerator) {
        var free = free
        while !free.isEmpty {
            let start = random.element(of: bits(free))!
            let target = 3 + random.int(below: size.columns + 6)
            // De alguns pontos ao acaso, fica o que rendeu mais, para não sobrarem casas soltas.
            var best: (dot: GridPoint, cells: CellMask)?
            for _ in 0..<8 {
                let dot = GridPoint(start / stride * 2 + random.int(below: 3) - 1, start % stride * 2 + random.int(below: 3) - 1)
                if let grown = galaxy(at: dot, within: free, target: target, &random),
                   grown.count > best?.cells.count ?? 0 { best = (dot, grown) }
            }
            guard let best else { continue }
            galaxies.append(best)
            free -= best.cells
        }
    }

    /// Cresce em volta do ponto, sempre aos pares. `nil` se o ponto não cabe.
    private func galaxy(
        at dot: GridPoint, within free: CellMask, target: Int, _ random: inout SeededGenerator
    ) -> CellMask? {
        func opposite(_ bit: Int) -> Int? {
            let cell = GridPoint(dot.row - bit / stride, dot.column - bit % stride)
            return size.contains(cell) ? cell.row * stride + cell.column : nil
        }
        let core = GalaxiesBoard.core(of: dot)
        guard core.allSatisfy({ size.contains($0) && free.contains($0.row * stride + $0.column) }) else { return nil }
        var grown = core.reduce(into: CellMask.empty) { $0.insert($1.row * stride + $1.column) }
        while grown.count < target {
            let border = bits((grown.grown(stride: stride) & free) - grown).filter { bit in
                opposite(bit).map(free.contains) ?? false
            }
            guard let next = random.element(of: border) else { break }
            grown.insert(next)
            grown.insert(opposite(next)!)
        }
        return grown
    }

    /// Desfaz uma galáxia que toca estas casas e algumas vizinhas.
    mutating func erase(around spots: CellMask, _ random: inout SeededGenerator) {
        let start = random.element(of: bits(spots))!
        guard let first = galaxies.firstIndex(where: { $0.cells.contains(start) }) else { return }
        var hole = galaxies.remove(at: first).cells
        for _ in 0..<1 + random.int(below: 3) {
            let near = hole.grown(stride: stride)
            let neighbors = galaxies.indices.filter { !(galaxies[$0].cells & near).isEmpty }
            guard let index = random.element(of: neighbors) else { return }
            hole |= galaxies.remove(at: index).cells
        }
    }
}
