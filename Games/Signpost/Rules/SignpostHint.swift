import SuiteCore

/// O próximo passo justificado: uma ligação a fazer ou uma a desfazer.
public struct SignpostHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Uma ligação não é a da solução.
        case mistake
        case deduction(SignpostTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    public let move: SignpostMove
    public let from: Int
    public let to: Int
    /// As outras escolhas, já descartadas.
    public var rejected: [Int] = []
    public let explanation: String
}

extension SignpostRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: SignpostState) -> SignpostHint? {
        let board = state.board
        guard !status(of: state).isFinished, let solution = SignpostSolver.uniqueSolution(of: board) else { return nil }
        let conflicts = SignpostAnalysis(of: state).conflicts
        let wrong = state.next.indices.filter { state.next[$0] != nil && state.next[$0] != solution[$0] }
        // Primeiro o erro que o jogador vê; depois os que só a solução denuncia.
        if let cell = wrong.first(where: { conflicts.contains($0) || conflicts.contains(state.next[$0]!) }) ?? wrong.first {
            return SignpostHint(
                reason: .mistake, move: .cut(from: cell), from: cell, to: state.next[cell]!,
                explanation: "Esta ligação não leva à solução.")
        }

        var position = SignpostPosition(board)
        for (from, to) in state.next.enumerated() { if let to { position.link(from, to) } }
        guard let step = position.steps(upTo: .hard, shortest: true)?.first else {
            return solution.indices.first { state.next[$0] != solution[$0] }.map { cell in
                SignpostHint(
                    reason: .revealed, move: .link(from: cell, to: solution[cell]!), from: cell, to: solution[cell]!,
                    explanation: "Na solução, estas duas casas são seguidas.")
            }
        }
        return SignpostHint(
            reason: .deduction(step.technique), move: .link(from: step.from, to: step.to), from: step.from, to: step.to,
            rejected: step.rejected, explanation: explanation(of: step, on: board))
    }

    private static func explanation(of step: SignpostStep, on board: SignpostBoard) -> String {
        switch step.technique {
        case .consecutive:
            "Estes dois números são seguidos, e a seta do primeiro aponta para o segundo."
        case .onlyNext where board.targets(of: step.from).count == 1:
            "Só há uma casa no caminho desta seta."
        case .onlyPrevious where (0..<board.count).count(where: { board.targets(of: $0).contains(step.to) }) == 1:
            "Nenhuma outra seta aponta para a casa marcada."
        case .onlyNext:
            "Esta seta só pode levar à casa marcada. As outras no caminho já têm quem venha antes, "
                + "fechariam um círculo ou não combinam com os números."
        case .onlyPrevious:
            "Só esta seta pode trazer até a casa marcada. As outras que apontam para ela já têm destino, "
                + "fechariam um círculo ou não combinam com os números."
        case .counting:
            step.isBackward
                ? "Conte as casas que faltam entre os números conhecidos: só esta seta chega à casa marcada na hora certa."
                : "Conte as casas que faltam entre os números conhecidos: daqui, só a casa marcada serve."
        case .onlySurvivor:
            step.isBackward
                ? "Experimente cada seta tracejada antes da casa marcada: alguma casa ficaria sem saída ou sem chegada. Só esta seta resiste."
                : "Experimente levar esta seta a cada casa tracejada: alguma casa ficaria sem saída ou sem chegada. Só a casa marcada resiste."
        }
    }
}
