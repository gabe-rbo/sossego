import SuiteCore

/// O argumento usado em uma dedução. Nenhum deles parte da ideia de que a solução é única.
public enum LoopTechnique: CaseIterable, Sendable {
    /// O número precisa de todos os traços que restam em volta dele.
    case clueNeedsAll
    /// Uma linha chegou a um canto que só tem uma saída.
    case lineContinues
    /// O número já tem todas as suas linhas.
    case clueComplete
    /// O canto já tem as suas duas linhas.
    case cornerComplete
    /// Um traço que não leva a lugar nenhum.
    case deadEnd
    /// O traço fecharia um laço e deixaria algo de fora.
    case wouldCloseLoop
    /// Um número junto com os seus quatro cantos.
    case clueAndCorners
    /// Supor o contrário leva a um absurdo.
    case refuted

    /// O nível mais baixo em que a técnica é usada.
    public var difficulty: LoopDifficulty {
        switch self {
        case .clueNeedsAll, .lineContinues, .clueComplete, .cornerComplete, .deadEnd, .wouldCloseLoop: .easy
        case .clueAndCorners: .medium
        case .refuted: .hard
        }
    }
}

/// Uma conclusão justificada. Vale em todas as soluções compatíveis com o que já se sabia.
public struct LoopDeduction: Equatable, Sendable {
    public let technique: LoopTechnique
    /// Linhas certas e traços certamente vazios (`blocked`).
    public let changes: [LoopMove.Change]
    /// Casas com número que justificam a conclusão.
    public let cells: [GridPoint]
    /// Cantos que justificam a conclusão.
    public let corners: [GridPoint]
    /// Linhas do caminho que fecharia antes da hora.
    public let path: [Int]

    init(_ step: LoopStep, _ board: LoopBoard) {
        technique = step.technique
        changes = step.changes.map { .init(edge: $0.edge, mark: $0.isLine ? .line : .blocked) }
        cells = step.cells.map(board.size.point)
        corners = step.corners.map(board.corners.point)
        path = step.path
    }
}

public enum LoopSolver {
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
        from state: LoopState, upTo difficulty: LoopDifficulty
    ) -> (steps: [LoopDeduction], outcome: Outcome) {
        var position = LoopPosition(state)
        var steps: [LoopDeduction] = []
        while true {
            position.check()
            if position.broken != nil { return (steps, .contradiction) }
            if position.isComplete { return (steps, .solved(position.lines)) }
            guard let step = position.nextStep(upTo: difficulty) else { return (steps, .stuck) }
            steps.append(LoopDeduction(step, state.board))
            position.apply(step)
        }
    }

    /// O menor nível que resolve o tabuleiro, ou `nil` se nenhum resolve.
    ///
    /// Está bem definido: cada nível contém o anterior e a ordem das deduções não altera onde se chega.
    public static func difficulty(of board: LoopBoard) -> LoopDifficulty? {
        LoopDifficulty.allCases.first { difficulty in
            var position = LoopPosition(board)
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
    public static func solutions(of board: LoopBoard, nodeBudget: Int = 2_000) -> Solutions {
        var search = Search(nodesLeft: nodeBudget)
        search.explore(LoopPosition(board))
        if search.found.count > 1 { return .multiple }
        if search.ranOut { return .unproven }
        return search.found.first.map(Solutions.unique) ?? .impossible
    }

    private struct Search {
        var nodesLeft: Int
        var ranOut = false
        var found: [Set<Int>] = []

        mutating func explore(_ start: LoopPosition) {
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

extension LoopPosition {
    /// Parte das marcas do jogador.
    init(_ state: LoopState) {
        self.init(state.board)
        for (edge, mark) in state.marks.enumerated() where mark != .empty { set(edge, isLine: mark == .line) }
    }

    var lines: Set<Int> { Set((0..<constraints.edgeCells.count / 2).filter(hasLine)) }
}
