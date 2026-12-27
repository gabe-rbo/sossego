import SuiteCore

public enum DominosaSolver {
    public enum Outcome: Equatable, Sendable {
        /// Os lugares com dominó. Como cada passo é uma prova, esta é a única solução.
        case solved(Set<Int>)
        /// As técnicas permitidas não bastam.
        case stuck
        /// O tabuleiro não admite solução.
        case contradiction
    }

    private static func places(_ position: DominosaPosition) -> Set<Int> {
        Set(position.marks.indices.filter { position.marks[$0] == .domino })
    }

    /// Resolve passo a passo, sempre pela técnica mais simples, a partir do tabuleiro vazio.
    public static func deduce(_ board: DominosaBoard, upTo difficulty: DominosaDifficulty) -> (steps: [DominosaStep], outcome: Outcome) {
        var position = DominosaPosition(.init(board))
        var steps: [DominosaStep] = []
        while let step = position.nextStep(upTo: difficulty) {
            steps.append(step)
            position.apply(step.changes)
        }
        if position.broken != nil { return (steps, .contradiction) }
        return (steps, position.isComplete ? .solved(places(position)) : .stuck)
    }

    /// Quantas casas o nível deixa sem dominó, ou `nil` se o tabuleiro é impossível.
    static func undecided(_ board: DominosaBoard, upTo difficulty: DominosaDifficulty) -> Int? {
        var position = DominosaPosition(.init(board))
        return position.deduceAll(upTo: difficulty) ? position.openCount : nil
    }

    /// O menor nível que resolve o tabuleiro, ou `nil` se nenhum resolve.
    ///
    /// Está bem definido: cada nível contém o anterior e a ordem das deduções não altera onde se chega.
    public static func difficulty(of board: DominosaBoard) -> DominosaDifficulty? {
        DominosaDifficulty.allCases.first { undecided(board, upTo: $0) == 0 }
    }

    /// Os dominós da única solução, ou `nil` se não foi provado que há exatamente uma.
    ///
    /// Deduzir até o fim já é uma prova, e bem mais rápida; a busca completa só entra se o raciocínio para.
    public static func uniqueSolution(of board: DominosaBoard) -> Set<Int>? {
        var position = DominosaPosition(.init(board))
        guard position.deduceAll(upTo: .hard) else { return nil }
        if position.isComplete { return places(position) }
        return if case .unique(let places) = solutions(of: board) { places } else { nil }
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
    public static func solutions(of board: DominosaBoard, nodeBudget: Int = 5_000) -> Solutions {
        var search = Search(nodesLeft: nodeBudget)
        search.explore(DominosaPosition(.init(board)))
        if search.found.count > 1 { return .multiple }
        if search.ranOut { return .unproven }
        return search.found.first.map(Solutions.unique) ?? .impossible
    }

    private struct Search {
        var nodesLeft: Int
        var ranOut = false
        var found: [Set<Int>] = []

        mutating func explore(_ start: DominosaPosition) {
            guard found.count < 2, !ranOut else { return }
            guard nodesLeft > 0 else {
                ranOut = true
                return
            }
            nodesLeft -= 1
            var position = start
            guard position.propagate() else { return }
            guard let place = position.branchingPlace else {
                found.append(DominosaSolver.places(position))
                return
            }
            // Os dois ramos se excluem e cobrem tudo: nenhuma solução se perde nem se repete.
            for mark in [DominosaMark.domino, .blocked] {
                var branch = position
                branch.apply([.init(place: place, mark: mark)])
                if branch.broken == nil { explore(branch) }
            }
        }
    }
}
