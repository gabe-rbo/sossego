import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum NetTechnique: CaseIterable, Sendable {
    /// A posição não combina com a borda ou com o que já se sabe das vizinhas.
    case sides
    /// A posição fecharia um circuito.
    case wouldCloseLoop
    /// A posição deixaria um grupo de peças sem ligação com o resto.
    case wouldIsolate
    /// Supor a posição leva a um absurdo.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: NetDifficulty {
        switch self {
        case .sides: .easy
        case .wouldCloseLoop, .wouldIsolate: .medium
        case .refuted: .hard
        }
    }
}

/// Uma conclusão justificada. Vale em todas as soluções do tabuleiro.
public struct NetDeduction: Equatable, Sendable {
    public let technique: NetTechnique
    public let cell: GridPoint
    /// As únicas posições que ainda são possíveis para a peça.
    public let remaining: [NetPiece]
    /// Casas que justificam a conclusão.
    public let evidence: [GridPoint]

    init(_ step: NetStep, size: GridSize) {
        technique = step.technique
        cell = size.point(step.cell)
        remaining = step.choices.pieces
        evidence = step.evidence.map(size.point)
    }
}

public enum NetSolver {
    // MARK: Raciocínio humano

    public enum Outcome: Equatable, Sendable {
        /// Todas as peças foram decididas. Como cada passo é uma prova, esta é a única solução.
        case solved([NetPiece])
        /// As técnicas permitidas não bastam.
        case stuck
        /// O tabuleiro não tem solução.
        case contradiction
    }

    /// Resolve passo a passo, sempre pela técnica mais simples. Não depende da posição atual das peças.
    public static func deduce(
        _ board: NetBoard, upTo difficulty: NetDifficulty
    ) -> (steps: [NetDeduction], outcome: Outcome) {
        var position = NetPosition(board)
        position.announce()
        var steps: [NetDeduction] = []
        while position.broken == nil {
            guard let step = position.nextStep(upTo: difficulty) else {
                return (steps, position.isComplete ? .solved(position.choices.compactMap(\.only)) : .stuck)
            }
            steps.append(NetDeduction(step, size: board.size))
            position.apply(step)
            position.checkGroups()
        }
        return (steps, .contradiction)
    }

    /// O menor nível que resolve o tabuleiro, ou `nil` se nenhum resolve.
    ///
    /// Está bem definido: cada nível contém o anterior e a ordem das deduções não altera onde se chega.
    public static func difficulty(of board: NetBoard) -> NetDifficulty? {
        NetDifficulty.allCases.first { difficulty in
            var position = NetPosition(board)
            return position.deduceAll(upTo: difficulty) && position.isComplete
        }
    }

    // MARK: Busca completa

    public enum Solutions: Equatable, Sendable {
        case impossible
        /// Existe exatamente uma solução, e foi provado que não há outra.
        case unique([NetPiece])
        /// Duas ou mais.
        case multiple
        /// O limite de nós acabou antes da prova. Trate como tabuleiro recusado.
        case unproven
    }

    /// Conta as soluções até duas, visitando no máximo `nodeBudget` posições.
    /// Duas posições de uma peça contam como diferentes só se os braços ficam em lados diferentes.
    public static func solutions(of board: NetBoard, nodeBudget: Int = 20_000) -> Solutions {
        var search = Search(nodesLeft: nodeBudget)
        search.explore(NetPosition(board))
        if search.found.count > 1 { return .multiple }
        if search.ranOut { return .unproven }
        return search.found.first.map(Solutions.unique) ?? .impossible
    }

    private struct Search {
        var nodesLeft: Int
        var ranOut = false
        var found: [[NetPiece]] = []

        mutating func explore(_ start: NetPosition) {
            guard found.count < 2, !ranOut else { return }
            guard nodesLeft > 0 else {
                ranOut = true
                return
            }
            nodesLeft -= 1
            var position = start
            guard position.propagate() else { return }
            let open = position.choices.indices.filter { position.choices[$0].count > 1 }
            guard let cell = open.min(by: { position.choices[$0].count < position.choices[$1].count }) else {
                found.append(position.choices.compactMap(\.only))
                return
            }
            // Os ramos se excluem e cobrem tudo: nenhuma solução se perde nem se repete.
            for piece in position.choices[cell].pieces {
                var branch = position
                branch.restrict(cell, to: NetChoices([piece]))
                explore(branch)
            }
        }
    }
}
