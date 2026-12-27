import SuiteCore

/// O próximo passo justificado a partir das marcas atuais.
public struct SinglesHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Uma marca que contradiz a solução e deve ser apagada.
        case mistake
        case deduction(SinglesTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Pronta para jogar. Sempre muda alguma casa e nunca afasta da solução.
    public let move: SinglesMove
    /// As casas a destacar.
    public var evidence: [Int] = []
    /// Explicação para o jogador. "Destacada" se refere a `evidence`.
    public let explanation: String
}

extension SinglesRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: SinglesState) -> SinglesHint? {
        let board = state.board
        guard !status(of: state).isFinished, let solution = SinglesSolver.uniqueSolution(of: board) else { return nil }
        let analysis = SinglesAnalysis(of: state)
        let wrong = state.marks.indices.filter { state.marks[$0] != .empty && state.marks[$0] != solution[$0] }
        // Primeiro o erro que o jogador vê; depois os que só a solução denuncia.
        if let cell = wrong.first(where: { analysis.touching.contains($0) || analysis.clashing.contains($0) }) ?? wrong.first {
            return SinglesHint(
                reason: .mistake, move: SinglesMove(.empty, at: cell),
                explanation: state.marks[cell] == .shaded ? "Esta casa não pode ser riscada." : "Esta casa não pode ficar.")
        }

        var position = SinglesPosition(SinglesPosition.Structure(board), state.marks)
        guard let step = position.nextStep(upTo: .hard) else {
            return solution.indices.first { state.marks[$0] == .empty }.map { cell in
                SinglesHint(
                    reason: .revealed, move: SinglesMove(solution[cell], at: cell),
                    explanation: solution[cell] == .shaded ? "Na solução, esta casa é riscada." : "Na solução, esta casa fica.")
            }
        }
        let evidence = switch step.absurdity {
        case .touching(let cells), .repeated(let cells), .enclosed(let cells): cells
        case nil: step.evidence
        }
        return SinglesHint(
            reason: .deduction(step.technique), move: SinglesMove(changes: step.changes), evidence: evidence,
            explanation: explanation(of: step, on: board))
    }

    private static func explanation(of step: SinglesStep, on board: SinglesBoard) -> String {
        let isSingle = step.changes.count == 1, cell = step.changes[0].cell
        switch step.technique {
        case .repeated:
            return "O \(board.numbers[cell]) destacado fica. "
                + (isSingle ? "O outro igual na mesma fileira sai." : "Os outros iguais na linha e na coluna dele saem.")
        case .pair:
            return "Dois \(board.numbers[cell]) colados não podem ficar juntos nem sair juntos: fica exatamente um. "
                + (isSingle ? "O outro igual da fileira sai." : "Os outros iguais da fileira saem.")
        case .between:
            return "Ao menos um dos dois \(board.numbers[step.evidence[0]]) destacados sai. A casa entre eles fica, porque riscadas não se encostam."
        case .onlyExit:
            return "A casa destacada só se liga às outras por aqui. Esta casa fica."
        case .besideShaded:
            return isSingle ? "Riscadas não se encostam: a vizinha desta riscada fica." : "Riscadas não se encostam: as vizinhas desta riscada ficam."
        case .cut:
            return "Riscar esta casa separaria as casas destacadas do resto. Ela fica."
        case .refuted:
            let isShaded = step.changes[0].mark == .shaded
            let absurdity = switch step.absurdity {
            case .touching: "duas riscadas acabariam encostadas"
            case .repeated: "os dois números destacados ficariam repetidos na fileira"
            case .enclosed(let cells) where cells.count == 1: "a casa destacada ficaria isolada"
            case .enclosed, nil: "as casas destacadas ficariam isoladas do resto"
            }
            return "Suponha que esta casa \(isShaded ? "fica" : "sai"). Seguindo as consequências, \(absurdity). "
                + "Logo, ela \(isShaded ? "sai" : "fica")."
        }
    }
}
