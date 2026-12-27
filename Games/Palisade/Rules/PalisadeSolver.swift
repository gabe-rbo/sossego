import SuiteCore

public enum PalisadeSolver {
    public enum Outcome: Equatable, Sendable {
        /// Os traços com cerca, com a borda. Como cada passo é uma prova, esta é a única solução.
        case solved(Set<Int>)
        /// As técnicas permitidas não bastam.
        case stuck
        /// O tabuleiro não admite solução.
        case contradiction
    }

    private static func fences(_ position: PalisadePosition) -> Set<Int> {
        Set(position.marks.indices.filter { position.marks[$0] == .fence })
    }

    /// Resolve passo a passo, sempre pela técnica mais simples, a partir do tabuleiro vazio.
    public static func deduce(_ board: PalisadeBoard, upTo difficulty: PalisadeDifficulty) -> (steps: [PalisadeStep], outcome: Outcome) {
        var position = PalisadePosition(.init(board))
        var steps: [PalisadeStep] = []
        while let step = position.nextStep(upTo: difficulty) {
            steps.append(step)
            position.apply(step)
            if position.broken != nil { break }
        }
        if position.broken != nil { return (steps, .contradiction) }
        return (steps, position.isComplete ? .solved(fences(position)) : .stuck)
    }

    /// Os traços que o nível deixa sem decidir, ou `nil` se o tabuleiro é impossível.
    static func undecided(_ board: PalisadeBoard, upTo difficulty: PalisadeDifficulty) -> [Int]? {
        var position = PalisadePosition(.init(board))
        guard position.deduceAll(upTo: difficulty) else { return nil }
        return position.marks.indices.filter { position.marks[$0] == .empty }
    }

    /// O menor nível que resolve o tabuleiro, ou `nil` se nenhum resolve.
    ///
    /// Está bem definido: cada nível contém o anterior e a ordem das deduções não altera onde se chega.
    public static func difficulty(of board: PalisadeBoard) -> PalisadeDifficulty? {
        PalisadeDifficulty.allCases.first { undecided(board, upTo: $0)?.isEmpty == true }
    }

    /// Os traços com cerca na única solução, ou `nil` se não foi provado que há exatamente uma.
    ///
    /// Deduzir até o fim já é uma prova, e bem mais rápida; a busca completa só entra se o raciocínio para.
    public static func uniqueSolution(of board: PalisadeBoard) -> Set<Int>? {
        var position = PalisadePosition(.init(board))
        guard position.deduceAll(upTo: .hard) else { return nil }
        if position.isComplete { return fences(position) }
        return if case .unique(let fences) = solutions(of: board) { fences } else { nil }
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
    public static func solutions(of board: PalisadeBoard, nodeBudget: Int = 5_000) -> Solutions {
        var search = Search(nodesLeft: nodeBudget)
        search.explore(PalisadePosition(.init(board)))
        if search.found.count > 1 { return .multiple }
        if search.ranOut { return .unproven }
        return search.found.first.map(Solutions.unique) ?? .impossible
    }

    private struct Search {
        var nodesLeft: Int
        var ranOut = false
        var found: [Set<Int>] = []

        mutating func explore(_ start: PalisadePosition) {
            guard found.count < 2, !ranOut else { return }
            guard nodesLeft > 0 else {
                ranOut = true
                return
            }
            nodesLeft -= 1
            var position = start
            guard position.propagate() else { return }
            guard let edge = position.branchingEdge else {
                found.append(PalisadeSolver.fences(position))
                return
            }
            // Os dois ramos se excluem e cobrem tudo: nenhuma solução se perde nem se repete.
            for mark in [PalisadeMark.open, .fence] {
                var branch = position
                branch.set(mark, at: edge)
                if branch.broken == nil { explore(branch) }
            }
        }
    }
}
