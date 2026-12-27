import SuiteCore

/// O próximo passo justificado a partir das diagonais atuais.
public struct SlantHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// A diagonal contradiz a solução e deve ser apagada.
        case mistake
        case deduction(SlantTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Pronta para jogar. Sempre muda alguma casa e nunca afasta da solução.
    public let move: SlantMove
    /// Cantos numerados a destacar como justificativa.
    public let corners: [GridPoint]
    /// Casas do laço a destacar como justificativa.
    public let loop: [GridPoint]
    /// Explicação para o jogador. "Destacado" se refere a `corners` e `loop`.
    public let explanation: String

    init(
        reason: Reason, move: SlantMove, corners: [GridPoint] = [], loop: [GridPoint] = [], explanation: String
    ) {
        self.reason = reason
        self.move = move
        self.corners = corners
        self.loop = loop
        self.explanation = explanation
    }
}

extension SlantRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: SlantState) -> SlantHint? {
        guard !status(of: state).isFinished,
              case .unique(let solution) = SlantSolver.solutions(of: state.board)
        else { return nil }

        let cells = state.slopes.indices
        if let wrong = cells.first(where: { state.slopes[$0] != nil && state.slopes[$0] != solution[$0] }) {
            return SlantHint(
                reason: .mistake, move: SlantMove(nil, at: state.board.size.point(wrong)),
                explanation: "Esta diagonal está virada para o lado errado.")
        }

        let position = SlantPosition(state)
        if let step = position.nextStep(upTo: .hard) {
            let deduction = SlantDeduction(step, position.constraints)
            return SlantHint(
                reason: .deduction(deduction.technique), move: SlantMove(changes: deduction.changes),
                corners: deduction.corners, loop: deduction.loop,
                explanation: explanation(of: deduction, on: state.board))
        }
        return cells.first { state.slopes[$0] == nil }.map { missing in
            SlantHint(
                reason: .revealed, move: SlantMove(solution[missing], at: state.board.size.point(missing)),
                explanation: "Na solução, a diagonal desta casa fica assim.")
        }
    }

    private static func explanation(of deduction: SlantDeduction, on board: SlantBoard) -> String {
        let numbers = deduction.corners.compactMap(board.clue)
        switch deduction.technique {
        case .clueComplete where numbers == [0]:
            return "Nenhuma diagonal toca o 0 destacado."
        case .clueComplete:
            return "O \(numbers[0]) destacado já tem todas as suas diagonais. As outras casas em volta não o tocam."
        case .clueNeedsAll:
            return deduction.changes.count == 1
                ? "O \(numbers[0]) destacado precisa da única casa vazia que resta em volta dele."
                : "O \(numbers[0]) destacado precisa de todas as casas vazias que restam em volta dele."
        case .wouldCloseLoop:
            return "A outra diagonal fecharia um laço com as casas destacadas."
        case .neighboringClues:
            let pair = numbers[0] == numbers[1]
                ? "os dois \(numbers[0]) destacados" : "o \(numbers[0]) e o \(numbers[1]) destacados"
            return "Olhe \(pair) juntos. Cada casa entre eles toca exatamente um dos dois, e só assim ambos se cumprem."
        case .refuted:
            let absurdity = numbers.first.map { "o \($0) destacado não poderia ser cumprido" }
                ?? "as casas destacadas fechariam um laço"
            return "Suponha a outra diagonal aqui. Seguindo as consequências, \(absurdity). Logo, vale esta."
        }
    }
}
