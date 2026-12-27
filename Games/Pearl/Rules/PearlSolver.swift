import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum PearlTechnique: CaseIterable, Sendable {
    /// O que é igual em todas as formas de o laço passar por uma pérola.
    case pearl
    /// Uma linha chegou a uma casa que só tem uma saída.
    case lineContinues
    /// A casa já tem as suas duas linhas.
    case cellComplete
    /// Um traço que não leva a lugar nenhum.
    case deadEnd
    /// O traço fecharia um laço e deixaria algo de fora.
    case wouldCloseLoop
    /// Uma pérola junto com as casas vizinhas.
    case pearlAndNeighbors
    /// Supor o contrário leva a um absurdo.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: PearlDifficulty {
        switch self {
        case .pearl, .lineContinues, .cellComplete, .deadEnd, .wouldCloseLoop: .easy
        case .pearlAndNeighbors: .medium
        case .refuted: .hard
        }
    }
}

/// Uma conclusão justificada. Vale em todas as soluções compatíveis com o que já se sabia.
public struct PearlDeduction: Equatable, Sendable {
    public let technique: PearlTechnique
    /// Linhas certas e traços certamente vazios (`blocked`).
    public let changes: [PearlMove.Change]
    /// A pérola que justifica a conclusão.
    public let pearl: GridPoint?
    /// Outras casas que justificam a conclusão.
    public let cells: [GridPoint]
    /// Linhas do caminho que fecharia antes da hora.
    public let path: [Int]

    init(_ step: PearlStep, _ board: PearlBoard) {
        technique = step.technique
        changes = step.changes.map { .init(edge: $0.edge, mark: $0.isLine ? .line : .blocked) }
        pearl = step.pearl.map(board.size.point)
        cells = step.cells.map(board.size.point)
        path = step.path
    }
}

public enum PearlSolver {
    // MARK: Raciocínio humano

    public enum Outcome: Equatable, Sendable {
        /// O laço fechou. Como cada passo é uma prova, esta é a única solução. Traz os traços com linha.
        case solved(Set<Int>)
        /// As técnicas permitidas não bastam.
        case stuck
        /// O tabuleiro, ou as marcas de partida, não admitem solução.
        case contradiction
    }

    /// Resolve passo a passo, sempre pela técnica mais simples, a partir das marcas de `state`.
    public static func deduce(
        from state: PearlState, upTo difficulty: PearlDifficulty
    ) -> (steps: [PearlDeduction], outcome: Outcome) {
        var position = PearlPosition(state)
        var steps: [PearlDeduction] = []
        while true {
            position.check()
            if position.broken != nil { return (steps, .contradiction) }
            if position.isComplete { return (steps, .solved(position.lines)) }
            guard let step = position.nextStep(upTo: difficulty) else { return (steps, .stuck) }
            steps.append(PearlDeduction(step, state.board))
            position.apply(step)
        }
    }

    /// O menor nível que resolve o tabuleiro, ou `nil` se nenhum resolve.
    ///
    /// Está bem definido: cada nível contém o anterior e a ordem das deduções não altera onde se chega.
    public static func difficulty(of board: PearlBoard) -> PearlDifficulty? {
        PearlDifficulty.allCases.first { difficulty in
            var position = PearlPosition(board)
            return position.deduceAll(upTo: difficulty) && position.isComplete
        }
    }

    // MARK: Busca completa

    public enum Solutions: Equatable, Sendable {
        case impossible
        /// Existe exatamente uma solução, e foi provado que não há outra. Traz os traços com linha.
        case unique(Set<Int>)
        /// Duas ou mais.
        case multiple
        /// O limite de nós acabou antes da prova. Trate como tabuleiro recusado.
        case unproven
    }

    /// Conta as soluções até duas, visitando no máximo `nodeBudget` posições.
    public static func solutions(of board: PearlBoard, nodeBudget: Int = 2_000) -> Solutions {
        var search = Search(nodesLeft: nodeBudget)
        search.explore(PearlPosition(board))
        if search.found.count > 1 { return .multiple }
        if search.ranOut { return .unproven }
        return search.found.first.map(Solutions.unique) ?? .impossible
    }

    private struct Search {
        var nodesLeft: Int
        var ranOut = false
        var found: [Set<Int>] = []

        mutating func explore(_ start: PearlPosition) {
            guard found.count < 2, !ranOut else { return }
            guard nodesLeft > 0 else {
                ranOut = true
                return
            }
            nodesLeft -= 1
            var position = start
            guard position.propagate() else { return }
            // Antes de dividir, descarta os traços em que um dos ramos morre logo.
            var before = Int.max
            while position.undecided < before {
                before = position.undecided
                guard position.refuteAll() else { return }
            }
            guard !position.isComplete, let edge = position.branchingEdge else {
                found.append(position.lines)
                return
            }
            // Os dois ramos se excluem e cobrem tudo: nenhuma solução se perde nem se repete.
            for isLine in [true, false] {
                var branch = position
                branch.set(edge, isLine: isLine)
                explore(branch)
            }
        }
    }
}

extension PearlPosition {
    /// Parte das marcas do jogador.
    init(_ state: PearlState) {
        self.init(state.board)
        for (edge, mark) in state.marks.enumerated() where mark != .empty { set(edge, isLine: mark == .line) }
    }

    var lines: Set<Int> { Set((0..<constraints.edgeCells.count / 2).filter(hasLine)) }
}
