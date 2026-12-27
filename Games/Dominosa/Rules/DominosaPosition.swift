import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum DominosaTechnique: CaseIterable, Sendable {
    /// O dominó só cabe em um lugar.
    case onlyPlace
    /// A casa só tem um vizinho livre.
    case onlyNeighbor
    /// Todos os lugares que restam para o dominó cobrem a mesma casa.
    case sharedCell
    /// A casa só pode formar um dominó, então ele não está em outro lugar.
    case ownPair
    /// Supor um dominó, ou a falta dele, leva a um absurdo.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: DominosaDifficulty {
        switch self {
        case .onlyPlace, .onlyNeighbor: .easy
        case .sharedCell, .ownPair: .medium
        case .refuted: .hard
        }
    }
}

/// Um absurdo.
public enum DominosaBreak: Equatable, Sendable {
    /// A casa não tem mais com quem formar dominó.
    case cell(GridPoint)
    /// O dominó não tem mais lugar.
    case pair(DominosaPair)
    /// O lugar teria de ter e não ter dominó.
    case clash(Int)
}

/// Uma conclusão justificada.
public struct DominosaStep: Equatable, Sendable {
    public let technique: DominosaTechnique
    public let changes: [DominosaMove.Change]
    /// O dominó de que o argumento fala.
    public var pair: DominosaPair?
    /// A casa de que o argumento fala.
    public var cell: GridPoint?
    /// O que a suposição contrária quebraria.
    public var absurdity: DominosaBreak?
}

/// O que se sabe em um momento do raciocínio. Os índices são os de `DominosaState.marks`.
struct DominosaPosition: Sendable {
    /// O que não muda durante o raciocínio.
    final class Structure: Sendable {
        let board: DominosaBoard
        /// Os índices das duas casas de cada lugar.
        let ends: [[Int]]
        /// Os lugares de cada casa.
        let around: [[Int]]
        let pairs: [DominosaPair]
        /// O índice do dominó de cada lugar, e os lugares de cada dominó.
        let pairAt: [Int]
        let places: [[Int]]

        init(_ board: DominosaBoard) {
            self.board = board
            ends = (0..<board.placeCount).map { board.cells(of: $0).map(board.size.index) }
            around = board.size.points.map(board.places(around:))
            pairs = board.pairs
            let index = Dictionary(uniqueKeysWithValues: board.pairs.enumerated().map { ($1, $0) })
            pairAt = (0..<board.placeCount).map { index[board.pair(at: $0)]! }
            var places: [[Int]] = Array(repeating: [], count: board.pairs.count)
            for (place, pair) in pairAt.enumerated() { places[pair].append(place) }
            self.places = places
        }
    }

    let structure: Structure
    private(set) var marks: [DominosaMark]
    /// Quantas casas ainda estão sem dominó.
    private(set) var openCount: Int
    private(set) var broken: DominosaBreak?
    /// Passos dados por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0
    private var isCovered: [Bool]
    private var isPlaced: [Bool]
    /// Lugares em aberto em volta de cada casa e para cada dominó.
    private var cellChoices: [Int]
    private var pairChoices: [Int]

    init(_ structure: Structure) {
        self.structure = structure
        marks = Array(repeating: .empty, count: structure.ends.count)
        openCount = structure.around.count
        isCovered = Array(repeating: false, count: structure.around.count)
        isPlaced = Array(repeating: false, count: structure.pairs.count)
        cellChoices = structure.around.map(\.count)
        pairChoices = structure.places.map(\.count)
        if let missing = pairChoices.firstIndex(of: 0) { broken = .pair(structure.pairs[missing]) }
    }

    var isComplete: Bool { openCount == 0 && broken == nil }

    // MARK: Fatos

    mutating func apply(_ changes: [DominosaMove.Change]) {
        for change in changes where broken == nil && marks[change.place] != change.mark {
            guard marks[change.place] == .empty else {
                broken = .clash(change.place)
                return
            }
            if change.mark == .domino { put(change.place) } else { block(change.place) }
        }
    }

    private mutating func put(_ place: Int) {
        let pair = structure.pairAt[place]
        marks[place] = .domino
        isPlaced[pair] = true
        for cell in structure.ends[place] { isCovered[cell] = true }
        openCount -= 2
        for cell in structure.ends[place] {
            for other in structure.around[cell] where marks[other] == .empty { block(other) }
        }
        for other in structure.places[pair] where marks[other] == .empty { block(other) }
    }

    private mutating func block(_ place: Int) {
        marks[place] = .blocked
        for cell in structure.ends[place] {
            cellChoices[cell] -= 1
            if cellChoices[cell] == 0, !isCovered[cell], broken == nil { broken = .cell(structure.board.size.point(cell)) }
        }
        let pair = structure.pairAt[place]
        pairChoices[pair] -= 1
        if pairChoices[pair] == 0, !isPlaced[pair], broken == nil { broken = .pair(structure.pairs[pair]) }
    }

    // MARK: Regras

    private func open(_ places: [Int]) -> [Int] { places.filter { marks[$0] == .empty } }

    private func directSteps() -> [DominosaStep] {
        var steps: [DominosaStep] = []
        for (pair, places) in structure.places.enumerated() where !isPlaced[pair] && pairChoices[pair] == 1 {
            steps.append(DominosaStep(
                technique: .onlyPlace, changes: [.init(place: open(places)[0], mark: .domino)], pair: structure.pairs[pair]))
        }
        for (cell, places) in structure.around.enumerated() where !isCovered[cell] && cellChoices[cell] == 1 {
            steps.append(DominosaStep(
                technique: .onlyNeighbor, changes: [.init(place: open(places)[0], mark: .domino)],
                cell: structure.board.size.point(cell)))
        }
        return steps
    }

    private func groupSteps() -> [DominosaStep] {
        var steps: [DominosaStep] = []
        func add(_ technique: DominosaTechnique, _ blocked: [Int], pair: Int, cell: Int) {
            guard !blocked.isEmpty else { return }
            steps.append(DominosaStep(
                technique: technique, changes: blocked.map { .init(place: $0, mark: .blocked) },
                pair: structure.pairs[pair], cell: structure.board.size.point(cell)))
        }
        for (pair, places) in structure.places.enumerated() where !isPlaced[pair] && pairChoices[pair] > 1 {
            let places = open(places)
            for cell in structure.ends[places[0]] where places.allSatisfy({ structure.ends[$0].contains(cell) }) {
                add(.sharedCell, open(structure.around[cell]).filter { structure.pairAt[$0] != pair }, pair: pair, cell: cell)
            }
        }
        for (cell, places) in structure.around.enumerated() where !isCovered[cell] && cellChoices[cell] > 1 {
            let places = open(places), pair = structure.pairAt[places[0]]
            if places.allSatisfy({ structure.pairAt[$0] == pair }) {
                add(.ownPair, open(structure.places[pair]).filter { !places.contains($0) }, pair: pair, cell: cell)
            }
        }
        return steps
    }

    // MARK: Raciocínio

    /// Repete as regras fáceis. Devolve `false` se achou um absurdo.
    mutating func propagate() -> Bool {
        while broken == nil {
            let steps = directSteps()
            if steps.isEmpty { return true }
            for step in steps where broken == nil && marks[step.changes[0].place] != .domino {
                apply(step.changes)
                chainLength += 1
            }
        }
        return false
    }

    private func refute(_ mark: DominosaMark, at place: Int) -> (step: DominosaStep, chainLength: Int)? {
        var trial = self
        trial.chainLength = 0
        trial.apply([.init(place: place, mark: mark)])
        guard trial.broken != nil || !trial.propagate() else { return nil }
        return (DominosaStep(
            technique: .refuted, changes: [.init(place: place, mark: mark == .domino ? .blocked : .domino)],
            absurdity: trial.broken), trial.chainLength)
    }

    /// A suposição de cadeia mais curta, a mais fácil de acompanhar.
    private func shortestRefutation() -> DominosaStep? {
        var best: (step: DominosaStep, chainLength: Int)?
        for place in marks.indices where marks[place] == .empty {
            for mark in [DominosaMark.domino, .blocked] {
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
            for mark in [DominosaMark.domino, .blocked] where marks[place] == .empty && broken == nil {
                guard let refutation = refute(mark, at: place) else { continue }
                apply(refutation.step.changes)
                _ = propagate()
                changed = true
            }
        }
        return changed
    }

    /// A próxima conclusão, sempre pela técnica mais simples.
    func nextStep(upTo difficulty: DominosaDifficulty) -> DominosaStep? {
        guard broken == nil else { return nil }
        if let step = directSteps().first { return step }
        if difficulty >= .medium, let step = groupSteps().first { return step }
        return difficulty >= .hard ? shortestRefutation() : nil
    }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que repetir `nextStep`, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    mutating func deduceAll(upTo difficulty: DominosaDifficulty) -> Bool {
        while propagate() {
            guard openCount > 0, difficulty >= .medium else { return true }
            let steps = groupSteps()
            if steps.isEmpty, difficulty < .hard || !refuteAll() { return true }
            for step in steps { apply(step.changes) }
        }
        return false
    }

    /// Um lugar em aberto na casa com menos deles, para dividir a busca.
    var branchingPlace: Int? {
        cellChoices.indices.filter { !isCovered[$0] }.min { cellChoices[$0] < cellChoices[$1] }.flatMap { open(structure.around[$0]).first }
    }
}
