import SuiteCore

/// O próximo passo justificado a partir das marcas atuais.
public struct PearlHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Marcas que contradizem a solução e devem ser apagadas.
        case mistake
        case deduction(PearlTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Pronta para jogar. Sempre muda algum traço e nunca afasta da solução.
    public let move: PearlMove
    /// A pérola a destacar como justificativa.
    public let pearl: GridPoint?
    /// Outras casas a destacar como justificativa.
    public let cells: [GridPoint]
    /// Traços do laço que se fecharia. Em uma suposição, alguns ainda não estão no tabuleiro.
    public let path: [Int]
    /// Explicação para o jogador. "Destacado" se refere a `pearl`, `cells` e `path`.
    public let explanation: String

    init(
        reason: Reason, move: PearlMove, pearl: GridPoint? = nil, cells: [GridPoint] = [], path: [Int] = [],
        explanation: String
    ) {
        self.reason = reason
        self.move = move
        self.pearl = pearl
        self.cells = cells
        self.path = path
        self.explanation = explanation
    }
}

extension PearlRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: PearlState) -> PearlHint? {
        guard !status(of: state).isFinished,
              case .unique(let solution) = PearlSolver.solutions(of: state.board)
        else { return nil }

        for (edge, mark) in state.marks.enumerated() where mark != .empty && (mark == .line) != solution.contains(edge) {
            return PearlHint(
                reason: .mistake, move: PearlMove(.empty, at: edge),
                explanation: mark == .line ? "O laço não passa por aqui." : "O laço passa por aqui. O × está errado.")
        }

        let position = PearlPosition(state)
        if let step = position.nextStep(upTo: .hard) {
            let deduction = PearlDeduction(step, state.board)
            return PearlHint(
                reason: .deduction(deduction.technique), move: PearlMove(changes: deduction.changes),
                pearl: deduction.pearl, cells: deduction.cells, path: deduction.path,
                explanation: explanation(of: deduction, on: state.board))
        }
        return solution.sorted().first { state.marks[$0] != .line }.map { edge in
            PearlHint(reason: .revealed, move: PearlMove(.line, at: edge), explanation: "Na solução, o laço passa por aqui.")
        }
    }

    private static func explanation(of deduction: PearlDeduction, on board: PearlBoard) -> String {
        let pearl = deduction.pearl.flatMap(board.pearl)
        let isSingle = deduction.changes.count == 1
        let common = isSingle ? "Este traço sai igual em todas as formas que ainda cabem."
            : "Estes traços saem iguais em todas as formas que ainda cabem."
        switch deduction.technique {
        case .pearl:
            return pearl == .black
                ? "Na pérola preta o laço vira, e segue reto por mais uma casa dos dois lados. " + common
                : "Na pérola branca o laço passa reto, e vira na casa de antes ou na de depois. " + common
        case .lineContinues:
            return "A linha que chega à casa destacada só pode continuar por aqui."
        case .cellComplete:
            return deduction.cells.count == 1
                ? "O laço já passa pela casa destacada. Nenhuma outra linha chega a ela."
                : "O laço já passa pelas casas destacadas. Nenhuma outra linha chega a elas."
        case .deadEnd:
            return deduction.cells.count == 1
                ? "Uma linha que chegasse à casa destacada não teria por onde sair."
                : "Uma linha que chegasse a uma das casas destacadas não teria por onde sair."
        case .wouldCloseLoop:
            return "Uma linha aqui fecharia o caminho destacado antes da hora e deixaria algo de fora."
        case .pearlAndNeighbors:
            return "Experimente todas as formas de passar pela pérola destacada, olhando também as casas vizinhas e as "
                + "pérolas que houver nelas. " + (isSingle ? "Este traço sai igual em todas." : "Estes traços saem iguais em todas.")
        case .refuted:
            let isLine = deduction.changes[0].mark == .line
            let absurdity = if pearl != nil {
                "o laço não poderia passar pela pérola destacada"
            } else if !deduction.cells.isEmpty {
                "a casa destacada ficaria com uma ponta solta ou com linhas demais"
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
