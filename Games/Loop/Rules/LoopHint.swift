import SuiteCore

/// O próximo passo justificado a partir das marcas atuais.
public struct LoopHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Marcas que contradizem a solução e devem ser apagadas.
        case mistake
        case deduction(LoopTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Pronta para jogar. Sempre muda algum traço e nunca afasta da solução.
    public let move: LoopMove
    /// Casas com número a destacar como justificativa.
    public let cells: [GridPoint]
    /// Cantos a destacar como justificativa.
    public let corners: [GridPoint]
    /// Traços do laço que se fecharia. Em uma suposição, alguns ainda não estão no tabuleiro.
    public let path: [Int]
    /// Explicação para o jogador. "Destacado" se refere a `cells`, `corners` e `path`.
    public let explanation: String

    init(
        reason: Reason, move: LoopMove, cells: [GridPoint] = [], corners: [GridPoint] = [], path: [Int] = [],
        explanation: String
    ) {
        self.reason = reason
        self.move = move
        self.cells = cells
        self.corners = corners
        self.path = path
        self.explanation = explanation
    }
}

extension LoopRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: LoopState) -> LoopHint? {
        guard !status(of: state).isFinished,
              case .unique(let solution) = LoopSolver.solutions(of: state.board)
        else { return nil }

        for (edge, mark) in state.marks.enumerated() where mark != .empty && (mark == .line) != solution.contains(edge) {
            return LoopHint(
                reason: .mistake, move: LoopMove(.empty, at: edge),
                explanation: mark == .line ? "O laço não passa por aqui." : "O laço passa por aqui. O × está errado.")
        }

        let position = LoopPosition(state)
        if let step = position.nextStep(upTo: .hard) {
            let deduction = LoopDeduction(step, state.board)
            return LoopHint(
                reason: .deduction(deduction.technique), move: LoopMove(changes: deduction.changes),
                cells: deduction.cells, corners: deduction.corners, path: deduction.path,
                explanation: explanation(of: deduction, on: state.board))
        }
        return solution.sorted().first { state.marks[$0] != .line }.map { edge in
            LoopHint(reason: .revealed, move: LoopMove(.line, at: edge), explanation: "Na solução, o laço passa por aqui.")
        }
    }

    private static func explanation(of deduction: LoopDeduction, on board: LoopBoard) -> String {
        let number = deduction.cells.first.flatMap(board.clue) ?? 0
        let isSingle = deduction.changes.count == 1
        switch deduction.technique {
        case .clueNeedsAll:
            return isSingle
                ? "O \(number) destacado precisa do único traço que resta em volta dele."
                : "O \(number) destacado precisa de todos os traços que restam em volta dele."
        case .lineContinues:
            return "A linha que chega ao canto destacado só pode continuar por aqui."
        case .clueComplete where deduction.cells.count > 1:
            return "Os números destacados já têm todas as suas linhas. Nada mais passa em volta deles."
        case .clueComplete where number == 0:
            return "Nenhuma linha toca o 0 destacado."
        case .clueComplete:
            return "O \(number) destacado já tem todas as suas linhas. Nada mais passa em volta dele."
        case .cornerComplete:
            return deduction.corners.count == 1
                ? "O laço já passa pelo canto destacado. Nenhuma outra linha chega a ele."
                : "O laço já passa pelos cantos destacados. Nenhuma outra linha chega a eles."
        case .deadEnd:
            return deduction.corners.count == 1
                ? "Uma linha que chegasse ao canto destacado não teria por onde sair."
                : "Uma linha que chegasse a um dos cantos destacados não teria por onde sair."
        case .wouldCloseLoop:
            return "Uma linha aqui fecharia o caminho destacado antes da hora e deixaria algo de fora."
        case .clueAndCorners:
            return "Experimente todas as formas de cumprir o \(number) destacado sem deixar pontas soltas nos cantos dele. "
                + (isSingle ? "Este traço sai igual em todas." : "Estes traços saem iguais em todas.")
        case .refuted:
            let isLine = deduction.changes[0].mark == .line
            let absurdity = if !deduction.cells.isEmpty {
                "o \(number) destacado não poderia ser cumprido"
            } else if !deduction.corners.isEmpty {
                "o canto destacado ficaria com uma ponta solta ou com linhas demais"
            } else if !deduction.path.isEmpty {
                "o caminho destacado se fecharia antes da hora"
            } else {
                "não sobraria lugar para o laço"
            }
            return "Suponha \(isLine ? "que o laço não passe" : "uma linha") aqui. Seguindo as consequências, \(absurdity). "
                + "Logo, o laço \(isLine ? "passa" : "não passa") por aqui."
        }
    }
}
