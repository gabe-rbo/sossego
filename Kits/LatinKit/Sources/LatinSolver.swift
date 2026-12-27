public enum LatinSolver {
    // MARK: Raciocínio humano

    public enum Outcome: Equatable, Sendable {
        /// Todas as casas foram decididas. Como cada passo é uma prova, esta é a única solução.
        case solved([Int])
        /// As técnicas permitidas não bastam.
        case stuck
        /// O enunciado, ou os números de partida, não admitem solução.
        case contradiction
    }

    /// Resolve passo a passo, sempre pela técnica mais simples, a partir de alguns números escritos.
    public static func deduce(
        _ puzzle: LatinPuzzle, from values: [Int]? = nil, upTo difficulty: LatinDifficulty
    ) -> (steps: [LatinStep], outcome: Outcome) {
        var position = LatinPosition(LatinPosition.Structure(puzzle))
        for (cell, digit) in (values ?? []).enumerated() where digit != 0 { position.place(digit, at: cell) }
        var steps: [LatinStep] = []
        while !position.hasBrokenConstraint {
            guard let step = position.nextStep(upTo: difficulty) else {
                return (steps, position.isComplete ? .solved(position.values) : .stuck)
            }
            steps.append(step)
            position.apply(step)
        }
        return (steps, .contradiction)
    }

    /// O menor nível que resolve o enunciado, ou `nil` se nenhum resolve.
    ///
    /// Está bem definido: cada nível contém o anterior e a ordem das deduções não altera onde se chega.
    public static func difficulty(of puzzle: LatinPuzzle) -> LatinDifficulty? {
        LatinDifficulty.allCases.first { undecided(puzzle, upTo: $0)?.isEmpty == true }
    }

    /// As casas que o nível deixa vazias, ou `nil` se o enunciado é impossível.
    public static func undecided(_ puzzle: LatinPuzzle, upTo difficulty: LatinDifficulty) -> [Int]? {
        var position = LatinPosition(LatinPosition.Structure(puzzle))
        guard position.deduceAll(upTo: difficulty) else { return nil }
        return position.values.indices.filter { position.values[$0] == 0 }
    }

    /// A única solução, ou `nil` se não foi provado que há exatamente uma.
    ///
    /// Deduzir até o fim já é uma prova, e bem mais rápida; a busca completa só entra se o raciocínio para.
    public static func uniqueSolution(of puzzle: LatinPuzzle) -> [Int]? {
        var position = LatinPosition(LatinPosition.Structure(puzzle))
        guard position.deduceAll(upTo: .hard) else { return nil }
        if position.isComplete { return position.values }
        return if case .unique(let values) = solutions(of: puzzle) { values } else { nil }
    }

    // MARK: Busca completa

    public enum Solutions: Equatable, Sendable {
        case impossible
        /// Existe exatamente uma solução, e foi provado que não há outra.
        case unique([Int])
        /// Duas ou mais.
        case multiple
        /// O limite de nós acabou antes da prova. Trate como enunciado recusado.
        case unproven
    }

    /// Conta as soluções até duas, visitando no máximo `nodeBudget` posições.
    ///
    /// Usa só o que uma casa, uma linha ou uma pista dizem sozinhas, sem as técnicas de grupos e de suposição.
    public static func solutions(of puzzle: LatinPuzzle, nodeBudget: Int = 20_000) -> Solutions {
        var search = Search(nodesLeft: nodeBudget)
        search.explore(LatinPosition(LatinPosition.Structure(puzzle)))
        if search.found.count > 1 { return .multiple }
        if search.ranOut { return .unproven }
        return search.found.first.map(Solutions.unique) ?? .impossible
    }

    private struct Search {
        var nodesLeft: Int
        var ranOut = false
        var found: [[Int]] = []

        mutating func explore(_ start: LatinPosition) {
            guard found.count < 2, !ranOut else { return }
            guard nodesLeft > 0 else {
                ranOut = true
                return
            }
            nodesLeft -= 1
            var position = start
            guard position.deduceAll(upTo: .medium, usingGroups: false) else { return }
            guard let cell = position.branchingCell else {
                found.append(position.values)
                return
            }
            // Os ramos se excluem e cobrem tudo: nenhuma solução se perde nem se repete.
            for digit in position.candidates[cell].digits {
                var branch = position
                branch.place(digit, at: cell)
                explore(branch)
            }
        }
    }
}
