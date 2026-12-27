import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum BridgesTechnique: CaseIterable, Sendable {
    /// Mesmo com o máximo nas outras ligações, a ilha precisa de pontes nesta.
    case islandNeeds
    /// O que já está certo na ilha limita as pontes desta ligação.
    case islandLimits
    /// É a única saída de um grupo de ilhas.
    case onlyExit
    /// Tantas pontes completariam um grupo separado do resto.
    case wouldIsolate
    /// Supor um número de pontes leva a um absurdo.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: BridgesDifficulty {
        switch self {
        case .islandNeeds, .islandLimits: .easy
        case .onlyExit, .wouldIsolate: .medium
        case .refuted: .hard
        }
    }
}

/// Uma conclusão justificada. Vale em todas as soluções compatíveis com o que já se sabia.
public struct BridgesDeduction: Equatable, Sendable {
    public struct Limit: Equatable, Sendable {
        /// Índice em `BridgesBoard.links`.
        public let link: Int
        /// Quantas pontes ainda são possíveis.
        public let range: ClosedRange<Int>
    }

    public let technique: BridgesTechnique
    public let limits: [Limit]
    /// Ilhas que justificam a conclusão.
    public let evidence: [GridPoint]

    init(_ step: BridgesStep, _ constraints: BridgesConstraints) {
        technique = step.technique
        limits = step.limits.map { Limit(link: $0.link, range: $0.range) }
        evidence = step.evidence.map { constraints.islands[$0] }
    }
}

public enum BridgesSolver {
    // MARK: Raciocínio humano

    public enum Outcome: Equatable, Sendable {
        /// Todas as ligações foram decididas. Como cada passo é uma prova, esta é a única solução.
        case solved([Int])
        /// As técnicas permitidas não bastam.
        case stuck
        /// O tabuleiro, ou as marcas de partida, não admitem solução.
        case contradiction
    }

    /// Resolve passo a passo, sempre pela técnica mais simples, a partir das marcas de `state`.
    public static func deduce(
        from state: BridgesState, upTo difficulty: BridgesDifficulty
    ) -> (steps: [BridgesDeduction], outcome: Outcome) {
        var position = BridgesPosition(state)
        var steps: [BridgesDeduction] = []
        while true {
            position.checkGroups()
            if position.hasBrokenConstraint { return (steps, .contradiction) }
            guard let step = position.nextStep(upTo: difficulty) else {
                return (steps, position.isComplete ? .solved(position.low) : .stuck)
            }
            steps.append(BridgesDeduction(step, position.constraints))
            position.apply(step)
        }
    }

    /// O menor nível que resolve o tabuleiro, ou `nil` se nenhum resolve.
    ///
    /// Está bem definido: cada nível contém o anterior e a ordem das deduções não altera onde se chega.
    public static func difficulty(of board: BridgesBoard) -> BridgesDifficulty? {
        BridgesDifficulty.allCases.first { difficulty in
            var position = BridgesPosition(board)
            return position.deduceAll(upTo: difficulty) && position.isComplete
        }
    }

    // MARK: Busca completa

    public enum Solutions: Equatable, Sendable {
        case impossible
        /// Existe exatamente uma solução, e foi provado que não há outra. Traz as pontes de cada ligação.
        case unique([Int])
        /// Duas ou mais.
        case multiple
        /// O limite de nós acabou antes da prova. Trate como tabuleiro recusado.
        case unproven
    }

    /// Conta as soluções até duas, visitando no máximo `nodeBudget` posições.
    public static func solutions(of board: BridgesBoard, nodeBudget: Int = 20_000) -> Solutions {
        var search = Search(nodesLeft: nodeBudget)
        search.explore(BridgesPosition(board))
        if search.found.count > 1 { return .multiple }
        if search.ranOut { return .unproven }
        return search.found.first.map(Solutions.unique) ?? .impossible
    }

    private struct Search {
        var nodesLeft: Int
        var ranOut = false
        var found: [[Int]] = []

        mutating func explore(_ start: BridgesPosition) {
            guard found.count < 2, !ranOut else { return }
            guard nodesLeft > 0 else {
                ranOut = true
                return
            }
            nodesLeft -= 1
            var position = start
            guard position.propagate() else { return }
            guard let link = position.branchingLink else {
                found.append(position.low)
                return
            }
            // Os ramos se excluem e cobrem tudo: nenhuma solução se perde nem se repete.
            for bridges in position.low[link]...position.high[link] {
                var branch = position
                branch.limit(link, to: bridges...bridges)
                explore(branch)
            }
        }
    }
}

extension BridgesPosition {
    /// Parte das marcas do jogador: as pontes já postas são o mínimo, e uma ligação com × fica fechada.
    init(_ state: BridgesState) {
        self.init(state.board)
        for (link, mark) in state.marks.enumerated() {
            limit(link, to: mark == .blocked ? 0...0 : mark.bridges...BridgesRules.mostBridges)
        }
    }
}
