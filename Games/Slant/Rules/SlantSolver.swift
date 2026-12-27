import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum SlantTechnique: CaseIterable, Sendable {
    /// O número já tem todas as diagonais: as outras casas em volta ficam de costas para ele.
    case clueComplete
    /// O número precisa de todas as casas que restam em volta.
    case clueNeedsAll
    /// A outra diagonal fecharia um laço.
    case wouldCloseLoop
    /// Dois números vizinhos, olhados juntos, só se cumprem de um jeito.
    case neighboringClues
    /// Supor a outra diagonal leva a um absurdo.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: SlantDifficulty {
        switch self {
        case .clueComplete, .clueNeedsAll, .wouldCloseLoop: .easy
        case .neighboringClues: .medium
        case .refuted: .hard
        }
    }
}

/// Uma conclusão justificada. Vale em todas as soluções compatíveis com o que já se sabia.
public struct SlantDeduction: Equatable, Sendable {
    public let technique: SlantTechnique
    public let changes: [SlantMove.Change]
    /// Cantos numerados que justificam a conclusão.
    public let corners: [GridPoint]
    /// Casas do laço que se fecharia, inclusive a da conclusão quando o laço passa por ela.
    public let loop: [GridPoint]

    init(_ step: SlantStep, _ constraints: SlantConstraints) {
        technique = step.technique
        changes = step.changes.map { SlantMove.Change(cell: constraints.size.point($0.cell), slope: $0.slope) }
        corners = step.corners.map(constraints.corners.point)
        loop = step.loop.map(constraints.size.point)
    }
}

public enum SlantSolver {
    // MARK: Raciocínio humano

    public enum Outcome: Equatable, Sendable {
        /// Todas as casas foram decididas. Como cada passo é uma prova, esta é a única solução.
        case solved([SlantSlope])
        /// As técnicas permitidas não bastam.
        case stuck
        /// O tabuleiro, ou as diagonais de partida, não admitem solução.
        case contradiction
    }

    /// Resolve passo a passo, sempre pela técnica mais simples, a partir das diagonais de `state`.
    public static func deduce(
        from state: SlantState, upTo difficulty: SlantDifficulty
    ) -> (steps: [SlantDeduction], outcome: Outcome) {
        var position = SlantPosition(state)
        var steps: [SlantDeduction] = []
        while !position.hasBrokenConstraint {
            guard let step = position.nextStep(upTo: difficulty) else {
                return (steps, position.isComplete ? .solved(position.facts.compactMap(\.self)) : .stuck)
            }
            steps.append(SlantDeduction(step, position.constraints))
            position.apply(step)
        }
        return (steps, .contradiction)
    }

    /// O menor nível que resolve o tabuleiro, ou `nil` se nenhum resolve.
    ///
    /// Está bem definido: cada nível contém o anterior e a ordem das deduções não altera onde se chega.
    public static func difficulty(of board: SlantBoard) -> SlantDifficulty? {
        let constraints = SlantConstraints(board)
        return SlantDifficulty.allCases.first { solves(constraints, upTo: $0) }
    }

    static func solves(_ constraints: SlantConstraints, upTo difficulty: SlantDifficulty) -> Bool {
        var position = SlantPosition(constraints)
        return position.deduceAll(upTo: difficulty) && position.isComplete
    }

    // MARK: Busca completa

    public enum Solutions: Equatable, Sendable {
        case impossible
        /// Existe exatamente uma solução, e foi provado que não há outra.
        case unique([SlantSlope])
        /// Duas ou mais.
        case multiple
        /// O limite de nós acabou antes da prova. Trate como tabuleiro recusado.
        case unproven
    }

    /// Conta as soluções até duas, visitando no máximo `nodeBudget` posições.
    public static func solutions(of board: SlantBoard, nodeBudget: Int = 20_000) -> Solutions {
        var search = Search(nodesLeft: nodeBudget)
        search.explore(SlantPosition(SlantConstraints(board)))
        if search.found.count > 1 { return .multiple }
        if search.ranOut { return .unproven }
        return search.found.first.map(Solutions.unique) ?? .impossible
    }

    private struct Search {
        var nodesLeft: Int
        var ranOut = false
        var found: [[SlantSlope]] = []

        mutating func explore(_ start: SlantPosition) {
            guard found.count < 2, !ranOut else { return }
            guard nodesLeft > 0 else {
                ranOut = true
                return
            }
            nodesLeft -= 1
            var position = start
            guard position.propagate() else { return }
            guard let cell = position.branchingCell else {
                found.append(position.facts.compactMap(\.self))
                return
            }
            // Os dois ramos se excluem e cobrem tudo: nenhuma solução se perde nem se repete.
            for slope in SlantSlope.allCases {
                var branch = position
                branch.settle(cell, slope)
                explore(branch)
            }
        }
    }
}

extension SlantPosition {
    /// Parte das diagonais do jogador. Se elas fecham um laço, a posição já nasce quebrada.
    init(_ state: SlantState) {
        self.init(SlantConstraints(state.board))
        for (cell, slope) in state.slopes.enumerated() {
            if let slope { settle(cell, slope) }
        }
    }
}
