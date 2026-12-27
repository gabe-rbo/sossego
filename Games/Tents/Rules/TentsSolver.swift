import SuiteCore

public enum TentsSolver {
    public enum Outcome: Equatable, Sendable {
        /// As casas com barraca. Como cada passo é uma prova, esta é a única solução.
        case solved(Set<Int>)
        /// As técnicas permitidas não bastam.
        case stuck
        /// O tabuleiro não admite solução.
        case contradiction
    }

    private static func tents(_ position: TentsPosition) -> Set<Int> {
        Set(position.marks.indices.filter { position.marks[$0] == .tent })
    }

    /// Resolve passo a passo, sempre pela técnica mais simples, a partir do tabuleiro vazio.
    public static func deduce(_ board: TentsBoard, upTo difficulty: TentsDifficulty) -> (steps: [TentsStep], outcome: Outcome) {
        var position = TentsPosition(.init(board))
        var steps: [TentsStep] = []
        while let step = position.nextStep(upTo: difficulty) {
            steps.append(step)
            position.apply(step.changes)
        }
        if position.broken != nil { return (steps, .contradiction) }
        return (steps, position.isComplete ? .solved(tents(position)) : .stuck)
    }

    /// Quantas casas o nível deixa sem decidir, ou `nil` se o tabuleiro é impossível.
    static func undecided(_ board: TentsBoard, upTo difficulty: TentsDifficulty) -> Int? {
        var position = TentsPosition(.init(board))
        return position.deduceAll(upTo: difficulty) ? position.openCount : nil
    }

    /// O menor nível que resolve o tabuleiro, ou `nil` se nenhum resolve.
    ///
    /// Está bem definido: cada nível contém o anterior e a ordem das deduções não altera onde se chega.
    public static func difficulty(of board: TentsBoard) -> TentsDifficulty? {
        TentsDifficulty.allCases.first { undecided(board, upTo: $0) == 0 }
    }

    /// As barracas da única solução, ou `nil` se não foi provado que há exatamente uma.
    ///
    /// Deduzir até o fim já é uma prova, e bem mais rápida; a busca completa só entra se o raciocínio para.
    public static func uniqueSolution(of board: TentsBoard) -> Set<Int>? {
        var position = TentsPosition(.init(board))
        guard position.deduceAll(upTo: .hard) else { return nil }
        if position.isComplete { return tents(position) }
        return if case .unique(let tents) = solutions(of: board) { tents } else { nil }
    }

    // MARK: Busca completa

    public enum Solutions: Equatable, Sendable {
        case impossible
        /// Existe exatamente uma solução, e foi provado que não há outra.
        case unique(Set<Int>)
        /// Duas ou mais.
        case multiple
        /// O limite de nós acabou antes da prova. Trate como tabuleiro recusado.
        case unproven
    }

    /// Conta as soluções até duas, visitando no máximo `nodeBudget` posições. Usa só as regras do nível fácil.
    public static func solutions(of board: TentsBoard, nodeBudget: Int = 5_000) -> Solutions {
        var search = Search(nodesLeft: nodeBudget)
        search.explore(TentsPosition(.init(board)))
        if search.found.count > 1 { return .multiple }
        if search.ranOut { return .unproven }
        return search.found.first.map(Solutions.unique) ?? .impossible
    }

    private struct Search {
        var nodesLeft: Int
        var ranOut = false
        var found: [Set<Int>] = []

        mutating func explore(_ start: TentsPosition) {
            guard found.count < 2, !ranOut else { return }
            guard nodesLeft > 0 else {
                ranOut = true
                return
            }
            nodesLeft -= 1
            var position = start
            guard position.propagate() else { return }
            guard let cell = position.branchingCell else {
                found.append(TentsSolver.tents(position))
                return
            }
            // Os dois ramos se excluem e cobrem tudo: nenhuma solução se perde nem se repete.
            for mark in [TentsMark.tent, .grass] {
                var branch = position
                branch.apply([.init(cell: cell, mark: mark)])
                if branch.broken == nil { explore(branch) }
            }
        }
    }
}
