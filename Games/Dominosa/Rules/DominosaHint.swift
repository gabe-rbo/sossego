import SuiteCore

/// O próximo passo justificado a partir das marcas atuais.
public struct DominosaHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Uma marca que contradiz a solução e deve ser apagada.
        case mistake
        case deduction(DominosaTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Pronta para jogar. Sempre muda algum lugar e nunca afasta da solução.
    public let move: DominosaMove
    /// A casa a destacar.
    public var cell: GridPoint?
    /// Explicação para o jogador. "Destacada" se refere a `cell`.
    public let explanation: String
}

extension DominosaRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: DominosaState) -> DominosaHint? {
        let board = state.board
        guard !status(of: state).isFinished, let solution = DominosaSolver.uniqueSolution(of: board) else { return nil }
        let repeated = DominosaAnalysis(of: state).repeated
        let wrong = state.marks.indices.filter {
            state.marks[$0] != .empty && (state.marks[$0] == .domino) != solution.contains($0)
        }
        // Primeiro o erro que o jogador vê; depois os que só a solução denuncia.
        if let place = wrong.first(where: repeated.contains) ?? wrong.first {
            let explanation = state.marks[place] == .blocked
                ? "Há um dominó aqui. A anotação está errada."
                : repeated.contains(place)
                    ? "O dominó \(board.pair(at: place).title) aparece mais de uma vez, e o lugar dele não é este."
                    : "O dominó \(board.pair(at: place).title) não fica aqui."
            return DominosaHint(reason: .mistake, move: DominosaMove(.empty, at: place), explanation: explanation)
        }

        var position = DominosaPosition(.init(board))
        position.apply(state.marks.indices.filter { state.marks[$0] != .empty }.map { .init(place: $0, mark: state.marks[$0]) })
        guard let step = position.nextStep(upTo: .hard) else {
            return solution.sorted().first { state.marks[$0] != .domino }.map { place in
                DominosaHint(reason: .revealed, move: DominosaMove(.domino, at: place), explanation: "Na solução, há um dominó aqui.")
            }
        }
        var cell = step.cell
        if case .cell(let empty) = step.absurdity { cell = empty }
        return DominosaHint(
            reason: .deduction(step.technique), move: DominosaMove(changes: step.changes), cell: cell,
            explanation: explanation(of: step, on: board))
    }

    private static func explanation(of step: DominosaStep, on board: DominosaBoard) -> String {
        let pair = step.pair?.title ?? ""
        switch step.technique {
        case .onlyPlace:
            return "O dominó \(pair) só cabe aqui."
        case .onlyNeighbor:
            return "A casa destacada só tem um vizinho livre para formar dominó."
        case .sharedCell:
            return "Em qualquer lugar que reste para ele, o dominó \(pair) cobre a casa destacada. Ela não se junta a outro vizinho."
        case .ownPair:
            return "A casa destacada só pode formar o dominó \(pair). Ele não está em nenhum outro lugar."
        case .refuted:
            let absurdity = switch step.absurdity {
            case .cell: "a casa destacada ficaria sem vizinho livre"
            case .pair(let pair): "o dominó \(pair.title) ficaria sem lugar"
            case .clash, nil: "um lugar teria de ter e não ter dominó"
            }
            return step.changes[0].mark == .domino
                ? "Suponha que não há dominó aqui. Seguindo as consequências, \(absurdity). Logo, há um dominó aqui."
                : "Suponha um dominó aqui. Seguindo as consequências, \(absurdity). Logo, não há dominó aqui."
        }
    }
}
