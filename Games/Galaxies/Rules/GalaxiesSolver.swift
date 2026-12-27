import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum GalaxiesTechnique: CaseIterable, Sendable {
    /// Nenhuma outra galáxia alcança a casa.
    case onlyReach
    /// Sem a casa, a galáxia ficaria em dois pedaços.
    case passage
    /// Supor que a casa é de outra galáxia leva a um absurdo.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: GalaxiesDifficulty {
        switch self {
        case .onlyReach: .easy
        case .passage: .medium
        case .refuted: .hard
        }
    }
}

/// Uma conclusão justificada. Vale em todas as soluções compatíveis com o que já se sabia.
public struct GalaxiesDeduction: Equatable, Sendable {
    /// O que a suposição contrária quebraria.
    public enum Absurdity: Equatable, Sendable {
        /// Nenhuma galáxia alcançaria a casa.
        case orphan(GridPoint)
        /// A galáxia ficaria em dois pedaços.
        case split(Int)
    }

    public let technique: GalaxiesTechnique
    public let galaxy: Int
    /// As casas que passam a ser da galáxia, sempre com as que ficam do outro lado do ponto.
    public let cells: [GridPoint]
    public let absurdity: Absurdity?

    init(_ step: GalaxiesStep, _ constraints: GalaxiesConstraints) {
        technique = step.technique
        galaxy = step.galaxy
        cells = constraints.points(step.cells)
        absurdity = switch step.absurdity {
        case .cell(let bit): .orphan(constraints.point(bit))
        case .galaxy(let galaxy): .split(galaxy)
        case nil: nil
        }
    }
}

public enum GalaxiesSolver {
    // MARK: Raciocínio humano

    public enum Outcome: Equatable, Sendable {
        /// Todas as casas foram decididas. Como cada passo é uma prova, esta é a única solução.
        case solved([Int])
        /// As técnicas permitidas não bastam.
        case stuck
        /// O tabuleiro, ou as casas de partida, não admitem solução.
        case contradiction
    }

    /// Resolve passo a passo, sempre pela técnica mais simples, a partir das casas de `state`.
    public static func deduce(
        from state: GalaxiesState, upTo difficulty: GalaxiesDifficulty
    ) -> (steps: [GalaxiesDeduction], outcome: Outcome) {
        var position = GalaxiesPosition(state)
        var steps: [GalaxiesDeduction] = []
        while position.broken == nil {
            guard let step = position.nextStep(upTo: difficulty) else {
                return (steps, position.isComplete ? .solved(position.owners) : .stuck)
            }
            steps.append(GalaxiesDeduction(step, position.constraints))
            position.apply(step)
        }
        return (steps, .contradiction)
    }

    /// O menor nível que resolve o tabuleiro, ou `nil` se nenhum resolve.
    ///
    /// Está bem definido: cada nível contém o anterior e a ordem das deduções não altera onde se chega.
    public static func difficulty(of board: GalaxiesBoard) -> GalaxiesDifficulty? {
        let constraints = GalaxiesConstraints(board)
        return GalaxiesDifficulty.allCases.first { undecided(constraints, upTo: $0)?.isEmpty == true }
    }

    /// As casas que o nível deixa em aberto, ou `nil` se o tabuleiro é impossível.
    static func undecided(_ constraints: GalaxiesConstraints, upTo difficulty: GalaxiesDifficulty) -> CellMask? {
        var position = GalaxiesPosition(constraints)
        return position.deduceAll(upTo: difficulty) ? position.undecided : nil
    }

    // MARK: Busca completa

    public enum Solutions: Equatable, Sendable {
        case impossible
        /// Existe exatamente uma solução, e foi provado que não há outra. A galáxia de cada casa.
        case unique([Int])
        /// Duas ou mais.
        case multiple
        /// O limite de nós acabou antes da prova. Trate como tabuleiro recusado.
        case unproven
    }

    /// Conta as soluções até duas, visitando no máximo `nodeBudget` posições.
    public static func solutions(of board: GalaxiesBoard, nodeBudget: Int = 5_000) -> Solutions {
        var search = Search(nodesLeft: nodeBudget)
        search.explore(GalaxiesPosition(GalaxiesConstraints(board)))
        if search.found.count > 1 { return .multiple }
        if search.ranOut { return .unproven }
        return search.found.first.map(Solutions.unique) ?? .impossible
    }

    private struct Search {
        var nodesLeft: Int
        var ranOut = false
        var found: [[Int]] = []

        mutating func explore(_ start: GalaxiesPosition) {
            guard found.count < 2, !ranOut else { return }
            guard nodesLeft > 0 else {
                ranOut = true
                return
            }
            nodesLeft -= 1
            var position = start
            guard position.propagate() else { return }
            guard let (cell, galaxies) = position.branching else {
                found.append(position.owners)
                return
            }
            // Os ramos se excluem e cobrem tudo: nenhuma solução se perde nem se repete.
            for galaxy in galaxies {
                var branch = position
                branch.settle(cell, galaxy)
                explore(branch)
            }
        }
    }
}

extension GalaxiesPosition {
    /// Parte das casas do jogador.
    init(_ state: GalaxiesState) {
        self.init(GalaxiesConstraints(state.board))
        var claimed = owned
        for cell in state.board.size.points {
            if let galaxy = state[cell] { claimed[galaxy].insert(constraints.bit(cell)) }
        }
        for galaxy in claimed.indices where claimed[galaxy] != owned[galaxy] {
            apply(GalaxiesStep(technique: .onlyReach, galaxy: galaxy, cells: claimed[galaxy] - owned[galaxy]))
        }
    }

    /// A galáxia de cada casa, linha por linha. Só vale com tudo decidido.
    var owners: [Int] {
        constraints.board.size.points.map { cell in
            owned.firstIndex { $0.contains(constraints.bit(cell)) }!
        }
    }
}
