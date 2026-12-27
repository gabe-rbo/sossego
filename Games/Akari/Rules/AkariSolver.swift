import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum AkariTechnique: CaseIterable, Sendable {
    /// A pista já tem todas as lâmpadas: as outras vizinhas ficam sem.
    case clueComplete
    /// A pista precisa de todas as vizinhas que restam.
    case clueNeedsAll
    /// Só resta um lugar de onde iluminar a casa.
    case onlyLightSource
    /// Uma lâmpada ali tiraria todos os lugares de onde iluminar outra casa.
    case wouldBlockLight
    /// Uma lâmpada ali deixaria a pista sem vizinhas suficientes.
    case wouldStarveClue
    /// Supor a lâmpada leva a um absurdo.
    case lampRefuted
    /// Supor a casa sem lâmpada leva a um absurdo.
    case crossRefuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: AkariDifficulty {
        switch self {
        case .clueComplete, .clueNeedsAll, .onlyLightSource: .easy
        case .wouldBlockLight, .wouldStarveClue: .medium
        case .lampRefuted, .crossRefuted: .hard
        }
    }
}

/// Uma conclusão justificada. Vale em todas as soluções compatíveis com o que já se sabia.
public struct AkariDeduction: Equatable, Sendable {
    public let technique: AkariTechnique
    /// Casas que certamente têm lâmpada.
    public let lamps: [GridPoint]
    /// Casas que certamente não têm lâmpada.
    public let crosses: [GridPoint]
    /// A pista ou a casa branca que justifica a conclusão.
    public let evidence: GridPoint

    init(_ step: AkariStep, size: GridSize) {
        technique = step.technique
        lamps = step.lamps.map(size.point)
        crosses = step.crosses.map(size.point)
        evidence = size.point(step.evidence)
    }
}

public enum AkariSolver {
    // MARK: Raciocínio humano

    public enum Outcome: Equatable, Sendable {
        /// Todas as casas foram decididas. Como cada passo é uma prova, esta é a única solução.
        case solved(lamps: [GridPoint])
        /// As técnicas permitidas não bastam.
        case stuck
        /// O tabuleiro, ou as marcas de partida, não admitem solução.
        case contradiction
    }

    /// Resolve passo a passo, sempre pela técnica mais simples, a partir das marcas de `state`.
    public static func deduce(
        from state: AkariState, upTo difficulty: AkariDifficulty
    ) -> (steps: [AkariDeduction], outcome: Outcome) {
        guard var position = AkariPosition(state) else { return ([], .contradiction) }
        var steps: [AkariDeduction] = []
        while !position.hasBrokenConstraint {
            guard let step = position.nextStep(upTo: difficulty) else {
                let lamps = position.lamps.map(state.board.size.point)
                return (steps, position.isComplete ? .solved(lamps: lamps) : .stuck)
            }
            steps.append(AkariDeduction(step, size: state.board.size))
            position.apply(step)
        }
        return (steps, .contradiction)
    }

    /// O menor nível que resolve o tabuleiro, ou `nil` se nenhum resolve.
    ///
    /// Está bem definido: cada nível contém o anterior e a ordem das deduções não altera onde se chega.
    public static func difficulty(of board: AkariBoard) -> AkariDifficulty? {
        let constraints = AkariConstraints(board)
        return AkariDifficulty.allCases.first { solves(constraints, upTo: $0) }
    }

    static func solves(_ constraints: AkariConstraints, upTo difficulty: AkariDifficulty) -> Bool {
        var position = AkariPosition(constraints)
        return position.deduceAll(upTo: difficulty) && position.isComplete
    }

    // MARK: Busca completa

    public enum Solutions: Equatable, Sendable {
        case impossible
        /// Existe exatamente uma solução, e foi provado que não há outra.
        case unique(lamps: [GridPoint])
        /// Duas ou mais.
        case multiple
        /// O limite de nós acabou antes da prova. Trate como tabuleiro recusado.
        case unproven
    }

    /// Conta as soluções até duas, visitando no máximo `nodeBudget` posições.
    public static func solutions(of board: AkariBoard, nodeBudget: Int = 20_000) -> Solutions {
        var search = Search(nodesLeft: nodeBudget)
        search.explore(AkariPosition(AkariConstraints(board)))
        if search.found.count > 1 { return .multiple }
        if search.ranOut { return .unproven }
        guard let lamps = search.found.first else { return .impossible }
        return .unique(lamps: lamps.map(board.size.point))
    }

    private struct Search {
        var nodesLeft: Int
        var ranOut = false
        var found: [[Int]] = []

        mutating func explore(_ start: AkariPosition) {
            guard found.count < 2, !ranOut else { return }
            guard nodesLeft > 0 else {
                ranOut = true
                return
            }
            nodesLeft -= 1
            var position = start
            guard position.propagate() else { return }
            // Uma casa em aberto está sempre sem luz. Sem casas escuras, tudo está decidido.
            guard let cell = position.tightestDarkCell?.open.first else {
                found.append(position.lamps)
                return
            }
            // Os dois ramos se excluem e cobrem tudo: nenhuma solução se perde nem se repete.
            var withLamp = position
            withLamp.placeLamp(cell)
            explore(withLamp)
            position.exclude(cell)
            explore(position)
        }
    }
}

extension AkariPosition {
    /// Parte das marcas do jogador. Falha se duas lâmpadas se iluminam.
    init?(_ state: AkariState) {
        self.init(AkariConstraints(state.board))
        for (cell, mark) in state.marks.enumerated() where mark == .lamp {
            guard facts[cell] == .unknown else { return nil }
            placeLamp(cell)
        }
        for (cell, mark) in state.marks.enumerated() where mark == .cross { exclude(cell) }
    }
}
