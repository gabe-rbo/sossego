import SuiteCore

/// O próximo passo justificado a partir das marcas atuais.
public struct UnrulyHint: PuzzleHint, Equatable {
    public enum Reason: Equatable, Sendable {
        /// Um algarismo que contradiz a solução e deve ser apagado.
        case mistake
        case deduction(UnrulyTechnique)
        /// As técnicas não bastam. Nunca acontece em tabuleiros criados por `newGame`.
        case revealed
    }

    public let reason: Reason
    /// Pronta para jogar. Sempre muda alguma casa e nunca afasta da solução.
    public let move: UnrulyMove
    /// A fileira a destacar: primeiro as linhas, depois as colunas.
    public var line: Int?
    /// As casas a destacar.
    public var evidence: [Int] = []
    /// Explicação para o jogador. "Destacado" se refere a `line` e `evidence`.
    public let explanation: String
}

extension UnrulyRules {
    /// Devolve `nil` se a partida está resolvida ou se o tabuleiro não tem solução única comprovada.
    ///
    /// Seguir as dicas uma após a outra sempre leva à solução.
    public static func hint(for state: UnrulyState) -> UnrulyHint? {
        let board = state.board
        guard !status(of: state).isFinished, let solution = UnrulySolver.uniqueSolution(of: board) else { return nil }
        let analysis = UnrulyAnalysis(of: state)
        let wrong = state.marks.indices.filter { state.marks[$0] != .empty && state.marks[$0] != solution[$0] }
        // Primeiro o erro que o jogador vê; depois os que só a solução denuncia.
        if let cell = wrong.first(where: { analysis.tripled.contains($0) || analysis.crowded.contains($0) }) ?? wrong.first {
            return UnrulyHint(
                reason: .mistake, move: UnrulyMove(.empty, at: cell),
                explanation: "Aqui não vai \(state.marks[cell].rawValue).")
        }

        var position = UnrulyPosition(UnrulyPosition.Structure(side: board.side), state.marks)
        guard let step = position.nextStep(upTo: .hard) else {
            return solution.indices.first { state.marks[$0] == .empty }.map { cell in
                UnrulyHint(
                    reason: .revealed, move: UnrulyMove(solution[cell], at: cell),
                    explanation: "Na solução, aqui vai \(solution[cell].rawValue).")
            }
        }
        var line = step.line, evidence = step.evidence
        switch step.absurdity {
        case .triple(let cells): evidence = cells
        case .crowded(let broken, _), .line(let broken): line = broken
        case .clash(let cell): evidence = [cell]
        case nil: break
        }
        return UnrulyHint(
            reason: .deduction(step.technique), move: UnrulyMove(changes: step.changes), line: line, evidence: evidence,
            explanation: explanation(of: step, line: line, on: board))
    }

    private static func explanation(of step: UnrulyStep, line: Int?, on board: UnrulyBoard) -> String {
        let isSingle = step.changes.count == 1
        let mark = step.changes[0].mark, other = mark.opposite.rawValue
        let name = line.map { $0 < board.side ? "linha" : "coluna" } ?? ""
        switch step.technique {
        case .pair:
            return "Com outro \(other) aqui, seriam três seguidos. Só pode ser \(mark.rawValue)."
        case .lineComplete:
            return "Esta \(name) já tem os \(board.side / 2) algarismos \(other) dela. "
                + (isSingle ? "O que falta é \(mark.rawValue)." : "O resto é \(mark.rawValue).")
        case .lineChoices:
            return "Experimente todas as formas de completar esta \(name) sem três iguais seguidos. "
                + (isSingle ? "Esta casa sai igual em todas." : "Estas casas saem iguais em todas.")
        case .refuted:
            let absurdity = switch step.absurdity {
            case .triple: "haveria três iguais seguidos nas casas destacadas"
            case .crowded(_, let mark): "a \(name) destacada teria algarismos \(mark.rawValue) demais"
            case .line: "não haveria como completar a \(name) destacada"
            case .clash, nil: "uma casa teria de ser 0 e 1"
            }
            return "Suponha \(other) aqui. Seguindo as consequências, \(absurdity). Logo, aqui vai \(mark.rawValue)."
        }
    }
}
