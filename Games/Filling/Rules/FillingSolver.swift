import SuiteCore

public enum FillingSolver {
    public enum Outcome: Equatable, Sendable {
        /// Todos os números. Como cada passo é uma prova, esta é a única solução.
        case solved([Int])
        /// As técnicas permitidas não bastam.
        case stuck
        /// O tabuleiro não admite solução.
        case contradiction
    }

    /// Resolve passo a passo, sempre pela técnica mais simples, a partir do tabuleiro impresso.
    public static func deduce(_ board: FillingBoard, upTo difficulty: FillingDifficulty) -> (steps: [FillingStep], outcome: Outcome) {
        var position = FillingPosition(board)
        var steps: [FillingStep] = []
        while let found = position.steps(upTo: difficulty, shortest: true) {
            guard let step = found.first else { return (steps, position.openCount == 0 ? .solved(position.values) : .stuck) }
            steps.append(step)
            position.place(step.number, at: step.cell)
        }
        return (steps, .contradiction)
    }

    /// Quantas casas o nível deixa sem decidir, ou `nil` se o tabuleiro é impossível.
    static func undecided(_ board: FillingBoard, upTo difficulty: FillingDifficulty) -> Int? {
        var position = FillingPosition(board)
        return position.deduceAll(upTo: difficulty) ? position.openCount : nil
    }

    /// O menor nível que resolve o tabuleiro, ou `nil` se nenhum resolve.
    ///
    /// Está bem definido: cada nível contém o anterior e a ordem das deduções não altera onde se chega.
    public static func difficulty(of board: FillingBoard) -> FillingDifficulty? {
        FillingDifficulty.allCases.first { undecided(board, upTo: $0) == 0 }
    }

    /// A única solução, ou `nil` se não foi provado que há exatamente uma.
    ///
    /// Deduzir até o fim já é uma prova, e bem mais rápida; a busca completa só entra se o raciocínio para.
    public static func uniqueSolution(of board: FillingBoard) -> [Int]? {
        var position = FillingPosition(board)
        guard position.deduceAll(upTo: .hard) else { return nil }
        if position.openCount == 0 { return position.values }
        return if case .unique(let values) = solutions(of: board) { values } else { nil }
    }

    // MARK: Busca completa

    public enum Solutions: Equatable, Sendable {
        case impossible
        /// Existe exatamente uma solução, e foi provado que não há outra.
        case unique([Int])
        /// Duas ou mais.
        case multiple
        /// O limite de nós acabou antes da prova. Trate como tabuleiro recusado.
        case unproven
    }

    /// Conta as soluções até duas, visitando no máximo `nodeBudget` posições. Usa só as regras do nível fácil.
    public static func solutions(of board: FillingBoard, nodeBudget: Int = 5_000) -> Solutions {
        var search = Search(nodesLeft: nodeBudget)
        search.explore(FillingPosition(board))
        if search.found.count > 1 { return .multiple }
        if search.ranOut { return .unproven }
        return search.found.first.map(Solutions.unique) ?? .impossible
    }

    private struct Search {
        var nodesLeft: Int
        var ranOut = false
        var found: [[Int]] = []

        mutating func explore(_ start: FillingPosition) {
            guard found.count < 2, !ranOut else { return }
            guard nodesLeft > 0 else {
                ranOut = true
                return
            }
            nodesLeft -= 1
            var position = start
            guard position.propagate() else { return }
            guard let (cell, numbers) = position.branches else {
                found.append(position.values)
                return
            }
            // Os ramos se excluem e cobrem tudo: nenhuma solução se perde nem se repete.
            for number in numbers {
                var branch = position
                branch.place(number, at: cell)
                explore(branch)
            }
        }
    }
}
