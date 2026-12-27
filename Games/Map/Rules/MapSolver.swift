import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum MapTechnique: CaseIterable, Sendable {
    /// Só uma cor cabe na região.
    case lastColor
    /// Duas ou três regiões, todas vizinhas entre si, dividem outras tantas cores. Quem encosta em todas fica sem elas.
    case sharedColors
    /// Supor uma cor deixa outra região sem nenhuma.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: MapDifficulty {
        switch self {
        case .lastColor: .easy
        case .sharedColors: .medium
        case .refuted: .hard
        }
    }
}

/// Uma conclusão justificada: uma cor pintada ou algumas descartadas.
public struct MapDeduction: Equatable, Sendable {
    public let technique: MapTechnique
    /// O que cada região ainda pode ter.
    public let changes: [MapMove.Note]
    /// As regiões que dividem as cores ou a que ficaria sem nenhuma.
    public var evidence: [Int] = []
    public var supposed: MapColor?
}

/// O que se sabe em um momento do raciocínio.
struct MapPosition: Sendable {
    let neighbors: [[Int]]
    private(set) var candidates: [MapColors]
    private(set) var colors: [MapColor?]
    private(set) var emptyCount: Int
    /// A primeira região sem nenhuma cor possível.
    private(set) var broken: Int?
    /// Cores pintadas por `propagate`: o tamanho da cadeia de raciocínio.
    private(set) var chainLength = 0

    init(_ board: MapBoard) {
        neighbors = board.neighbors
        candidates = Array(repeating: .all, count: board.regionCount)
        colors = Array(repeating: nil, count: board.regionCount)
        emptyCount = board.regionCount
        for (region, color) in board.givens.enumerated() { if let color { paint(color, at: region) } }
    }

    var isComplete: Bool { emptyCount == 0 && broken == nil }

    mutating func restrict(_ region: Int, to allowed: MapColors) {
        candidates[region].formIntersection(allowed)
        if candidates[region].isEmpty, broken == nil { broken = region }
    }

    mutating func paint(_ color: MapColor, at region: Int) {
        guard colors[region] == nil else { return }
        restrict(region, to: MapColors(color))
        colors[region] = color
        emptyCount -= 1
        for other in neighbors[region] { restrict(other, to: MapColors.all.subtracting(MapColors(color))) }
    }

    mutating func apply(_ step: MapDeduction) {
        for change in step.changes {
            if step.technique == .lastColor, let color = change.colors.single {
                paint(color, at: change.region)
            } else {
                restrict(change.region, to: change.colors)
            }
        }
    }

    /// Pinta tudo o que só tem uma cor possível. Devolve `false` se alguma região ficou sem nenhuma.
    mutating func propagate() -> Bool {
        while broken == nil, let region = colors.indices.first(where: { colors[$0] == nil && candidates[$0].single != nil }) {
            paint(candidates[region].single!, at: region)
            chainLength += 1
        }
        return broken == nil
    }

    private func sharedStep() -> MapDeduction? {
        func step(_ group: [Int]) -> MapDeduction? {
            let union = group.reduce(into: MapColors()) { $0.formUnion(candidates[$1]) }
            guard union.count == group.count else { return nil }
            let common = group.dropFirst().reduce(Set(neighbors[group[0]])) { $0.intersection(neighbors[$1]) }
            let changes = common.sorted().filter { colors[$0] == nil && !candidates[$0].isDisjoint(with: union) }
                .map { MapMove.Note(region: $0, colors: candidates[$0].subtracting(union)) }
            return changes.isEmpty ? nil : MapDeduction(technique: .sharedColors, changes: changes, evidence: group)
        }
        let open = colors.indices.filter { colors[$0] == nil && candidates[$0].count <= 3 }
        for a in open where candidates[a].count == 2 {
            for b in neighbors[a] where b > a && candidates[b] == candidates[a] {
                if let step = step([a, b]) { return step }
            }
        }
        for a in open {
            for b in neighbors[a] where b > a && colors[b] == nil {
                for c in neighbors[a] where c > b && colors[c] == nil && neighbors[b].contains(c) {
                    if let step = step([a, b, c]) { return step }
                }
            }
        }
        return nil
    }

    private func refute(_ color: MapColor, at region: Int) -> (step: MapDeduction, chainLength: Int)? {
        var trial = self
        trial.chainLength = 0
        trial.paint(color, at: region)
        guard !trial.propagate() else { return nil }
        let rest = candidates[region].subtracting(MapColors(color))
        return (MapDeduction(
            technique: .refuted, changes: [.init(region: region, colors: rest)], evidence: [trial.broken!],
            supposed: color), trial.chainLength)
    }

    /// Com `shortest`, a suposição de cadeia mais curta, a mais fácil de acompanhar; senão, a primeira.
    private func refutation(shortest: Bool) -> MapDeduction? {
        var best: (step: MapDeduction, chainLength: Int)?
        for region in colors.indices where colors[region] == nil {
            for color in candidates[region].colors {
                guard let found = refute(color, at: region) else { continue }
                if !shortest { return found.step }
                if found.chainLength < best?.chainLength ?? .max { best = found }
            }
        }
        return best?.step
    }

    /// A próxima conclusão, sempre pela técnica mais simples.
    func nextStep(upTo difficulty: MapDifficulty) -> MapDeduction? {
        if let region = colors.indices.first(where: { colors[$0] == nil && candidates[$0].single != nil }) {
            return MapDeduction(technique: .lastColor, changes: [.init(region: region, colors: candidates[region])])
        }
        guard difficulty >= .medium else { return nil }
        return sharedStep() ?? (difficulty >= .hard ? refutation(shortest: true) : nil)
    }

    /// Deduz tudo o que o nível permite. Devolve `false` se achou um absurdo.
    ///
    /// Chega ao mesmo ponto que repetir `nextStep`, só que mais depressa: saber mais nunca invalida
    /// uma conclusão, então a ordem não altera o resultado.
    mutating func deduceAll(upTo difficulty: MapDifficulty) -> Bool {
        while propagate() {
            guard emptyCount > 0, difficulty >= .medium,
                  let step = sharedStep() ?? (difficulty >= .hard ? refutation(shortest: false) : nil)
            else { return true }
            apply(step)
        }
        return false
    }

    /// A região sem cor com menos cores possíveis e mais vizinhas, para dividir a busca.
    var branchingRegion: Int? {
        colors.indices.filter { colors[$0] == nil }
            .min { (candidates[$0].count, -neighbors[$0].count) < (candidates[$1].count, -neighbors[$1].count) }
    }
}

public enum MapSolver {
    public enum Outcome: Equatable, Sendable {
        /// Todas as regiões foram decididas. Como cada passo é uma prova, esta é a única solução.
        case solved([MapColor])
        /// As técnicas permitidas não bastam.
        case stuck
        /// O mapa, ou as cores de partida, não admitem solução.
        case contradiction
    }

    /// Resolve passo a passo, sempre pela técnica mais simples, só com as cores impressas.
    public static func deduce(_ board: MapBoard, upTo difficulty: MapDifficulty) -> (steps: [MapDeduction], outcome: Outcome) {
        var position = MapPosition(board)
        var steps: [MapDeduction] = []
        while position.broken == nil {
            guard let step = position.nextStep(upTo: difficulty) else {
                return (steps, position.isComplete ? .solved(position.colors.compactMap(\.self)) : .stuck)
            }
            steps.append(step)
            position.apply(step)
        }
        return (steps, .contradiction)
    }

    /// Quantas regiões o nível deixa sem cor, ou `nil` se o mapa é impossível.
    static func undecided(_ board: MapBoard, upTo difficulty: MapDifficulty) -> Int? {
        var position = MapPosition(board)
        return position.deduceAll(upTo: difficulty) ? position.emptyCount : nil
    }

    /// O menor nível que resolve o mapa, ou `nil` se nenhum resolve.
    ///
    /// Está bem definido: cada nível contém o anterior e a ordem das deduções não altera onde se chega.
    public static func difficulty(of board: MapBoard) -> MapDifficulty? {
        MapDifficulty.allCases.first { undecided(board, upTo: $0) == 0 }
    }

    // MARK: Busca completa

    public enum Solutions: Equatable, Sendable {
        case impossible
        /// Existe exatamente uma solução, e foi provado que não há outra.
        case unique([MapColor])
        /// Duas ou mais.
        case multiple
        /// O limite de nós acabou antes da prova. Trate como mapa recusado.
        case unproven
    }

    /// Conta as soluções até duas, visitando no máximo `nodeBudget` posições. Só pinta o que tem uma cor possível.
    public static func solutions(of board: MapBoard, nodeBudget: Int = 20_000) -> Solutions {
        var search = Search(nodesLeft: nodeBudget)
        search.explore(MapPosition(board))
        if search.found.count > 1 { return .multiple }
        if search.ranOut { return .unproven }
        return search.found.first.map(Solutions.unique) ?? .impossible
    }

    private struct Search {
        var nodesLeft: Int
        var ranOut = false
        var found: [[MapColor]] = []

        mutating func explore(_ start: MapPosition) {
            guard found.count < 2, !ranOut else { return }
            guard nodesLeft > 0 else {
                ranOut = true
                return
            }
            nodesLeft -= 1
            var position = start
            guard position.propagate() else { return }
            guard let region = position.branchingRegion else {
                found.append(position.colors.compactMap(\.self))
                return
            }
            // Os ramos se excluem e cobrem tudo: nenhuma solução se perde nem se repete.
            for color in position.candidates[region].colors {
                var branch = position
                branch.paint(color, at: region)
                explore(branch)
            }
        }
    }
}
